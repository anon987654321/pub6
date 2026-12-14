# frozen_string_literal: true

require "base64"
require "fileutils"
require "json"
require "net/http"
require "open3"
require "rbconfig"
require "socket"
require "shellwords"
require "securerandom"
require "time"
require "tmpdir"
require "yaml"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../../lib/master/master_release"
require_relative "../../../lib/master/production_host"
require_relative "../../../lib/master/process_runner"
require_relative "../../openbsd/dns"

module Deploy
  # One Rails app onto vm23, the way PRODUCTION_RESOURCE_STEWARDSHIP reads.
  #
  # Everything expensive happens here, off-host: the commit is exported, its
  # assets compiled and the build booted in production mode and asked for its
  # pages. vm23 receives only a finished release, under its one apply lock,
  # when it has been quiet for long enough, and the release is swapped in
  # beside the previous one and swapped back if the live site does not answer.
  #
  # 2026-12-08: a hand-run deploy shipped a build without its stylesheet. The
  # failed start and the rollback cost two extra Rails boots on one vCPU and
  # took the load to 2.9. Each step below exists to stop one part of that.
  class RailsRelease
    Failure = Class.new(StandardError)
    RevisionAdvanced = Class.new(Failure)
    MirrorRevisionAdvanced = Class.new(Failure)
    PartialRelease = Class.new(Failure)
    TransportUnconfirmed = Class.new(Failure)
    MigrationUnconfirmed = Class.new(Failure)

    # Host state a release never replaces: hard-linked into the new release.
    PRESERVE = %w[.bundle .ruby-version log storage vendor tmp/cache public/assets].freeze
    # Shared with renew-certs and the mirror apply: one change at a time.
    LOCK = "/var/run/pub6-apply.lock"
    # The apps load MASTER contracts at boot from here (Shared::Contracts).
    BOX_MASTER = "/home/dev/pub6"
    # One vCPU: admit only while no average shows a waiting process.
    ADMIT = { one: 1.0, five: 1.0, fifteen: 1.0 }.freeze
    ADMISSION_WAIT = 900
    SAMPLE_GAP = 30
    BANDWIDTH_KBIT = 8_000
    HOST_COMMAND_TIMEOUT = 900
    LOCK_ATTEMPTS = 7
    LOCK_RETRY_GAP = 5
    LOCK_BUSY = "pub6-apply-busy"
    # A confirmation must open a fresh connection, not borrow a multiplexed
    # socket that survived a broken network-policy change.
    SSH = %w[-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=15 -o IdentitiesOnly=yes
             -o ControlMaster=no -o ControlPath=none -o ServerAliveInterval=10 -o ServerAliveCountMax=3].freeze

    def initialize(root:, app:, io: $stdout, ledger: nil, runner: nil, sleeper: Kernel.method(:sleep), clock: Time.method(:now), migrate: false, revision: nil, reuse: false, origin_ip: nil)
      @origin_ip = origin_ip
      @migrate = migrate
      @expected_revision = revision
      @reuse = reuse
      @root = File.realpath(root)
      @name = app.to_s
      @io = io
      @ledger = ledger
      @runner = runner || method(:capture)
      @sleep = sleeper
      @clock = clock
    end

    def run
      raise Failure, "release preparation prohibited on the production host" if Master::ProductionHost.detected?

      @app = rails_app
      @meta = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml")).fetch("meta")
      @sha = pinned_revision
      raise Failure, "fleet revision changed; expected #{@expected_revision}, got #{@sha}" if @expected_revision && @sha != @expected_revision

      log "release0: #{@name} at #{@sha}"
      verify_host
      if @reuse
        already_live = locked do
          enabled_services
          remote("cat /home/#{@name}/app/REVISION 2>/dev/null; true").strip == @sha && installed_healthy?
        end
        if already_live
          verify_pinned_release!
          record(true, "#{@name} already live at #{@sha}; no restart")
          return @sha
        end
      end
      Dir.mktmpdir("release-#{@name}-") { |work| release_in(work) }
      record(true, "#{@name} live at #{@sha}")
      @sha
    rescue Failure => e
      record(false, e.message)
      raise
    end

    # Fleet cutover builds first, then stages under the fleet's existing host
    # lock. The detached fleet worker alone owns live swaps and compensation.
    def prepare_cutover!(work, hosts:)
      raise Failure, "production build prohibited" if Master::ProductionHost.detected?

      @app = rails_app
      @meta = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml")).fetch("meta")
      @sha = pinned_revision
      raise Failure, "cutover revision differs from fleet" unless @sha == @expected_revision

      @work = work
      @cutover_hosts = hosts
      build
      boot_check
      raise Failure, "cutover revision changed during build" unless pinned_revision == @sha
    end

    def stage_cutover!(owner:)
      with_delegated_host_lock do
        verify_host
        raise Failure, "cutover revision changed" unless pinned_revision == @sha
        remote("doas -n /bin/sh -ec #{Shellwords.escape("test \"$(cat #{LOCK}/owner)\" = #{Shellwords.escape(owner)}")}")
        @services = enabled_services
        @cutover_pending = pending_migrations
        previous = remote("cat /home/#{@name}/app/REVISION").strip
        raise Failure, "unknown live application revision #{@name}" unless previous.match?(/\A[0-9a-f]{40,64}\z/)

        transfer_and_stage!
        { name: @name, domain: @app.domain, previous:, services: @services }
      end
    end

    def migrate_cutover!
      # Existing migration contract: explicit authorization and checked backup.
      # Files and ingress can roll back; database restoration is not automatic.
      migrate!(@cutover_pending) if @cutover_pending.any?
    end

    # Pure: "1.80 2.03 2.13" (OpenBSD) or "{ 1.80 2.03 2.13 }" (macOS).
    def self.loads(text)
      one, five, fifteen = text.to_s.scan(/\d+(?:\.\d+)?/).first(3).map(&:to_f)
      raise Failure, "unreadable load average: #{text.inspect}" unless fifteen

      { one:, five:, fifteen: }
    end

    # Pure: swapctl -sk "total: 1294336 1K-blocks allocated, 352348 used, ...".
    def self.swap_used(text)
      Integer(text.to_s[/(\d+) used/, 1] || raise(Failure, "unreadable swap: #{text.inspect}"))
    end

    # One admission decision and its exact reasons; reporting must not relax it.
    def self.pressure(first, second)
      reasons = ADMIT.filter_map do |key, ceiling|
        value = second.fetch(:load).fetch(key)
        "#{key}-minute load #{value} >= #{ceiling}" if value >= ceiling
      end
      growth = second.fetch(:swap) - first.fetch(:swap)
      reasons << "swap growing by #{growth} KB" if growth.positive?
      reasons
    end

    def self.quiet?(first, second) = pressure(first, second).empty?

    private

    def release_in(work)
      @work = work
      build
      boot_check
      raise Failure, "release revision changed during build" unless pinned_revision == @sha

      verify_host
      locked do
        admit
        raise Failure, "release revision changed during admission" unless pinned_revision == @sha

        @services = enabled_services
        pending = pending_migrations
        transfer_and_stage!
        verify_pinned_release!
        if pending.any?
          migrate!(pending)
          verify_pinned_release!
        end
        swap_and_restart
      end
      verify_pinned_release!
    end

    def verify_pinned_release!
      raise Failure, "release revision changed before acceptance" unless pinned_revision == @sha
    end

    def rails_app
      app = Inventory.new(root: @root).apps.find { |candidate| candidate.name == @name }
      raise Failure, "unknown app #{@name}" unless app
      raise Failure, "#{@name} is not a Rails app release (group #{app.deploy_group})" unless app.deploy_group == "rails"

      app
    end

    # The exact commit, pushed and clean in everything the release carries.
    def pinned_revision
      git("fetch", "--quiet", "origin", "main")
      sha = git("rev-parse", "--verify", "HEAD")
      upstream = git("rev-parse", "--verify", "origin/main")
      if sha != upstream
        if @expected_revision == sha && !@lock_handed_off &&
           git("branch", "--show-current") == "main" && git("status", "--porcelain=v1", "--untracked-files=all").empty?
          git("merge-base", "--is-ancestor", sha, upstream)
          raise RevisionAdvanced, "origin/main advanced from #{sha} to #{upstream}; restart from clean main"
        end
        raise Failure, "HEAD #{sha} is not origin/main"
      end

      dirty = git("status", "--porcelain=v1", "--", @app.deploy_root, "RAILS/__shared", "MASTER")
      raise Failure, "uncommitted changes in the release scope:\n#{dirty}" unless dirty.empty?

      sha
    end

    def build
      out = "#{@work}/export"
      FileUtils.mkdir_p(out)
      sh!("export", "sh", "-c", "git -C \"$1\" archive \"$2\" \"$3\" RAILS/__shared | tar -x -C \"$4\"",
          "sh", @root, @sha, @app.deploy_root, out)
      env = build_env
      sh!("sass", "bin/rails", "dartsass:build", env:, chdir: app_dir)
      sh!("precompile", "bin/rails", "assets:precompile", env:, chdir: app_dir)
      manifest = JSON.parse(File.read(File.join(app_dir, "public/assets/.manifest.json")))
      raise Failure, "build: application.css missing from the asset manifest" unless manifest.key?("application.css")

      File.write(File.join(app_dir, "REVISION"), "#{@sha}\n")
      sh!("package", "tar", "-C", File.dirname(app_dir), "-czf", "#{@work}/release.tgz", File.basename(app_dir), "__shared")
      sh!("package", "sh", "-c", "git -C \"$1\" archive --prefix=pub6/ \"$2\" MASTER | gzip > \"$3\"",
          "sh", @root, @sha, "#{@work}/master.tgz")
      log "build0: #{manifest.size} assets, release #{File.size("#{@work}/release.tgz") / 1_048_576} MB"
    end

    # The build answers in production mode here before vm23 ever runs it.
    def boot_check
      env = build_env.merge("DISABLE_DATABASE_ENVIRONMENT_CHECK" => "1")
      sh!("boot", "bin/rails", "db:schema:load", env:, chdir: app_dir)
      port = free_port
      pid = spawn_boot_server(env, port)
      begin
        probe_boot_server(port)
      ensure
        stop_boot_server(pid)
      end
    end

    def spawn_boot_server(env, port)
      Process.spawn(env, "bin/rails", "server", "-p", port.to_s, "-b", "127.0.0.1",
                    chdir: app_dir, out: "#{@work}/boot.log", err: [:child, :out], pgroup: true)
    end

    def probe_boot_server(port)
      probe = ->(path) { local_get(port, path) }
      ready = 60.times.any? do
        @sleep.call(2)
        probe.call("/up").first == 200
      end
      raise Failure, "boot: /up never answered (#{@work}/boot.log)" unless ready

      status, body = probe.call("/")
      raise Failure, "boot: home page answered #{status}" unless status == 200

      stylesheet = body[%r{href="(/assets/application-[^"]+\.css)"}, 1]
      raise Failure, "boot: home page links no application stylesheet" unless stylesheet
      raise Failure, "boot: #{stylesheet} answered #{probe.call(stylesheet).first}" unless probe.call(stylesheet).first == 200

      Array(@cutover_hosts).uniq.each do |host|
        next if host == @app.domain

        status, = local_get(port, "/", host: host)
        raise Failure, "boot: #{host} answered #{status}" unless status == 200
      end
      log "boot0: production build answers /up, / and #{stylesheet}"
    end

    def stop_boot_server(pid)
      # Keep the child unreaped until the group has been signalled, so its
      # identity cannot be recycled while cleaning up descendants.
      Thread.handle_interrupt(Interrupt => :never) do
        if Master::ProcessRunner.signal(pid, "TERM")
          sleep Master::ProcessRunner::GRACE
          Master::ProcessRunner.signal(pid, "KILL")
        end
        reap_boot_server(pid)
      end
    end

    def reap_boot_server(pid)
      Process.wait(pid)
    rescue Errno::ECHILD
      nil # Already reaped.
    end

    def verify_host
      hostname, platform = remote("hostname; uname -srm").lines.map(&:strip)
      expected = [@meta.fetch("hostname"), @meta.fetch("platform")]
      raise Failure, "host identity #{[hostname, platform].inspect} is not #{expected.inspect}" unless [hostname, platform] == expected

      log "host0: #{hostname} #{platform}, host key verified"
    end

    # A child stages under the parent fleet lease. Propagate uncertainty to
    # its owner rather than treating child transport as unlocked work.
    def with_delegated_host_lock
      previous = @host_lock_active
      @host_lock_active = true
      yield
    ensure
      @host_lock_active = previous
    end

    def locked
      @lock_handed_off = false
      @lock_handoff_complete = false
      @lock_owner = "release #{@name} #{@sha} #{SecureRandom.hex(16)}"
      acquire_apply_lock!
    rescue Failure => e
      report_apply_lock
      raise Failure, "vm23 apply lock unavailable; another change may be running (#{LOCK}): #{e.message}"
    else
      @host_lock_active = true
      begin
        yield
      rescue TransportUnconfirmed
        @lock_handed_off = true
        raise
      ensure
        @host_lock_active = false
        if @lock_handed_off
          # The detached worker released its own lock. Do not remove it a
          # second time, but clear the uncertainty only on proven completion.
          @lock_handed_off = false if @lock_handoff_complete
          log "lock0: apply lock retained; verify remote completion before retry" if @lock_handed_off
        else
          root_script = "test \"$(cat #{LOCK}/owner)\" = #{Shellwords.escape(@lock_owner)} && rm -f #{LOCK}/owner && rmdir #{LOCK}"
          remote("doas -n /bin/sh -ec #{Shellwords.escape(root_script)}")
        end
      end
    end

    # Claim the directory and its owner in a single root shell. Only the
    # shell that successfully created the lock may undo an incomplete claim.
    def apply_lock_claim_script
      <<~SH
        umask 077
        if ! mkdir -m 700 #{LOCK} 2>/dev/null; then
          test -d #{LOCK} && test ! -L #{LOCK} || exit 1
          printf '%s\\n' #{LOCK_BUSY}
          exit 0
        fi
        trap 'rm -f #{LOCK}/owner; rmdir #{LOCK}' 0
        trap 'exit 1' HUP INT TERM
        printf '%s\\n' #{Shellwords.escape(@lock_owner)} > #{LOCK}/owner
        trap - 0 HUP INT TERM
      SH
    end

    # The original worker and recovery callers use the same owner-inode
    # lease. After terminal proof, rename the entire lock atomically; no
    # cleanup may touch the original path after a new owner can claim it.
    TERMINAL_LOCK_REAPER = <<~'RUBY'.freeze
      require "json"
      require "securerandom"

      def private_file(path, limit)
        File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
          s = file.stat
          raise IOError, "unsafe receipt" unless s.file? && s.uid == Process.euid &&
            s.nlink == 1 && (s.mode & 0o077).zero? && s.size <= limit
          file.read
        end
      end

      def private_dir(path)
        s = File.lstat(path)
        raise IOError, "unsafe directory" unless s.directory? && s.uid == Process.euid && (s.mode & 0o077).zero?
        s
      end

      def recover(lock, prefix, expected_stage, acme_prefix = nil)
        initial = private_dir(lock)
        File.open("#{lock}/owner", File::RDWR | File::NOFOLLOW | File::NONBLOCK) do |owner|
          s = owner.stat
          return false unless s.file? && s.uid == Process.euid && s.nlink == 1 &&
            (s.mode & 0o077).zero? && s.size.between?(1, 256)
          return false unless owner.flock(File::LOCK_EX | File::LOCK_NB)
          current = private_dir(lock)
          return false unless [initial.dev, initial.ino] == [current.dev, current.ino]
          live_owner = File.lstat("#{lock}/owner")
          return false unless [s.dev, s.ino] == [live_owner.dev, live_owner.ino]
          stage = private_file("#{lock}/terminal", 256).strip
          return false unless terminal_stage_verified?(stage, owner:, prefix:, expected_stage:, acme_prefix:)
          return false unless Dir.children(lock).sort == %w[owner terminal]
          retire_verified_lock(lock, stage)
          true
        end
      rescue SystemCallError, IOError, JSON::ParserError, KeyError, TypeError
        false
      end

      def terminal_stage_verified?(stage, owner:, prefix:, expected_stage:, acme_prefix:)
        return false if expected_stage && stage != expected_stage
        acme_nonce = stage[/\A#{Regexp.escape(acme_prefix)}([a-f0-9]{32})\z/, 1] if acme_prefix
        if acme_nonce && !expected_stage
          private_dir(stage)
          return false unless private_file("#{stage}/owner", 256).strip == owner.read.strip
          status = private_file("#{stage}/status", 128).strip[/\Apub6-acme-exit-#{acme_nonce} (\d+)\z/, 1]
          return false unless status && Integer(status).between?(0, 127)
        else
          return false unless stage.match?(/\A#{Regexp.escape(prefix)}[A-Za-z0-9]+\z/)
          private_dir(stage)
          manifest = JSON.parse(private_file("#{stage}/manifest.json", 1_048_576))
          return false unless manifest.fetch("owner") == owner.read.strip
          return false if File.exist?("#{stage}/rollback-incomplete") || File.symlink?("#{stage}/rollback-incomplete")
          terminal = %w[complete rolled-back].select do |state|
            path = "#{stage}/#{state}"
            (File.exist?(path) || File.symlink?(path)) && private_file(path, 0).empty?
          end
          return false unless terminal.one?
        end
        true
      end

      def retire_verified_lock(lock, stage)
        retired = "#{lock}.released.#{SecureRandom.hex(16)}"
        File.rename(lock, retired)
        # The live lock is gone; never operate on that pathname again.
        File.open("#{stage}/released", File::WRONLY | File::CREAT | File::EXCL, 0o600) {}
        File.unlink("#{retired}/terminal", "#{retired}/owner")
        Dir.rmdir(retired)
      end

      puts(recover(ARGV.fetch(0), ARGV.fetch(1), ARGV[2].to_s.empty? ? nil : ARGV[2], ARGV[3]) ? "released" : "retained")
    RUBY

    def terminal_lock_reaper_command(stage = nil)
      args = [LOCK, "/var/tmp/pub6-mirror.", stage.to_s, "/var/tmp/pub6-acme."]
      "PATH=/usr/local/bin:/usr/bin:/bin ruby -e #{Shellwords.escape(TERMINAL_LOCK_REAPER)} #{Shellwords.join(args)}"
    end

    def recover_completed_mirror_lock
      output = remote("doas -n /bin/sh -ec #{Shellwords.escape(terminal_lock_reaper_command)}").strip
      return false unless output == "released"

      log "lock0: recovered verified terminal lease"
      true
    end

    def acquire_apply_lock!
      command = "doas -n /bin/sh -ec #{Shellwords.escape(apply_lock_claim_script)}"
      LOCK_ATTEMPTS.times do |attempt|
        output = remote(command).strip
        return if output.empty?

        raise Failure, "unrecognized apply lock claim receipt" unless output == LOCK_BUSY
        if attempt == LOCK_ATTEMPTS - 1
          return if recover_completed_mirror_lock && remote(command).strip.empty?
          break
        end

        log "lock0: busy; waiting #{LOCK_RETRY_GAP}s for current owner"
        @sleep.call(LOCK_RETRY_GAP)
      end
      raise Failure, "apply lock stayed occupied; no stale-lock removal attempted"
    end

    # A directory lease can survive a disconnect or SIGKILL. Its age is
    # diagnostic, never proof that an unseen remote mutation has stopped.
    APPLY_LOCK_REPORT_SCRIPT = <<~SH
      path=#{LOCK}
      if [ -L "$path" ]; then echo 'unsafe symlink'; exit 0; fi
      if [ ! -d "$path" ]; then echo 'no directory observed'; exit 0; fi
      stat -f 'uid=%u mode=%Lp modified=%m' "$path"
      if [ -f "$path/owner" ] && [ ! -L "$path/owner" ]; then
        echo 'owner record present'
        if [ "$(stat -f %u "$path/owner")" = 0 ] &&
           [ "$(stat -f %Lp "$path/owner")" = 600 ] &&
           [ "$(stat -f %l "$path/owner")" = 1 ] &&
           [ "$(stat -f %z "$path/owner")" -le 256 ]; then
          read -r kind scope revision nonce < "$path/owner" || true
          case "$kind:$scope:$revision" in
            release:*:*) printf 'owner: %.32s %.32s %.40s\\n' "$kind" "$scope" "$revision" ;;
            *) echo 'owner: non-release lease' ;;
          esac
          if [ -f "$path/terminal" ] && [ ! -L "$path/terminal" ]; then
            echo 'terminal pointer present; recovery did not establish completion'
          else
            echo 'terminal pointer absent; completion unproved'
          fi
        else
          echo 'owner record metadata unsafe'
        fi
      else
        echo 'owner record absent or unsafe'
      fi
    SH

    def report_apply_lock
      remote("doas -n /bin/sh -ec #{Shellwords.escape(APPLY_LOCK_REPORT_SCRIPT)}").each_line do |line|
        log "lock0: #{line.strip}"
      end
      log "lock0: no stale-lock removal attempted"
    rescue Failure => error
      log "lock0: diagnostics unavailable: #{error.message}"
    end

    def admit
      deadline = @clock.call + ADMISSION_WAIT
      first = sample
      loop do
        @sleep.call(SAMPLE_GAP)
        second = sample
        reasons = self.class.pressure(first, second)
        if reasons.empty?
          log "admission0: load #{second[:load].values.join(' ')}, swap #{second[:swap]} KB steady"
          return
        end
        remaining = [(deadline - @clock.call).ceil, 0].max
        log "admission0: waiting, load #{second[:load].values.join(' ')}, swap #{first[:swap]} -> #{second[:swap]} KB"
        log "admission0: #{reasons.join('; ')}; #{remaining}s remaining"
        if remaining.zero?
          report_admission_processes
          raise Failure, "vm23 stayed busy for #{ADMISSION_WAIT / 60} minutes; pending stage not started; earlier preparation retained"
        end
        # The next comparison starts with this observation, not another SSH
        # round trip taken immediately after it. The sampling gap stays fixed.
        first = second
      end
    end

    # One lightweight snapshot on timeout, never a polling process scan.
    # Command names only: arguments can contain service credentials.
    def report_admission_processes
      rows = admission_read("ps -ax -r -o pid,user,pcpu,rss,comm").lines
      log "admission0: process sample (top eight by CPU; RSS in KB)"
      rows.first(9).each { |row| log "process0: #{row.strip}" }
      log "admission0: #{rows.size - 9} additional process rows omitted" if rows.size > 9
    rescue Failure => error
      log "admission0: process sample unavailable: #{error.message}"
    end

    def sample
      load, swap = admission_read("sysctl -n vm.loadavg; swapctl -sk").lines
      { load: self.class.loads(load), swap: self.class.swap_used(swap) }
    end

    # These two fixed, read-only probes cannot leave a mutation in progress.
    # Losing their transport must not strand an otherwise unused apply lock.
    def admission_read(script)
      observe_remote { remote(script) }
    end

    # Only fixed, nonmutating probes may use this boundary.
    def observe_remote
      previous = @host_lock_active
      @host_lock_active = false
      yield
    ensure
      @host_lock_active = previous
    end

    # Schema changes ship only when the operator asks: --migrate.
    def pending_migrations
      known = remote("cd /home/#{@name} && find app/db app/engines __shared/db -path \"*/db/migrate/*.rb\" 2>/dev/null; true")
              .lines.map { File.basename(_1.strip) }
      pending = Dir[File.join(File.dirname(app_dir), "**/db/migrate/*.rb")].map { File.basename(_1) } - known
      return pending.tap { log "compat0: no pending migrations" } if pending.empty?
      raise Failure, "#{pending.size} migrations are not on vm23 (#{pending.first(3).join(', ')}); rerun with --migrate" unless @migrate

      log "compat0: #{pending.size} pending migrations; migrating with this release"
      pending
    end

    # An online backup first, then the staged release's own code migrates the
    # database it shares with the live release, which serves until the swap.
    def migrate!(pending)
      backup = "/home/#{@name}/production.sqlite3.before-#{@sha[0, 12]}-#{SecureRandom.hex(8)}"
      status, check = migration_result!(<<~SH, backup)
        doas su -m #{@name} -c 'umask 077; cd /home/#{@name}/app && test ! -e #{backup} && test ! -L #{backup} && sqlite3 storage/production.sqlite3 ".backup #{backup}" && sqlite3 #{backup} "pragma integrity_check;"'
      SH
      unless status.zero? && check.strip == "ok"
        remote("doas rm -rf /home/#{@name}/release.new")
        raise Failure, "the database backup failed its integrity check; live release untouched: #{check.strip[0, 200]}"
      end
      log "backup0: #{backup} integrity ok"
      status, out = migration_result!(<<~SH, backup)
        doas su -m #{@name} -c 'cd /home/#{@name}/release.new/app && set -a && . /etc/#{@name}.env && set +a && env HOME=/home/#{@name} RAILS_ENV=production BUNDLE_WITHOUT=development:test BUNDLE_VERSION=system RUBY_YJIT_ENABLE=0 nice -n 10 /usr/local/bin/bundle exec bin/rails db:migrate:primary' 2>&1
      SH
      return log("migrate0: #{pending.size} migrations applied") if status.zero?

      remote("doas rm -rf /home/#{@name}/release.new")
      raise Failure, "migration failed; live release files untouched, database may have changed; backup at #{backup}: #{out.strip}"
    end

    # Exit proof distinguishes a completed failure from a disconnected
    # migration that may still be modifying the shared production database.
    def migration_result!(script, backup)
      marker = "pub6-migrate-exit-#{SecureRandom.hex(16)}"
      @lock_handed_off = true
      output = remote(<<~SH)
        rc=0
        (
        #{script}
        ) || rc=$?
        printf '\\n#{marker} %s\\n' "$rc"
      SH
      lines = output.lines
      status = lines.last.to_s.strip[/\A#{Regexp.escape(marker)} (\d+)\z/, 1]
      raise Failure, "native completion marker missing or invalid" unless status && Integer(status).between?(0, 255)

      @lock_handed_off = false
      [Integer(status), lines[0...-1].join.strip]
    rescue Failure, Interrupt, SystemCallError, IOError => error
      raise MigrationUnconfirmed, "database operation completion unproved; apply lock and stage retained; backup: #{backup}: #{error.message}"
    end

    # A fresh private upload directory belongs to this invocation only.
    # Never overwrite another release's archive in the shared /tmp namespace.
    def transfer_and_stage!
      path = "/tmp/pub6-upload.#{SecureRandom.hex(16)}"
      remote("umask 077; mkdir -m 700 #{path}")
      @upload_dir = path
      transfer
      stage
      runnable!
    ensure
      if @upload_dir
        if @lock_handed_off
          log "upload0: retained #{@upload_dir}; remote completion uncertain"
        else
          remote("rm -f #{@upload_dir}/master.tgz #{@upload_dir}/app.tgz; rmdir #{@upload_dir}")
        end
      end
      @upload_dir = nil
    end

    def transfer
      if remote("cat #{BOX_MASTER}/REVISION 2>/dev/null; true").strip != @sha
        copy("#{@work}/master.tgz", "#{@upload_dir}/master.tgz")
        remote(<<~SH)
          doas sh -ec 'cd /home/dev && rm -rf pub6.new && mkdir pub6.new
          nice -n 10 tar -xzf #{@upload_dir}/master.tgz -C pub6.new && echo #{@sha} > pub6.new/pub6/REVISION
          chown -R dev:_pub5ci pub6.new && chmod -R u=rwX,go=rX pub6.new
          if [ -d pub6 ]; then rm -rf pub6.prev; mv pub6 pub6.prev; fi
          mv pub6.new/pub6 pub6 && rmdir pub6.new && rm -f #{@upload_dir}/master.tgz'
        SH
        log "master0: #{BOX_MASTER} at #{@sha}"
      end
      copy("#{@work}/release.tgz", "#{@upload_dir}/app.tgz")
    end

    def enabled_services
      services = remote("rcctl ls on").split & [@name, "#{@name}_jobs"]
      raise Failure, "#{@name} is not enabled on vm23; enabling a service is an operator decision" unless services.include?(@name)

      services
    end

    # Unpacked beside the live release, with the host's state hard-linked in.
    def stage
      remote(<<~SH)
        doas sh -ec 'cd /home/#{@name} && rm -rf release.new && mkdir release.new
        nice -n 10 tar -xzf #{@upload_dir}/app.tgz -C release.new && mv release.new/#{File.basename(@app.deploy_root)} release.new/app
        chown -R #{@name}:$(id -gn #{@name}) release.new && rm -f #{@upload_dir}/app.tgz && cd app
        for p in #{PRESERVE.join(' ')}; do if [ -e "$p" ]; then pax -rw -l -k -pe "$p" ../release.new/app/; fi; done'
      SH
    end

    # As the service will: resolve the installed bundle and find the server.
    # A gem built for another platform, a version vm23 lacks or a missing
    # launcher stops here, before the live release is touched.
    def runnable!
      out, ok = @runner.call("ssh", *ssh_args, <<~SH)
        doas su -m #{@name} -c 'cd #{staged_app} && env HOME=/home/#{@name} RAILS_ENV=production #{bundle_env} sh -c "nice -n 10 /usr/local/bin/bundle check && nice -n 10 /usr/local/bin/bundle exec sh -c \"command -v falcon\""' 2>&1
      SH
      return log("bundle0: installed gems resolve; falcon found") if ok

      remote("doas rm -rf #{staged_root}")
      raise Failure, "the release does not run with the gems installed on vm23; live release untouched: #{out.lines.reject { _1.strip.empty? }.first(3).join.strip[0, 300]}"
    end

    # Where a release waits beside the live one, and how it runs its bundle.
    def staged_root = "/home/#{@name}/release.new"
    def staged_app = "#{staged_root}/app"
    def bundle_env = "BUNDLE_WITHOUT=development:test BUNDLE_VERSION=system"

    def swap_and_restart
      # A failed multi-directory rename may already have moved live state.
      # Do not unlock or attempt another swap without observed recovery.
      @lock_handed_off = true
      remote(swap_script)
      @lock_handed_off = false
      log "swap0: release in place, previous kept beside it"
      @services.each do |service|
        _, ok = @runner.call("ssh", *ssh_args, "doas rcctl restart #{service}")
        next if ok && (service != @name || healthy?)

        rollback
        raise Failure, "#{service} #{ok ? 'did not answer' : 'did not start'} after the restart; previous release restored"
      end
      log "health0: #{@app.domain} #{health_claim}"
    end

    def swap_script
      <<~SH
        doas sh -ec 'cd /home/#{@name} && rm -rf app.prev __shared.prev && mv app app.prev && mv release.new/app app
        mv __shared __shared.prev && mv release.new/__shared __shared && rmdir release.new'
      SH
    end

    def restore_script
      "doas sh -ec 'cd /home/#{@name} && rm -rf app.failed __shared.failed && mv app app.failed && mv app.prev app && mv __shared __shared.failed && mv __shared.prev __shared'"
    end

    def health_claim = "answers /up, / and its stylesheet"

    def installed_healthy?
      up = public_get("/up").first
      status, body = public_get("/")
      stylesheet = body.to_s[%r{href="(/assets/application-[^"]+\.css)"}, 1]
      up == 200 && status == 200 && stylesheet && public_get(stylesheet).first == 200
    end

    def healthy?
      30.times.any? do
        @sleep.call(5)
        installed_healthy?
      end
    end

    # The previous release may not run either; its restart is reported, not retried.
    def rollback
      @lock_handed_off = true
      remote(restore_script)
      @lock_handed_off = false
      @services.each do |service|
        _, ok = @runner.call("ssh", *ssh_args, "doas rcctl restart #{service}")
        log "rollback0: #{service} #{ok ? 'restarted' : 'did not start on the previous release either'}"
      end
      log "rollback0: previous release restored; failed release kept beside it"
    end

    def record(ok, output)
      log "release0: #{ok ? 'PASS' : 'FAIL'} #{output}"
      @ledger&.record(tool: "rails_release", target: "RAILS/#{@name}", ok:, after: @sha, output:)
    end

    def app_dir = "#{@work}/export/#{@app.deploy_root}"

    def build_env = { "PUB6_ROOT" => @root, "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1" }

    def ssh_args = [*SSH, "-i", File.expand_path(@meta.fetch("ssh_identity_file")), @meta.fetch("vps")]

    def remote(script)
      out, ok = @runner.call("ssh", *ssh_args, script)
      raise Failure, "vm23: #{script.lines.first.strip[0, 60]} failed: #{out.strip[0, 300]}" unless ok

      out
    end

    def copy(local, path)
      out, ok = @runner.call("scp", "-q", "-l", BANDWIDTH_KBIT.to_s, *SSH, "-i", File.expand_path(@meta.fetch("ssh_identity_file")),
                             local, "#{@meta.fetch('vps')}:#{path}")
      raise Failure, "transfer #{File.basename(local)} failed: #{out.strip[0, 300]}" unless ok
    end

    def sh!(step, *argv, env: {}, chdir: nil)
      out, ok = @runner.call(*argv, env:, chdir:)
      raise Failure, "#{step}: #{argv.join(' ')} failed:\n#{out}" unless ok

      out
    end

    def public_get(path) = http_get(URI("https://#{@app.domain}#{path}"), {})

    def local_get(port, path, host: @app.domain)
      http_get(URI("http://127.0.0.1:#{port}#{path}"), { "Host" => host, "X-Forwarded-Proto" => "https" })
    end

    def http_get(uri, headers)
      response = release_http(uri, headers:, open_timeout: 10, read_timeout: 30)
      [response.code.to_i, response.body]
    rescue StandardError
      [0, ""]
    end

    # Pin the connection, not the HTTP Host or TLS identity. No proxy, no
    # insecure TLS, and no dependence on a broken recursive lookup.
    def release_http(uri, headers: {}, open_timeout: 3, read_timeout: 3)
      return Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout:, read_timeout:, max_retries: 0) { |http| http.get(uri.request_uri, headers) } unless @origin_ip && uri.host != "127.0.0.1"

      http = Net::HTTP.new(uri.host, uri.port, nil)
      http.ipaddr = @origin_ip
      http.use_ssl = uri.scheme == "https"
      if http.use_ssl?
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.verify_hostname = true
      end
      http.open_timeout = open_timeout
      http.read_timeout = read_timeout
      http.max_retries = 0
      http.start { |connection| connection.get(uri.request_uri, headers) }
    end

    def free_port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }

    def capture(*argv, env: {}, chdir: nil)
      return capture_transport(argv, env:, chdir:) if %w[ssh scp].include?(argv.first)

      out, status = Open3.capture2e(env, *argv, **(chdir ? { chdir: } : {}))
      [out, status.success?]
    end

    # Killing the local transport does not prove that its remote command
    # stopped. Retain the apply lease on ambiguous completion, not a PID guess.
    def capture_transport(argv, env:, chdir:)
      out, status = Master::ProcessRunner.capture([env, *argv], cwd: chdir || @root, timeout: HOST_COMMAND_TIMEOUT)
      if @host_lock_active && (status == 124 || status >= 128)
        @lock_handed_off = true
        # A boolean failure invites callers to compensate immediately.
        # Unknown remote state instead stops all subsequent mutations.
        raise TransportUnconfirmed, "#{argv.first} completion uncertain (exit #{status}); apply lock retained"
      end
      [out, status.zero?]
    rescue Interrupt, SystemCallError => error
      raise unless @host_lock_active

      @lock_handed_off = true
      raise TransportUnconfirmed, "#{argv.first} completion uncertain (#{error.class}); apply lock retained"
    end

    def git(*args)
      env = { "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_INDEX_FILE" => nil,
              "GIT_TERMINAL_PROMPT" => "0", "GIT_SSH_COMMAND" => "ssh -o BatchMode=yes -o StrictHostKeyChecking=yes" }
      out, ok = @runner.call("git", "--no-replace-objects", "-C", @root, *args, env:, chdir: nil)
      raise Failure, "git #{args.join(' ')}: #{out.strip}" unless ok

      out.strip
    end

    def log(line)
      @io.puts(line)
      @io.flush
    end
  end

  # One workstation invocation, one exact revision, one application at a time.
  # The existing release owners retain their host lock and rollback authority.
  class FleetRelease < RailsRelease
    DnsBaselinePending = Class.new(Failure)
    VERIFY_TIMEOUT = 45 * 60

    class PublicDnsPending < Failure
      attr_reader :ready_domains, :secondary_only

      def initialize(ready_domains, secondary_only: [])
        @ready_domains = ready_domains.freeze
        @secondary_only = secondary_only.freeze
        super("public DNS admission incomplete; resolve the reported delegation, replication or ingress failures")
      end
    end

    def initialize(root:, target:, state_dir:, io: $stdout, ledger: nil, migrate: false, runner: nil, release_factory: nil)
      super(root:, app: target, io:, ledger:, migrate:, runner:)
      @state_dir = state_dir
      @follow_runner = runner || method(:stream_follow)
      @verification_runner = runner || method(:capture_verification)
      @release_factory = release_factory || ->(app, **options) {
        (app.deploy_group == "master" ? MasterWebRelease : RailsRelease).new(**options)
      }
    end

    # A scheduler tick explicitly advances only a dedicated clean checkout.
    # Load the newly published deployer in a fresh process, never stale Ruby.
    def follow
      raise Failure, "release preparation prohibited on the production host" if Master::ProductionHost.detected?
      raise Failure, "unknown fleet scope #{@name}" unless %w[all rails openbsd acme dns dns-prepare dns-topology certificates readiness cutover].include?(@name)

      with_local_lease("fleet-follow.lock") do
        scheduled = ENV["MASTER_DEPLOY_SCHEDULED"] == "1"
        previous_revision = nil
        3.times do |attempt|
          sync_fleet_checkout
          raise Failure, "origin/main did not advance; refusing repeated release" if @sha == previous_revision

          previous = follow_attempt if scheduled
          settled = settled_follow_attempt(previous)
          return settled if settled
          write_follow_attempt("INCONCLUSIVE") if scheduled
          return @sha if run_fleet_deploy(scheduled)

          raise Failure, "origin/main advanced during three consecutive attempts; retry when publication settles" if attempt == 2

          previous_revision = @sha
          log "redeploy0: origin/main advanced; restarting from a fresh clean revision (attempt #{attempt + 2}/3)"
        end
      end
    end

    def run
      raise Failure, "release preparation prohibited on the production host" if Master::ProductionHost.detected?

      inventory, selected = select_fleet_apps
      with_local_lease("fleet-release.lock") do
        timed_stage("identity") { prepare_fleet_release! }
        timed_stage("verification") { verify_apps!(selected) } unless selected.empty?
        timed_stage("preparation") { manual_fleet_preparation! }
        dns_updates = timed_stage("readiness") { fleet_readiness!(inventory) } if %w[all readiness cutover].include?(@name)
        selected = select_cutover_apps(inventory, selected)
        timed_stage("verification") { verify_apps!(selected) } if @name == "cutover"
        assert_revision!
        timed_stage("dns") { release_dns_updates!(dns_updates) } if %w[all cutover].include?(@name)
        timed_stage("dns-prepare") { prepare_dns_sources! } if @name == "dns-prepare"
        timed_stage("certificates") { issue_certificates! } if @name == "certificates"
        selected, completed = timed_stage("cutover") { cutover_apps!(selected) }
        timed_stage("mirror") { release_mirror! } if %w[all openbsd acme dns dns-topology].include?(@name)
        completed = timed_stage("master") { launch_master_if_reviewed!(selected, completed) }
        timed_stage("apps") { release_remaining_apps!(selected, completed) }
        timed_stage("acceptance") { complete_fleet_release!(completed) }
        @sha
      end
    rescue Failure => error
      @ledger&.record(tool: "fleet_release", target: @name, ok: false, after: @sha, output: error.message)
      raise
    end

    private

    def timed_stage(name)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      log "stage0: #{name}: start"
      yield
    ensure
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      log "stage0: #{name}: #{format('%.1f', elapsed)}s#{$! ? ' (interrupted or failed)' : ''}"
    end

    def sync_fleet_checkout
      with_local_lease("fleet-release.lock") do
        ensure_clean_branch!
        git("fetch", "--quiet", "origin", "main")
        upstream = git("rev-parse", "--verify", "refs/remotes/origin/main")
        git("merge", "--ff-only", upstream)
        ensure_clean_branch!
        @sha = git("rev-parse", "--verify", "HEAD")
        raise Failure, "checkout did not advance to the fetched revision" unless @sha == upstream
      end
    end

    def settled_follow_attempt(previous)
      return nil unless previous && previous.fetch("revision") == @sha

      if previous.fetch("status") == "PASS"
        log "follow0: #{@sha} already released by a scheduled tick; no activation"
        return @sha
      end
      raise Failure, "scheduled revision #{@sha} already attempted; inspect logs and use a manual follow to retry"
    end

    def run_fleet_deploy(scheduled)
      args = [RbConfig.ruby, File.join(@root, "MASTER/bin/master"), "deploy", @name, "--release"]
      args << "--migrate" if @migrate
      token = SecureRandom.hex(24)
      out, ok, retry_requested, partial = @follow_runner.call(*args, env: { "MASTER_DEPLOY_REVISION" => @sha, "MASTER_DEPLOY_RETRY_TOKEN" => token }, chdir: @root)
      log out unless out.empty?
      status = ok ? "PASS" : (retry_requested || partial) ? "INCONCLUSIVE" : "FAIL"
      write_follow_attempt(status) if scheduled || File.exist?(follow_attempt_path)
      raise PartialRelease, "fleet application release at #{@sha}; secondary DNS still pending; see preceding receipts" if partial && !ok && !retry_requested
      return false if retry_requested && !ok

      operation = @name == "readiness" ? "readiness check" : "fleet release"
      raise Failure, "#{operation} did not pass at #{@sha}" unless ok

      true
    end

    def select_fleet_apps
      inventory = Inventory.new(root: @root)
      selected = case @name
                 when "all" then inventory.ordered_apps(degraded: true)
                 when "rails" then inventory.ordered_apps(group: "rails")
                 when "openbsd", "acme", "dns", "dns-prepare", "dns-topology", "certificates", "readiness", "cutover" then []
                 else raise Failure, "unknown fleet scope #{@name}"
                 end
      raise Failure, "empty fleet scope" if selected.empty? && !%w[openbsd acme dns dns-prepare dns-topology certificates readiness cutover].include?(@name)
      raise Failure, "invalid fleet inventory: #{inventory.mirror_errors.join('; ')}" unless inventory.mirror_errors.empty?

      [inventory, selected]
    end

    def prepare_fleet_release!
      @meta = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml")).fetch("meta")
      @sha = fleet_revision
      expected = ENV["MASTER_DEPLOY_REVISION"]
      raise Failure, "unattended revision changed before dispatch" if expected && expected != @sha

      verify_host
      raise Failure, "cutover requires a manual invocation" if @name == "cutover" && ENV["MASTER_DEPLOY_SCHEDULED"] == "1"
    end

    # Refuse an unresolved lease before DNS work or application staging.
    # A recognized mirror terminal pointer may use its existing verifier.
    # Actual mutations still acquire the shared lease independently.
    def preflight_apply_lock!(recover: false)
      state = root_script(<<~SH).strip
        path=#{LOCK}
        if [ ! -e "$path" ] && [ ! -L "$path" ]; then
          echo absent
        elif [ -d "$path" ] && [ ! -L "$path" ] &&
             [ -f "$path/terminal" ] && [ ! -L "$path/terminal" ]; then
          echo terminal
        else
          echo occupied
        fi
      SH
      return if state == "absent"
      return if recover && state == "terminal" && recover_completed_mirror_lock

      report_apply_lock
      raise Failure, "apply lock unresolved before preparation; no deployment attempted"
    end

    def manual_fleet_preparation!
      return unless manual_fleet?

      preflight_apply_lock!(recover: true)
      prepare_fleet_domains!
      review_startup_changes!
    end

    def select_cutover_apps(inventory, selected)
      return selected unless @name == "cutover"
      raise Failure, "no changed Rails ingress; use ordinary /redeploy" if @cutover_routes.nil? || @cutover_routes.empty?

      selected = inventory.ordered_apps(group: "rails").select { |app| @cutover_routes.key?(app.name) }
      raise Failure, "cutover includes unsupported backend" unless selected.map(&:name).sort == @cutover_routes.keys.sort

      selected
    end

    def cutover_apps!(selected)
      return [selected, []] unless @name == "cutover" || (manual_fleet? && @cutover_routes && !@cutover_routes.empty?)

      affected = selected.select { |app| @cutover_routes.key?(app.name) && app.deploy_group == "rails" }
      raise Failure, "cutover includes unsupported backend" unless affected.map(&:name).sort == @cutover_routes.keys.sort

      cutover!(affected)
      [selected - affected, affected.map(&:name)]
    end

    def launch_master_if_reviewed!(selected, completed)
      return completed unless manual_fleet? && @startup_review&.key?(MASTER_LAUNCHER)

      master = selected.find { |app| app.name == "master" && app.deploy_group == "master" }
      raise Failure, "MASTER transition requires the MASTER application" unless master

      release_master_launcher!(master)
      completed << master.name
      selected.delete(master)
      completed
    end

    def origin_release_options
      @origin_ip ? { origin_ip: @origin_ip } : {}
    end

    def release_remaining_apps!(selected, completed)
      selected.each do |app|
        assert_revision!
        release = @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                        migrate: @migrate && app.deploy_group == "rails", revision: @sha, reuse: true, **origin_release_options)
        begin
          actual = release.run
          raise Failure, "#{app.name}: wrong release revision #{actual}" unless actual == @sha
        rescue RevisionAdvanced
          raise
        rescue Failure => error
          raise Failure, "#{error.message}; already released: #{completed.empty? ? 'none' : completed.join(', ')}"
        end
        completed << app.name
      end
    end

    def complete_fleet_release!(completed)
      verify_fleet_postconditions!
      assert_revision!
      if @degraded_dns_domains
        log "fleet0: INCONCLUSIVE #{@sha}; applications verified: #{completed.join(' ')}; secondary pending: #{@degraded_dns_domains.join(', ')}"
        raise PartialRelease, "applications released; secondary DNS pending for #{@degraded_dns_domains.join(', ')}"
      end
      log "fleet0: PASS #{@sha} #{completed.join(' ')}"
      @ledger&.record(tool: "fleet_release", target: @name, ok: true, after: @sha, output: completed.join(", "))
    end

    def verify_fleet_postconditions!
      return unless @name == "all"

      assert_revision!
      verify_web_services!(%w[httpd relayd])
      release_boot_policy! if manual_fleet? && @startup_review&.key?(BOOT_CONFIG)
      if @startup_review && !@startup_review.empty?
        expected_startup = @startup_review.transform_values { |pair| pair.last }
        raise Failure, "startup mirror postcondition failed" unless mirror_hashes(expected_startup.keys) == expected_startup
      end
    end

    # Keep the fresh deployer process, but report each line as it arrives.
    # stdin stays closed; explicit approvals use the controlling terminal.
    def stream_follow(*argv, env:, chdir:)
      Open3.popen2e(env, *argv, chdir:) do |input, output, child|
        input.close
        retry_requested = false
        partial = false
        token = env["MASTER_DEPLOY_RETRY_TOKEN"]
        output.each_line do |line|
          if token && line.chomp == "redeploy-retry0: #{token}"
            retry_requested = true
            next
          end
          if token && line.chomp == "redeploy-partial0: #{token}"
            partial = true
            next
          end
          @io.write(line)
          @io.flush
        end
        status = child.value
        ok = status.success?
        if token && partial && !retry_requested && status.exitstatus == 2
          ["", false, false, true]
        else
          token ? ["", ok, retry_requested && status.exitstatus == 2 && !partial] : ["", ok]
        end
      end
    end

    def follow_attempt_path = File.join(@state_dir, "follow-#{@name}.json")

    def follow_attempt
      path = follow_attempt_path
      return unless File.exist?(path) || File.symlink?(path)

      File.open(path, File::RDONLY | File::NOFOLLOW) do |file|
        stat = file.stat
        raise Failure, "unsafe follow receipt" unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero? && stat.size <= 4096

        row = JSON.parse(file.read)
        unless row.is_a?(Hash) && row["revision"].to_s.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/) && %w[PASS FAIL INCONCLUSIVE].include?(row["status"])
          raise Failure, "invalid follow receipt"
        end
        row
      end
    rescue JSON::ParserError
      raise Failure, "invalid follow receipt"
    end

    def write_follow_attempt(status)
      require "tempfile"
      Tempfile.create(["follow-", ".json"], @state_dir) do |file|
        file.write(JSON.generate(revision: @sha, status:, at: @clock.call.utc.iso8601) + "\n")
        file.flush
        file.fsync
        File.rename(file.path, follow_attempt_path)
      end
    end

    def with_local_lease(name)
      FileUtils.mkdir_p(@state_dir, mode: 0o700)
      directory = File.lstat(@state_dir)
      raise Failure, "unsafe fleet state directory" unless directory.directory? && directory.uid == Process.euid && (directory.mode & 0o077).zero?
      File.open(File.join(@state_dir, name), File::RDWR | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |lease|
        raise Failure, "unsafe fleet lease" unless lease.stat.file? && lease.stat.uid == Process.euid && lease.stat.nlink == 1 && (lease.stat.mode & 0o077).zero?
        raise Failure, "another fleet operation is active: #{name}" unless lease.flock(File::LOCK_EX | File::LOCK_NB)

        yield
      end
    end

    def ensure_clean_branch!
      unless git("branch", "--show-current") == "main" &&
             git("status", "--porcelain=v1", "--untracked-files=all").empty?
        raise Failure, "fleet requires a clean main checkout"
      end
    end

    def fleet_revision
      ensure_clean_branch!
      git("fetch", "--quiet", "origin", "main")
      sha = git("rev-parse", "--verify", "HEAD")
      upstream = git("rev-parse", "--verify", "origin/main")
      if upstream != sha
        if (!@lock_handed_off || @mirror_revision_check) && (ENV["MASTER_DEPLOY_REVISION"] == sha || @sha == sha)
          git("merge-base", "--is-ancestor", sha, upstream)
          error = @lock_handed_off ? MirrorRevisionAdvanced : RevisionAdvanced
          raise error, "origin/main advanced from #{sha} to #{upstream}; restart from clean main"
        end
        raise Failure, "fleet requires clean main at fresh origin/main"
      end

      sha
    end

    def assert_revision!
      raise Failure, "fleet revision changed during release" unless fleet_revision == @sha
    end

    def verify_apps!(apps)
      checks = []
      checks << ["MASTER", ["-S", "rake", "verify"], "MASTER"] if apps.any? { |app| app.deploy_group == "master" }
      checks.concat(apps.map { |app| [app.name, ["bin/ci"], app.deploy_root] })
      failures = checks.filter_map do |name, args, path|
        assert_revision!
        log "verify0: #{name}: start"
        failure = verification_failure(name, args, path)
        verify_result_revision!(failure)
        log(failure ? "verify0: #{name} FAIL" : "verify0: #{name} #{@sha} PASS")
        failure
      end
      raise Failure, failures.join("\n") unless failures.empty?
    end

    def verify_result_revision!(diagnostics)
      assert_revision!
    rescue Failure
      log(diagnostics) if diagnostics
      raise
    end

    def verification_failure(name, args, path)
      argv = [RbConfig.ruby, *args]
      out, ok = @verification_runner.call(*argv, chdir: File.join(@root, path), env: {})
      "#{name} verification: #{argv.join(' ')} failed:\n#{out}" unless ok
    rescue RevisionAdvanced
      raise
    rescue Failure, SystemCallError => error
      "#{name} verification: #{error.message}"
    end

    def capture_verification(*argv, chdir:, env:)
      out, code = Master::ProcessRunner.capture([env, *argv], cwd: chdir, timeout: verification_timeout)
      [out, code.zero?]
    end

    def verification_timeout
      value = ENV["MASTER_VERIFY_TIMEOUT"]
      return VERIFY_TIMEOUT if value.nil?

      seconds = Integer(value, 10, exception: false) if value.match?(/\A[0-9]{1,4}\z/)
      raise Failure, "MASTER_VERIFY_TIMEOUT must be 1..7200 seconds" unless seconds&.between?(1, 7200)

      seconds
    end

    # Maintenance files and existing web configuration have a guarded apply
    # lane. ACME configuration can be staged without issuance or a restart.
    # Firewall, SSH, privilege, authoritative DNS and cron remain separately guarded.
    WEB_CONFIG = { "/etc/httpd.conf" => "httpd", "/etc/relayd.conf" => "relayd" }.freeze
    ACME_CONFIG = "/etc/acme-client.conf"
    HTTP_CONFIG = "/etc/httpd.conf"
    NSD_CONFIG = "/var/nsd/etc/nsd.conf"
    DNS_SIGNER = "/usr/local/bin/nsd-resign"
    def mirror_entries(scope)
      git("ls-tree", "-r", @sha, "--", scope).lines.to_h do |line|
        metadata, source = line.chomp.split("\t", 2)
        mode, type, oid = metadata.split
        relative = source.to_s.delete_prefix("OPENBSD/mirror/")
        unless type == "blob" && %w[100644 100755].include?(mode) &&
               relative.match?(%r{\A(?:etc|usr/local|var/nsd)/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) &&
               (relative.split("/") & %w[. ..]).empty?
          raise Failure, "unsafe mirror entry #{line.inspect}"
        end

        bytes = mirror_blob(oid)
        ["/#{relative}", { source:, mode: mode.delete_prefix("100"), bytes:, hash: Digest::SHA256.hexdigest(bytes) }]
      end
    end

    def release_mirror!(dns_path: nil, confirm_unsigned: nil)
      raise Failure, "invalid targeted DNS source" if dns_path && (@name != "dns" || !admitted_dns_paths.include?(dns_path))

      scope = case @name
              when "acme" then "OPENBSD/mirror#{ACME_CONFIG}"
              when "httpd" then "OPENBSD/mirror#{HTTP_CONFIG}"
              when "dns" then "OPENBSD/mirror/var/nsd/zones/master"
              when "dns-topology" then "OPENBSD/mirror#{NSD_CONFIG}"
              else "OPENBSD/mirror"
              end
      scope = "OPENBSD/mirror#{dns_path}" if dns_path
      entries = mirror_entries(scope)
      if manual_fleet? && @startup_review
        # These two files have their own release owner and ordering.
        entries = entries.reject { |path, _| @startup_review.key?(path) }
      end
      raise Failure, "empty OPENBSD mirror" if entries.empty?

      locked do
        apply_mirror_transaction!(entries, confirm_unsigned:)
      end
      log "mirror0: #{entries.size} tracked files match"
    end

    def apply_mirror_transaction!(entries, confirm_unsigned: nil)
      verify_dns_topology! if @name == "dns"
      verify_topology_sources! if @name == "dns-topology"
      actual = mirror_hashes(entries.keys)
      changed = entries.select { |path, entry| actual[path] != entry[:hash] }
      contact_before = soa_contact_admission(changed, actual)
      blocked = changed.reject do |path, entry|
        (path == @soa_contact_repair && contact_before) || mirror_transition_admitted?(path, entry, actual.fetch(path))
      end
      blocked.each { |path, entry| log "mirror0: BLOCKED #{mirror_blocker(path, entry, actual.fetch(path))}" }
      raise Failure, "OPENBSD mirror has #{blocked.size} unadmitted changes; no files installed" unless blocked.empty?

      return verify_mirror_postcondition!(entries, actual) if changed.empty?

      changed.each_value { |entry| verify_mirror_source!(entry) }
      prepare_dns_change!(changed, contact_before) if @name == "dns"
      prepare_topology_update!(confirm_unsigned:) if @name == "dns-topology"
      assert_revision!
      admit
      apply_mirror_files!(changed, actual, entries.transform_values { |entry| entry[:hash] })
    end

    # The single-file SOA contact repair carries an operator-confirmed
    # preimage; without it the repair is just another unadmitted change.
    def soa_contact_admission(changed, actual)
      return nil unless @name == "dns" && @soa_contact_repair && changed.keys == [@soa_contact_repair]

      path = @soa_contact_repair
      previous = @soa_contact_reviewed_bytes
      desired = changed.fetch(path).fetch(:bytes)
      # The fresh locked inventory and worker both verify the live hash.
      # Reuse only the exact reviewed public bytes, never an earlier verdict.
      return nil unless previous && Digest::SHA256.hexdigest(previous) == actual.fetch(path)
      return nil unless StaticDns.soa_contact_update?(dns_domain(path), previous, desired)

      previous
    end

    def verify_mirror_postcondition!(entries, actual)
      raise Failure, "OPENBSD mirror postcondition failed" unless actual == entries.transform_values { |entry| entry[:hash] }
      verify_primary_topology! if @name == "dns-topology"
    end

    def prepare_dns_change!(changed, contact_before)
      if @soa_contact_repair
        raise Failure, "unexpected SOA repair scope" unless changed.keys == [@soa_contact_repair]

        raise Failure, "SOA contact repair preimage differs" unless contact_before
        prepare_soa_contact_repair!(@soa_contact_repair)
      else
        prepare_dns_update!(changed.keys)
      end
    end

    def manual_fleet?
      @name == "all" && ENV["MASTER_DEPLOY_SCHEDULED"] != "1"
    end

    MASTER_LAUNCHER = "/etc/rc.d/master"
    BOOT_CONFIG = "/etc/rc.conf.local"
    STARTUP_PATHS = [MASTER_LAUNCHER, BOOT_CONFIG].freeze

    # Operator-approved 2026-12-10 vm23 migration. No approval of future drift.
    APPROVED_STARTUP = {
      BOOT_CONFIG => %w[
        c4b5807410d8913d083a626daad267227e7f95285e538eb2ad7ee4bc1cbf2778
        e9e2cc2595bbcce7131a2c2d3ee6ca89a24710a80d0ac4ab33ccfe522adcd574
      ].freeze,
      MASTER_LAUNCHER => %w[
        398193a4d268d009286c9bcec94788789f6f54ffbe0c3e7fa88b860230aef727
        a08abce1563c27b71672b396039090435f74153e0ac8ec5b2458beb4f21e6189
      ].freeze
    }.freeze
    APPROVED_FIRST_TRANSFER = %w[amber.nu bsdports.net].freeze
    APPROVED_RETIREMENT = %w[
      amberapp.art amstrdam.nl antibettingblog.com anticasinoblog.com
      antigamblingblog.com austn.us brdeaux.fr brmingham.uk brssels.be
      bsddocs.org chcago.us discordb.org dllas.us dnver.us dtroit.us
      foball.no foodielicio.us freehelp.legal gdnsk.pl glasgw.uk gtebrg.se
      hlsinki.fi houstn.us kbenhvn.dk lchtenstein.li lisbon.pt longyearbyn.no
      lverpool.uk mlan.it mlmoe.se mnchester.uk mnnesota.com mrseille.fr
      newyrk.us prtland.com pub.attorney pub.healthcare reykjavk.is
      rottrdam.nl stacyspassion.com stholm.se trmso.no utrcht.nl wrsawa.pl zrich.ch
    ].freeze

    # Unknown, host-specific startup files are reviewed on the workstation,
    # not uploaded to an LLM or accepted by an ambient environment flag.
    # Approval lives only for this pinned invocation.
    def review_startup_changes!
      raise Failure, "startup review requires manual redeploy" unless manual_fleet?

      @startup_review = {}
      actual = mirror_hashes(STARTUP_PATHS)
      STARTUP_PATHS.each do |path|
        desired = pinned_mirror_bytes(path)
        after = Digest::SHA256.hexdigest(desired)
        before = actual.fetch(path)
        next if before == after

        old = startup_preimage(path, before)
        boot_policy(old, desired) if path == BOOT_CONFIG
        if manual_fleet? && APPROVED_STARTUP[path] == [before, after]
          log "redeploy0: #{path}: approved exact startup transition"
        else
          confirm_startup_change!(path, old, desired, before, after)
        end
        @startup_review[path] = [before, after]
      end
    end

    def startup_preimage(path, hash)
      raise Failure, "unsafe startup preimage: #{path}" unless STARTUP_PATHS.include?(path) && hash.match?(/\A[0-9a-f]{64}\z/)

      encoded = root_script(<<~SH)
        test -f '#{path}' && test ! -L '#{path}' || exit 1
        test "$(stat -f %u '#{path}')" = 0
        test "$(stat -f %l '#{path}')" = 1
        mode=$(stat -f %Lp '#{path}')
        test "$((0$mode & 022))" -eq 0
        test "$(stat -f %z '#{path}')" -le 65536
        test "$(sha256 -q '#{path}')" = '#{hash}'
        /usr/bin/openssl base64 -A -in '#{path}'
      SH
      bytes = Base64.strict_decode64(encoded.strip).force_encoding(Encoding::UTF_8)
      unless Digest::SHA256.hexdigest(bytes) == hash && bytes.valid_encoding? && !bytes.match?(/[\x00-\x08\x0b-\x1f\x7f]/)
        raise Failure, "startup preimage changed or contains unsafe terminal bytes: #{path}"
      end

      bytes
    rescue ArgumentError
      raise Failure, "invalid startup preimage encoding: #{path}"
    end

    def confirm_startup_change!(path, old, desired, before, after)
      Dir.mktmpdir("startup-review-") do |dir|
        previous, replacement = %w[installed desired].map { |name| File.join(dir, name) }
        File.binwrite(previous, old)
        File.binwrite(replacement, desired)
        diff, status = Open3.capture2e("diff", "-u", previous, replacement)
        raise Failure, "cannot compare #{path}" unless status.exitstatus == 1

        File.open("/dev/tty", "r+") do |tty|
          tty.puts "redeploy0: review #{path}\ninstalled=#{before}\ndesired=#{after}"
          tty.puts diff
          tty.puts(path == MASTER_LAUNCHER ? "The old launcher and application are retained for rollback." :
                   "This changes boot policy, not the running services.")
          tty.print "Apply this exact change? [y/N] "
          tty.flush
          raise Failure, "startup change declined: #{path}" unless tty.gets.to_s.strip.downcase == "y"
        end
      end
    rescue SystemCallError, IOError
      raise Failure, "startup changes require local terminal review; rerun redeploy in a terminal"
    end

    def startup_approved?(path, entry, before)
      STARTUP_PATHS.include?(path) && manual_fleet? && @startup_review&.fetch(path, nil) == [before, entry.fetch(:hash)] &&
        entry.fetch(:source) == "OPENBSD/mirror#{path}" &&
        Digest::SHA256.hexdigest(entry.fetch(:bytes)) == entry.fetch(:hash)
    end

    # OpenBSD's rc.conf.local is a literal key/value file; never source it
    # as shell code on the workstation. Preserve all non-package flags.
    def boot_settings(bytes)
      values = {}
      bytes.each_line do |line|
        line = line.strip
        next if line.empty? || line.start_with?("#")

        match = /\A([a-zA-Z_][a-zA-Z0-9_]*)=(?:"([a-zA-Z0-9_ .\/-]*)"|'([a-zA-Z0-9_ .\/-]*)'|([a-zA-Z0-9_ .\/-]*))\z/.match(line)
        raise Failure, "nonliteral or duplicate startup setting; preserve host-specific policy" unless match && !values.key?(match[1])

        values[match[1]] = (match[2] || match[3] || match[4]).strip
      end
      values
    end

    def boot_policy(old, desired)
      before, after = [old, desired].map { |bytes| boot_settings(bytes) }
      before_apps, after_apps = [before, after].map { |settings| settings.delete("pkg_scripts").to_s.split }
      retired = %w[mrdamascy master_next]
      # rcctl may leave an explicit NO flag for a retired, disabled service.
      # Do not discard an enabled service's flags or any other host settings.
      retired.each do |name|
        key = "#{name}_flags"
        before.delete(key) if before[key] == "NO" && !after.key?(key) && !before_apps.include?(name)
      end
      unless before == after && after_apps == %w[master brgen amber bsdports brgen_jobs] &&
             (after_apps - before_apps).empty? && before_apps.uniq == before_apps &&
             (before_apps - after_apps - retired).empty?
        raise Failure, "startup policy differs beyond retired package services; preserve host-specific settings"
      end

      before_apps - after_apps
    end

    def release_boot_policy!
      locked do
        entries = mirror_entries("OPENBSD/mirror#{BOOT_CONFIG}")
        entry = entries.fetch(BOOT_CONFIG)
        actual = mirror_hashes(entries.keys)
        before = actual.fetch(BOOT_CONFIG)
        return if before == entry.fetch(:hash)
        raise Failure, "startup policy changed after approval" unless startup_approved?(BOOT_CONFIG, entry, before)

        removed = boot_policy(startup_preimage(BOOT_CONFIG, before), entry.fetch(:bytes))
        enabled = remote("/usr/sbin/rcctl ls on").split
        required = %w[sshd nsd httpd relayd master brgen amber bsdports brgen_jobs]
        raise Failure, "required services are not enabled" unless (required - enabled).empty?

        assert_revision!
        apply_mirror_files!(entries, actual, entries.transform_values { |row| row.fetch(:hash) },
                            boot_enabled: (enabled - removed).sort)
      end
    end

    def release_master_launcher!(app)
      Dir.mktmpdir("master-cutover-") do |work|
        child = @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                      migrate: false, revision: @sha, reuse: false, **origin_release_options)
        child.prepare_cutover!(work, hosts: [])
        assert_revision!
        locked do
          admit
          entries = mirror_entries("OPENBSD/mirror#{MASTER_LAUNCHER}")
          entry = entries.fetch(MASTER_LAUNCHER)
          actual = mirror_hashes(entries.keys)
          raise Failure, "MASTER launcher changed after approval" unless startup_approved?(MASTER_LAUNCHER, entry, actual.fetch(MASTER_LAUNCHER))

          verify_mirror_source!(entry)
          child.stage_launcher_cutover!(owner: @lock_owner)
          assert_revision!
          apply_mirror_files!(entries, actual, entries.transform_values { |row| row.fetch(:hash) }, master_cutover: child)
        end
      end
    end

    def with_release_scope(scope)
      original = @name
      @name = scope
      yield
    ensure
      @name = original
      # The pre-activation snapshot belongs only to its topology transaction.
      # Subsequent contact repairs or daily re-signing may advance serials.
      @topology_snapshot = nil if scope == "dns-topology"
    end

    # Resume from authenticated host state, never from a presumed successful
    # prior command. Reuse the same pinned revision and existing host locks.
    # Scheduled ticks remain noninteractive and cannot admit a new topology.
    def prepare_fleet_domains!
      state = dns_source_state

      # Reconcile only the observed primary-directory ownership drift before
      # asking for DNS approvals. The shared apply lock protects this change.
      reconcile_dns_directory! if state[:missing]

      # Inspect the actual known topology before any first-use mutation.
      new_domains = nil
      new_domains = review_topology_change!(state[:nsd_installed]) if state[:topology_changed]
      stage_fleet_domains!(state, new_domains)

      # The registrar is outside the host transaction. Show only DS values
      # independently confirmed by both authorities, never publish them here.
      begin
        verify_public_domains!
      rescue PublicDnsPending => error
        unless admit_secondary_degradation!(error)
          prepare_ready_certificates!(error.ready_domains)
          raise error
        end
        prepare_http_challenge_config!
        prepare_ready_certificates!(error.ready_domains | error.secondary_only)
        assert_revision!
        return
      end
      prepare_http_challenge_config!
      # Always reconcile certificate material on manual redeploy. A prior
      # run may have issued the last certificate but stopped before its links.
      # The issuer requests only missing chains and never restarts relayd.
      log "redeploy0: reconciling certificate material"
      issue_certificates!
      assert_revision!
    end

    def dns_source_state
      paths = admitted_dns_paths
      signed = paths.map { |path| "#{path}.signed" }
      expected = [ACME_CONFIG, NSD_CONFIG].to_h do |path|
        [path, Digest::SHA256.hexdigest(pinned_mirror_bytes(path))]
      end
      actual = mirror_hashes(paths + signed + expected.keys)
      {
        missing: (paths + signed).any? { |path| actual.fetch(path) == "missing" },
        topology_changed: actual.fetch(NSD_CONFIG) != expected.fetch(NSD_CONFIG),
        acme_changed: actual.fetch(ACME_CONFIG) != expected.fetch(ACME_CONFIG),
        nsd_installed: actual.fetch(NSD_CONFIG)
      }
    end

    def review_topology_change!(installed)
      previous = mirror_preimage("OPENBSD/mirror#{NSD_CONFIG}", installed)
      raise Failure, "unknown NSD preimage: #{installed}; operator review required" unless previous

      previous_names = topology_names(previous)
      desired_names = topology_names(pinned_mirror_bytes(NSD_CONFIG))
      retired = previous_names - desired_names
      confirm_retirement!(retired) unless retired.empty?
      desired_names - previous_names
    end

    def stage_fleet_domains!(state, new_domains)
      if state[:missing]
        log "redeploy0: preparing missing signed DNS sources"
        prepare_dns_sources!
        assert_revision!
      end
      if state[:acme_changed]
        log "redeploy0: admitting ACME configuration"
        with_release_scope("acme") { release_mirror! }
        assert_revision!
      end
      if state[:topology_changed]
        log "redeploy0: activating admitted DNS topology"
        with_release_scope("dns-topology") { release_mirror!(confirm_unsigned: method(:confirm_unsigned_delegation!)) }
        assert_revision!
        wait_for_secondary!((new_domains + Array(@unsigned_preserved_domains)).uniq)
      end

      # A previous activation may have succeeded before a secondary transfer.
      # Reconcile replication even when the tracked topology already matches.
      repair_soa_contacts!
      retry_secondary_transfers! unless state[:topology_changed]
    end

    # Reconcile exact source metadata and known historical zone transitions.
    # An ordinary transition still needs its own fully healthy DNS baseline;
    # unrelated secondary failures must not prevent that independent work.
    def repair_soa_contacts!
      paths = admitted_dns_paths
      return if paths.empty?

      reconcile_dns_file_ownership!(paths)
      actual = mirror_hashes(paths)
      paths.each do |path|
        desired = pinned_mirror_bytes(path)
        next if actual.fetch(path) == Digest::SHA256.hexdigest(desired)

        previous = soa_contact_preimage(path, actual.fetch(path), desired, report: true)
        unless previous
          reconcile_known_zone_update!(path, actual.fetch(path), desired)
          next
        end

        log "dns0: reconciling source metadata for #{dns_domain(path)}"
        @soa_contact_repair = path
        @soa_contact_reviewed_bytes = previous.freeze
        with_release_scope("dns") { release_mirror!(dns_path: path) }
      ensure
        @soa_contact_repair = nil
        @soa_contact_reviewed_bytes = nil
      end
    end

    def reconcile_known_zone_update!(path, installed, desired)
      hash = Digest::SHA256.hexdigest(desired)
      unless known_mirror_preimage?("OPENBSD/mirror#{path}", installed, desired: hash)
        log "dns0: #{dns_domain(path)}: unknown record drift; installed=#{installed}; desired=#{hash}"
        return
      end

      log "dns0: #{dns_domain(path)}: checking ordinary zone update against its own public baseline"
      with_release_scope("dns") { release_mirror!(dns_path: path) }
    rescue DnsBaselinePending => error
      # This exception is raised only before the mirror worker is launched.
      # An ambiguous or failed transaction is never silently deferred.
      raise if @lock_handed_off

      log "dns0: #{dns_domain(path)}: zone update deferred: #{error.message}"
    end

    # Older installations may predate the repository's retained history.
    # Read only the public unsigned source, never private signing material.
    # Accept it solely when the complete bytes transform to the pinned source
    # by a verified metadata edit. The locked transaction rechecks the hash,
    # safe parents and source type before any replacement.
    def soa_contact_preimage(path, hash, desired, report: false)
      return unless dns_source?(path) && admitted_dns_paths.include?(path) && hash.match?(/\A[0-9a-f]{64}\z/)

      previous = mirror_preimage("OPENBSD/mirror#{path}", hash)
      unless previous
        quoted = Shellwords.escape(path)
        previous = root_script(<<~SH)
          for dir in /var /var/nsd /var/nsd/zones /var/nsd/zones/master; do
            test ! -L "$dir" && test -d "$dir" || exit 1
            test "$(stat -f %u "$dir")" = 0 || exit 1
            mode=$(stat -f %Lp "$dir")
            test "$((0$mode & 022))" -eq 0 || exit 1
          done
          test ! -L #{quoted} && test -f #{quoted}
          test "$(stat -f %u #{quoted})" = 0
          test "$(stat -f %z #{quoted})" -le 65536
          test "$(sha256 -q #{quoted})" = '#{hash}'
          cat #{quoted}
        SH
      end
      return unless Digest::SHA256.hexdigest(previous) == hash
      unless StaticDns.soa_contact_update?(dns_domain(path), previous, desired)
        report_zone_source_drift!(dns_domain(path), previous, desired) if report
        return
      end

      previous
    end

    # Public zone source only. Do not print comments, private keys, unrelated
    # host files or terminal control bytes. Compare counts as well as lines.
    def report_zone_source_drift!(domain, previous, desired)
      before = StaticDns.literal_zone_body(previous)
      after = StaticDns.literal_zone_body(desired)
      unless before && after
        log "dns0: #{domain}: literal record comparison unavailable; preserve installed source"
        return
      end

      old_lines = before.lines.map(&:chomp).tally
      new_lines = after.lines.map(&:chomp).tally
      differences = false
      (old_lines.keys | new_lines.keys).each do |line|
        delta = new_lines.fetch(line, 0) - old_lines.fetch(line, 0)
        next if delta.zero?

        differences = true
        log "dns0: #{domain}: #{delta.positive? ? 'add' : 'remove'} #{delta.abs} #{line.dump}"
      end
      log "dns0: #{domain}: record order or source metadata requires review" unless differences
    end

    # Only notify existing, verified primary zones with an incomplete
    # secondary. Never re-sign, bump serials, reload NSD or touch the registrar.
    def retry_secondary_transfers!
      pending = admitted_dns_paths.filter_map do |path|
        domain = dns_domain(path)
        begin
          StaticDns.ds_records(root: @root, domains: [domain])
          nil
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
          log "dns0: #{domain}: replication pending: #{error.message}"
          domain
        end
      end
      return if pending.empty?

      before = nil
      locked do
        assert_revision!
        verify_dns_topology!
        # Confirm the active primary still matches the local signed sources.
        verify_primary_topology!
        before = secondary_transfer_counters
        notify_secondary!(pending)
      end
      # Existing topology is already active. Observe once after NOTIFY;
      # the independent public audit decides admission, not a polling loop.
      wait_for_secondary!(pending, wait: false)
      report_secondary_transfer_delta(before)
    end

    def notify_secondary!(pending)
      pending.each do |domain|
        begin
          output = root_script("nsd-control notify #{Shellwords.escape(domain)}")
          log "dns0: #{domain}: secondary notified: #{output.strip}"
          report_secondary_status!(domain)
        rescue TransportUnconfirmed
          raise
        rescue Failure => error
          log "dns0: #{domain}: notification failed: #{error.message}"
        end
      end
    end

    # Read only aggregate counters. Neither a served AXFR nor an increased
    # refusal count identifies the provider, zone or completed transfer.
    # Some NSD builds omit statistics; absence must not block redeploy.
    TRANSFER_COUNTERS = %w[num.type.AXFR num.type.IXFR num.raxfr num.rixfr num.rcode.REFUSED num.txerr].freeze

    def secondary_transfer_counters
      counters = observe_remote { root_script("nsd-control stats_noreset") }.each_line.filter_map do |line|
        name, value = line.strip.split("=", 2)
        [name, Integer(value)] if TRANSFER_COUNTERS.include?(name) && value&.match?(/\A\d+\z/)
      end.to_h
      log "nsd0: transfer counters unavailable in this NSD build" if counters.empty?
      counters
    rescue Failure => error
      log "nsd0: transfer counters unavailable: #{error.message}"
      {}
    end

    def report_secondary_transfer_delta(before)
      return if before.nil? || before.empty?

      after = secondary_transfer_counters
      common = before.keys & after.keys
      return if common.empty?
      if common.any? { |name| after.fetch(name) < before.fetch(name) }
        log "nsd0: transfer counters reset or daemon restarted; delta unavailable"
        return
      end

      common.sort.each { |name| log "nsd0: #{name} delta=#{after.fetch(name) - before.fetch(name)}" }
      log "nsd0: aggregate transfer counters only; provider identity and zone receipt unproved"
    end

    # Native status is observational, not proof of a successful transfer.
    # Do not reset NSD counters or read unbounded production logs.
    def report_secondary_status!(domain)
      output = observe_remote { root_script("nsd-control zonestatus #{Shellwords.escape(domain)}") }
      output.each_line { |line| log "nsd0: #{domain}: #{line.strip}" unless line.strip.empty? }
    rescue Failure => error
      log "nsd0: #{domain}: status unavailable: #{error.message}"
    end

    # NSD logs through syslog by default. Collect only a bounded recent
    # excerpt scoped to the pending public zones and transfer errors.
    # No capture, counter reset, daemon restart or ACL modification.
    def report_secondary_transfer_evidence!(domains)
      return if domains.empty?
      raise Failure, "unknown secondary diagnostic domain" unless (domains - admitted_dns_paths.map { |path| dns_domain(path) }).empty?

      names = Shellwords.escape(domains.map { |domain| Regexp.escape(domain) }.join("|"))
      output = root_script(<<~SH)
        for file in /var/log/daemon /var/log/messages; do
          if test -f "$file" && test ! -L "$file"; then
            tail -n 200 "$file"
          fi
        done | grep -E 'nsd([[][0-9]+[]])?:' | grep -Ei #{names} | grep -Ei 'axfr|ixfr|xfr|notify|transfer|refused|denied' | tail -n 30
      SH
      if output.strip.empty?
        log "nsd0: no recent matching transfer diagnostics; provider receipt remains unproved"
      else
        output.each_line { |line| log "nsd0: #{line.strip}" unless line.strip.empty? }
      end
    rescue Failure => error
      log "nsd0: bounded transfer diagnostics unavailable: #{error.message}"
    end

    # Wait for transfers of newly activated and unsigned retained zones,
    # not registrar DS publication or unrelated DNS failures.
    def wait_for_secondary!(domains, wait: true)
      pending = domains.dup
      return if pending.empty?

      attempts = Hash.new(0)
      last_error = {}
      deadline = @clock.call + 120
      loop do
        pending = pending.reject { |domain| secondary_replica_agrees?(domain, attempts:, last_error:) }
        return if pending.empty?
        # The public audit will give the precise remaining evidence and DS
        # instructions for any other ready zones; do not extend this wait.
        if !wait || @clock.call >= deadline
          pending.each do |domain|
            report_secondary_status!(domain)
            log "dns0: #{domain}: secondary still pending after #{attempts[domain]} probes; last error: #{last_error.fetch(domain)}; check Domeneshop Slave-DNS transfer source and status"
          end
          report_secondary_transfer_evidence!(pending)
          return
        end

        @sleep.call(5)
      end
    end

    def secondary_replica_agrees?(domain, attempts:, last_error:)
      attempts[domain] += 1
      StaticDns.ds_records(root: @root, domains: [domain])
      log "dns0: #{domain}: authoritative replicas agree after #{attempts[domain]} probes"
      true
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      if last_error[domain] != error.message
        log "dns0: #{domain}: awaiting secondary: #{error.message}"
        last_error[domain] = error.message
      end
      false
    end

    # The wildcard HTTP-01 endpoint and redirects can be admitted independently
    # of TLS. Use the ordinary mirror transaction and external HTTP checks.
    def prepare_http_challenge_config!
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      return if mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }

      log "redeploy0: admitting HTTP-01 configuration"
      with_release_scope("httpd") { release_mirror! }
      assert_revision!
    end

    def topology_names(bytes)
      raise Failure, "unreviewable NSD topology include" if bytes.match?(/^\s*include\s*:/i)

      blocks = bytes.split(/^zone:\s*$/).drop(1)
      names = blocks.map { |block| block[/^\s*name:\s*"?([a-z0-9.-]+)"?\s*$/, 1] }
      raise Failure, "unreviewable NSD zone names" if names.empty? || names.any?(&:nil?) || names.uniq.size != names.size

      names.sort
    end

    def confirm_retirement!(names)
      raise Failure, "scheduled DNS retirement requires manual redeploy" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      if manual_fleet? && names.sort == APPROVED_RETIREMENT.sort
        log "redeploy0: approved DNS retirement: #{names.join(', ')}"
        return true
      end

      # The follow subprocess has no inherited stdin. Use the controlling
      # terminal, not a model prompt or an ambient approval flag.
      File.open("/dev/tty", "r+") do |tty|
        tty.puts "redeploy0: retiring DNS authority for #{names.join(', ')}"
        tty.print "This can interrupt those domains. Continue? [y/N] "
        tty.flush
        raise Failure, "DNS retirement declined; no topology change" unless tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      raise Failure, "DNS retirement requires operator confirmation; run the same redeploy command in a terminal"
    end

    def verify_public_domains!
      domains = StaticDns.zone_declarations(root: @root).map(&:first)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root)
      unsigned.each { |domain| log "dnssec0: #{domain}: unsigned delegation admitted by temporary policy; no DS published" }
      delegation = StaticDns.registry_delegation_errors(root: @root)
      glue = StaticDns.primary_glue_errors(root: @root)
      shared_failure = !glue.empty? || delegation.any? { |finding| finding.start_with?("brgen.no:") }
      delegation += glue
      authority = StaticDns.authority_findings(root: @root, unsigned:)
      public_dns = StaticDns.public_errors(root: @root, unsigned:)
      ingress = StaticDns.address_errors(web_hostnames, root: @root, unsigned:)
      groups = { delegation: delegation, replication: authority.fetch(:replication),
                 dnssec: authority.fetch(:dnssec) + public_dns, ingress: ingress }
      groups.each do |stage, errors|
        log "#{stage}0: #{errors.empty? ? 'PASS' : 'FAIL'} (#{errors.size} findings)"
        errors.each { |finding| log "#{stage}0: #{finding}" }
      end
      findings = groups.values.flatten
      return if findings.empty?
      recommend_initial_ds!(findings)
      ready = shared_failure ? [] : independently_ready_domains(domains, findings)
      secondary_only = secondary_only_domains(groups, domains, unsigned)
      raise PublicDnsPending.new(ready, secondary_only:)
    end

    def recommend_initial_ds!(findings)
      domains = admitted_dns_paths.map { |path| dns_domain(path) }
      domains.select { |domain| findings.any? { |finding| finding.start_with?("#{domain} ") || finding.start_with?("#{domain}:") } }.each do |domain|
        next unless findings.any? { |finding| (finding.start_with?("#{domain} ") || finding.start_with?("#{domain}:")) && finding.include?("DS") }

        begin
          StaticDns.initial_ds_candidates(domain, root: @root).each { |record| log "registrar0: initial DS candidate: #{record}" }
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
          log "registrar0: #{domain}: #{error.message}; no DS change recommended"
        end
      end
    end

    # Only the observed secondary outage with independently established
    # unsigned delegation may use the origin-verified application lane.
    def secondary_only_domains(groups, domains, unsigned)
      return [] unless groups.reject { |name, _| name == :replication }.values.all?(&:empty?)

      failures = groups.fetch(:replication)
      pending = failures.map do |finding|
        finding[/\A([a-z0-9.-]+): authoritative check failed: authoritative ns\.hyp\.net SOA unavailable: SERVFAIL\z/, 1]
      end
      return [] if pending.empty? || pending.any?(&:nil?) || pending.include?("brgen.no")
      return [] unless (pending - domains).empty? && (pending - unsigned).empty?

      pending.uniq.sort
    end

    def admit_secondary_degradation!(error)
      return false unless manual_fleet? && error.secondary_only.any? && error.ready_domains.include?("brgen.no")

      verify_dns_topology!
      verify_primary_topology!
      @degraded_dns_domains = error.secondary_only
      @origin_ip = StaticDns.nameserver(root: @root)
      log "redeploy0: secondary-only outage; verifying origin TLS independently of recursive DNS"
      log "redeploy0: public admission pending: #{@degraded_dns_domains.join(', ')}"
      true
    end

    # All findings are scoped to a domain or a host under it. Unknown/global
    # findings refuse partial work rather than being guessed away.
    def independently_ready_domains(domains, findings)
      blocked = findings.map do |finding|
        host = finding[/\A([a-z0-9.-]+)(?:\s|:)/, 1]
        domains.find { |domain| host && (host == domain || host.end_with?(".#{domain}")) }
      end
      return [] if blocked.any?(&:nil?)

      domains - blocked
    end

    # Read-only admission before builds or final activation. The manual fleet
    # coordinator has already handled first-use stages where possible.
    def fleet_readiness!(inventory)
      preflight_apply_lock! if @name == "readiness"
      paths = admitted_dns_paths
      entries = mirror_entries("OPENBSD/mirror")
      actual = mirror_hashes(entries.keys + paths.map { |path| "#{path}.signed" })
      changed, issues = fleet_readiness_gates(paths, entries, actual)
      refuse_readiness!(issues)

      admit_public_dns_degradation!(issues)
      if @degraded_dns_domains && changed.keys.any? { |path| dns_source?(path) }
        raise Failure, "ordinary DNS source updates require healthy public replicas; already reconciled metadata retained"
      end

      verify_readiness_certificates!(issues)
      refuse_readiness!(issues)
      verify_relayd_readiness!(inventory, entries, actual, changed)
      assert_revision!
      updates = changed.keys.select { |path| dns_source?(path) }.sort
      log "readiness0: #{@degraded_dns_domains ? 'INCONCLUSIVE; origin release admitted' : 'PASS'}; #{updates.size} existing zone updates; #{changed.size - updates.size} other mirror changes"
      updates
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::OpenSSLError => error
      raise Failure, "release readiness unavailable: #{error.message}"
    end

    # Readiness records a pending public DNS as a blocker alongside other
    # certificate evidence instead of degrading; other scopes admit the
    # in-force secondary-only outage through MASTER's own admission logic.
    def admit_public_dns_degradation!(issues)
      verify_public_domains!
    rescue PublicDnsPending => error
      if @name == "readiness"
        # Independent certificate evidence remains useful during a DNS
        # outage. Readiness never admits a degraded release or writes TLS.
        issues << error.message
      else
        raise unless admit_secondary_degradation!(error)
      end
    end

    def fleet_readiness_gates(paths, entries, actual)
      expected = entries.transform_values { |entry| entry.fetch(:hash) }
      issues = []
      missing = paths.select { |path| actual.fetch(path) == "missing" || actual.fetch("#{path}.signed") == "missing" }
      issues << "missing signed sources: #{missing.map { |path| dns_domain(path) }.join(', ')}; prepared by /redeploy" unless missing.empty?
      issues << "NSD topology differs; retirement requires review during /redeploy" unless actual.fetch(NSD_CONFIG) == expected.fetch(NSD_CONFIG)
      issues << "ACME configuration differs; admitted by /redeploy" unless actual.fetch(ACME_CONFIG) == expected.fetch(ACME_CONFIG)

      changed = entries.select { |path, entry| actual.fetch(path) != entry.fetch(:hash) }
      blocked = changed.reject do |path, entry|
        [NSD_CONFIG, ACME_CONFIG].include?(path) ||
          startup_approved?(path, entry, actual.fetch(path)) ||
          mirror_transition_admitted?(path, entry, actual.fetch(path), readiness: true)
      end
      issues.concat(blocked.map { |path, entry| mirror_blocker(path, entry, actual.fetch(path)) })
      [changed, issues]
    end

    def verify_readiness_certificates!(issues)
      StaticDns.certificates(root: @root).each do |domain, sans|
        begin
          verify_certificate_chain!(domain, [domain, *sans], certificate_chain(domain))
        rescue Failure, OpenSSL::OpenSSLError => error
          issues << error.message
        end
      end
    end

    def verify_relayd_readiness!(inventory, entries, actual, changed)
      relayd = entries.fetch("/etc/relayd.conf")
      begin
        root_script(relayd_certificate_checks(relayd.fetch(:bytes)).join("\n"))
      rescue Failure => error
        raise Failure, "relayd keypairs not ready: #{error.message}"
      end
      return unless changed.key?("/etc/relayd.conf")

      previous = mirror_preimage(relayd.fetch(:source), actual.fetch("/etc/relayd.conf"))
      raise Failure, "relayd preimage changed during readiness" unless previous

      if @name == "cutover"
        @cutover_routes = ingress_probe_routes(relayd.fetch(:bytes), previous:).group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
      else
        verify_ingress_backends!(inventory, relayd.fetch(:bytes), previous:)
      end
    end

    def refuse_readiness!(issues)
      return if issues.empty?

      issues.each { |issue| log "readiness0: BLOCKED #{issue}" }
      reason = manual_fleet? ? "admission incomplete; completed preparation retained; rerun redeploy after resolving the listed gates" :
                                "admission incomplete; no fleet changes; run redeploy to prepare admitted stages"
      raise Failure, reason
    end

    # The current process must already recognize the new Host before we switch
    # relayd. A new app that needs its own ingress to pass health is a separate
    # coordinated cutover, not permission to accept a 403 or a wrong tenant.
    def ingress_routes(bytes)
      bytes.scan(/^\s*pass request header "Host" value "([a-z0-9.-]+)" forward to <([a-z0-9_-]+)>/).uniq
    end

    def ingress_probe_routes(relayd, previous:)
      routes = ingress_routes(relayd)
      raise Failure, "no explicit ingress routes" if routes.empty?

      # Only newly routed hosts need a local compatibility smoke check. One
      # request per certificate owner/backend bounds production work; external
      # TLS health still checks every configured hostname after activation.
      owners = StaticDns.certificates(root: @root).flat_map do |domain, sans|
        [domain, *sans].map { |host| [host, domain] }
      end.to_h
      (routes - ingress_routes(previous)).group_by do |host, backend|
        [owners.fetch(host) { raise Failure, "unadmitted ingress host #{host}" }, backend]
      end.map do |(domain, _), candidates|
        candidates.min_by { |host, _| [host == domain ? 0 : 1, host] }
      end
    end

    def verify_ingress_backends!(inventory, relayd, previous:)
      apps = inventory.apps.to_h { |app| [app.name, app] }
      routes = ingress_probe_routes(relayd, previous:)
      routes.each do |host, backend|
        app = apps.fetch(backend) { raise Failure, "unknown ingress backend #{backend}" }
        raise Failure, "unsafe ingress probe host" unless host.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/)
        raise Failure, "unsafe ingress backend port" unless app.port.between?(1, 65_535)

        command = "/usr/local/bin/curl -fsS --max-time 5 -o /dev/null -H #{Shellwords.escape("Host: #{host}")} -H 'X-Forwarded-Proto: https' http://127.0.0.1:#{app.port}/"
        _, ok = @runner.call("ssh", *ssh_args, command)
        next if ok

        if manual_fleet?
          @cutover_routes = routes.group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
          log "redeploy0: #{host}: coordinated Rails/relayd cutover required"
          return
        end
        raise Failure, "#{host}: current #{backend} cannot serve this Host; run redeploy manually"
      end
    end

    def cutover!(apps)
      # Build all affected applications before touching the host. Use the
      # normal release pipeline, not a second build system.
      Dir.mktmpdir("pub6-cutover-") do |work|
        children = prepare_cutover_children!(apps, work)
        assert_revision!
        locked do
          admit
          entries = mirror_entries("OPENBSD/mirror/etc/relayd.conf")
          actual = mirror_hashes(entries.keys)
          path = "/etc/relayd.conf"
          entry = entries.fetch(path)
          raise Failure, "relayd already changed; retry readiness" if actual.fetch(path) == entry.fetch(:hash)
          previous = mirror_preimage(entry.fetch(:source), actual.fetch(path))
          raise Failure, "unknown relayd preimage" unless previous
          routes = ingress_probe_routes(entry.fetch(:bytes), previous:).group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
          raise Failure, "cutover routes changed during preparation" unless routes == @cutover_routes

          verify_mirror_source!(entry)
          plans = children.map { |child| child.stage_cutover!(owner: @lock_owner) }
          assert_revision!
          migrate_cutover_children!(children)
          assert_revision!
          apply_mirror_files!(entries, actual, entries.transform_values { |value| value.fetch(:hash) }, cutover: plans)
        end
      end
    end

    def migrate_cutover_children!(children)
      children.each do |child|
        assert_revision!
        child.migrate_cutover!
      end
    rescue MigrationUnconfirmed
      # The child shares the fleet's lock; only the fleet can retain it.
      @lock_handed_off = true
      raise
    end

    def prepare_cutover_children!(apps, work)
      apps.map do |app|
        child = @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                      migrate: @migrate, revision: @sha, reuse: false, **origin_release_options)
        child.prepare_cutover!(File.join(work, app.name).tap { |path| Dir.mkdir(path) }, hosts: @cutover_routes.fetch(app.name))
        child
      end
    end

    # The worker records directory identity before any rename. Rollback
    # refuses foreign replacements, and keeps unique backups and failed trees
    # rather than deleting them. No code generation is used for native config.
    def cutover_steps(stage, plans)
      raise Failure, "unsafe cutover stage" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      token = stage.split(".").last
      preflight, activate, restore = [], [], []
      raise Failure, "duplicate cutover backend" unless plans.map { |plan| plan.fetch(:name) }.uniq.size == plans.size

      plans.each do |plan|
        plan_preflight, plan_activate, plan_restore = cutover_plan_commands(stage, token, plan)
        preflight.concat(plan_preflight)
        activate.concat(plan_activate)
        restore.unshift(plan_restore)
      end
      [preflight.join("\n"), activate.join("\n"), restore.join("\n")]
    end

    def cutover_plan_commands(stage, token, plan)
      name, before, services = plan.values_at(:name, :previous, :services)
      validate_cutover_plan!(name, before, services)
      home = "/home/#{name}"
      marker = "#{stage}/#{name}.intent"
      preflight = cutover_preflight(name, before, services, home, stage, token)
      activate, undo = cutover_activation(name, services, home, stage, token)
      [preflight, activate, cutover_restore_snippet(name, home, marker, before, services, undo)]
    end

    def validate_cutover_plan!(name, before, services)
      return if name.match?(/\A[a-z][a-z0-9_]*\z/) && before.match?(/\A[0-9a-f]{40,64}\z/) &&
                services.include?(name) && (services - [name, "#{name}_jobs"]).empty?

      raise Failure, "unsafe cutover plan"
    end

    def cutover_preflight(name, before, services, home, stage, token)
      preflight = []
      preflight << "test \"$(cat '#{home}/app/REVISION')\" = '#{before}'"
      preflight << "test \"$(cat '#{home}/release.new/app/REVISION')\" = '#{@sha}'"
      services.each { |service| preflight << "/usr/sbin/rcctl check '#{service}'" }
      %w[app __shared].each do |part|
        paths = cutover_part_paths(name, home, stage, token, part)
        preflight << "test ! -e '#{paths[:backup]}' && test ! -L '#{paths[:backup]}' || exit 1"
        preflight << "test ! -e '#{paths[:failed]}' && test ! -L '#{paths[:failed]}' || exit 1"
        preflight << "dir_id '#{paths[:live]}' > '#{paths[:old_id]}'"
        preflight << "dir_id '#{paths[:staged]}' > '#{paths[:new_id]}'"
      end
      preflight
    end

    def cutover_activation(name, services, home, stage, token)
      marker = "#{stage}/#{name}.intent"
      activate = []
      activate << "touch '#{marker}'"
      services.reverse_each { |service| activate << "/usr/sbin/rcctl stop '#{service}'" }
      undo = []
      %w[app __shared].each do |part|
        paths = cutover_part_paths(name, home, stage, token, part)
        activate << "test \"$(dir_id '#{paths[:live]}')\" = \"$(cat '#{paths[:old_id]}')\""
        activate << "test \"$(dir_id '#{paths[:staged]}')\" = \"$(cat '#{paths[:new_id]}')\""
        activate << "mv '#{paths[:live]}' '#{paths[:backup]}'"
        activate << "mv '#{paths[:staged]}' '#{paths[:live]}'"
        undo.unshift(cutover_undo_snippet(paths))
      end
      services.each { |service| activate << "/usr/sbin/rcctl start '#{service}'" << "/usr/sbin/rcctl check '#{service}'" }
      [activate, undo]
    end

    def cutover_part_paths(name, home, stage, token, part)
      live = "#{home}/#{part}"
      staged = "#{home}/release.new/#{part}"
      {
        live:, staged:,
        backup: "#{live}.pub6-#{token}.old",
        failed: "#{live}.pub6-#{token}.failed",
        old_id: "#{stage}/#{name}.#{part}.old-id",
        new_id: "#{stage}/#{name}.#{part}.new-id"
      }
    end

    def cutover_undo_snippet(paths)
      <<~SH
        if [ -d '#{paths[:backup]}' ]; then
          test "$(dir_id '#{paths[:backup]}')" = "$(cat '#{paths[:old_id]}')" || return 1
          if [ -e '#{paths[:live]}' ] || [ -L '#{paths[:live]}' ]; then
            test "$(dir_id '#{paths[:live]}')" = "$(cat '#{paths[:new_id]}')" || return 1
            test ! -e '#{paths[:failed]}' && test ! -L '#{paths[:failed]}' || return 1
            mv '#{paths[:live]}' '#{paths[:failed]}' || return 1
          fi
          mv '#{paths[:backup]}' '#{paths[:live]}' || return 1
        else
          test "$(dir_id '#{paths[:live]}')" = "$(cat '#{paths[:old_id]}')" || return 1
        fi
      SH
    end

    def cutover_restore_snippet(name, home, marker, before, services, undo)
      <<~SH
        restore_#{name}() {
          #{services.reverse.map { |service| "if /usr/sbin/rcctl check '#{service}' >/dev/null 2>&1; then /usr/sbin/rcctl stop '#{service}' || return 1; fi" }.join("\n")}
          #{undo.join("\n")}
          test "$(cat '#{home}/app/REVISION')" = '#{before}' || return 1
          #{services.map { |service| "/usr/sbin/rcctl start '#{service}' && /usr/sbin/rcctl check '#{service}' || return 1" }.join("\n")}
        }
        if [ -f '#{marker}' ]; then restore_#{name} || failed=1; fi
      SH
    end

    def verify_cutover_apps!(plans)
      plans.each do |plan|
        name, domain = plan.values_at(:name, :domain)
        raise Failure, "#{name}: cutover revision mismatch" unless remote("cat /home/#{name}/app/REVISION").strip == @sha

        @cutover_routes.fetch(name).each do |host|
          raise Failure, "#{host}: cutover tenant home failed" unless cutover_get(host, "/").code == "200"
        end
        response = cutover_get(domain, "/")
        stylesheet = response.body.to_s[%r{href="(/assets/application-[^"]+\.css)"}, 1]
        unless response.code == "200" && stylesheet && cutover_get(domain, stylesheet).code == "200"
          raise Failure, "#{domain}: cutover home or stylesheet failed"
        end
      end
    end

    def cutover_get(domain, path)
      release_http(URI("https://#{domain}#{path}"), open_timeout: 4, read_timeout: 8)
    end

    def release_dns_updates!(paths)
      return if paths.empty?

      original = @name
      begin
        @name = "dns"
        paths.each do |path|
          assert_revision!
          release_mirror!(dns_path: path)
        end
      ensure
        @name = original
      end
    end

    def mirror_blob(oid)
      raise Failure, "unsafe mirror blob" unless oid.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/)

      bytes, ok = @runner.call("git", "--no-replace-objects", "-C", @root, "cat-file", "blob", oid, env: {}, chdir: nil)
      digest = oid.size == 64 ? Digest::SHA256 : Digest::SHA1
      unless ok && digest.hexdigest("blob #{bytes.bytesize}\0".b + bytes.b) == oid
        raise Failure, "mirror blob unavailable or corrupted"
      end

      bytes
    end

    def mirror_hashes(paths)
      paths = paths.uniq
      unless paths.all? { |path| path.match?(%r{\A/(?:etc|usr/local|var/nsd)/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) &&
                                  (path.split("/") & %w[. ..]).empty? }
        raise Failure, "unsafe mirror inventory path"
      end

      # One authenticated root read, not separate doas probes whose failure
      # could be mistaken for a missing file. Never return file contents.
      script = paths.map do |path|
        "printf '%s ' '#{path}'; if test -L '#{path}'; then echo symlink; " \
          "elif test -f '#{path}'; then sha256 -q '#{path}'; " \
          "elif test -e '#{path}'; then echo nonregular; else echo missing; fi"
      end.join("\n")
      rows = root_script(script).lines.map { |line| line.strip.split(" ", 2) }
      unless rows.size == paths.size && rows.map(&:first).sort == paths.sort &&
             rows.all? { |_, hash| hash&.match?(/\A(?:[0-9a-f]{64}|missing|symlink|nonregular)\z/) }
        raise Failure, "incomplete or malformed authenticated mirror inventory"
      end

      rows.to_h
    end

    def mirror_blocker(path, entry, actual)
      if %w[missing symlink nonregular].include?(actual)
        reason = actual == "missing" ? "missing installed file" : "unsafe installed file (#{actual})"
      elsif !mirror_apply_path?(path) && !dns_source?(path)
        reason = "separate configuration admission required"
      else
        reason = "unknown installed preimage"
      end
      "#{reason}: #{path}; installed=#{actual}; desired=#{entry.fetch(:hash)}"
    end

    # Narrow first migration exceptions. PF changes comments only; doas
    # removes SKIP_MASTER_SCAN from the inherited environment allowlist.
    # Neither grants new authority. Never admit another change to these
    # files merely because its old bytes occur somewhere in Git history.
    SECURITY_PREIMAGES = {
      "/etc/pf.conf" => %w[
        aca5125be471264ef97eb4f5cc38fe38a23e32064fae2d8c965e6a22a3725ab4
        35772a23d5292be62933e7f7028ba8bb8ae48b57939796707d2af9673abae4bc
      ].freeze,
      "/etc/doas.conf" => %w[
        a326efbd013a2b1da4604e628efb54970a238075c998b054fbf554e3a5e74f70
        63023992c4374cd80cb9b044a8ca25f530085271266493d63fcf1cdf54feaada
      ].freeze
    }.freeze

    # Reviewed installed script bytes: daily/weekly at beb242470c82327376a61d822cea1692443953d8;
    # web launchers at a0acadb633c5faca166d7be11feddea1fcf604d5;
    # workers at 96cfcadbdb79180cdd84ab1daced72e2379a0789.
    # No service is enabled, started or restarted by installing these files.
    SCRIPT_PREIMAGES = {
      "/etc/daily.local" => %w[
        f93eff514ebc798d41c580feac18201c7bd89814f74577a897d00200ce157cdf
        b2e34aeb3aa4d83cec6256d768effc8bee6f8e29ced35c9a50d74d951a34859c
      ].freeze,
      "/etc/weekly.local" => %w[
        98959240e564e0380d15d14a25d180f3a5bd29c6d88b0a66c5a848899275dd07
        1e58fc3f2794dc8f70c5e6e280f8f86a004eeffe97aa2805d0fa3becf032eb2b
      ].freeze,
      "/etc/rc.d/amber" => %w[
        ea13db2460b3894f826efd3a3ed62ff194cada359604529a23c7fb0f472e3d3e
        c94777736f4308cde2a6f4b96a6d552568e831911d4c4b906eb561874ebc0c09
      ].freeze,
      "/etc/rc.d/amber_jobs" => %w[
        8151b2c435078df425ebc8652361800acecfa416a0f32381b8488f0bef2bf330
        150b7371686f56ea52782fabf45e2019f2f4cc2ebd9d64320fc6dcef0f684a15
      ].freeze,
      "/etc/rc.d/brgen" => %w[
        de374f108df2dd10f4dc699c473531a2c071b8fe562daa3623cec170ee4d25e6
        cf8e5368f6afcfa73df56abc5e8c9ba034ba9e21dd2bd48f442797fe1080bde1
      ].freeze,
      "/etc/rc.d/brgen_jobs" => %w[
        34923979ba321b72ba316834d0bbdde853dbe65a9a90748f5f74883f5650c375
        2380d70df112401e1d7d5187824d2a703b994c94e20de57b7f378d2d6f6b58c6
      ].freeze,
      "/etc/rc.d/bsdports" => %w[
        0f740c4e5c9384d99581dcccd9b8247183d9b2ebf1e31535b55de0317c87ea44
        757f9d5c1f24a68e79fa7e3c07bcbc33f0d9f3934b946e5ea33ea3a796dee8bd
      ].freeze,
      "/etc/rc.d/bsdports_jobs" => %w[
        6380e81144e99f01f3c9ddccc2c2506f95487be6bdad4e4a2da3d495608600c8
        c1c8dbdf4ebd81c6d602b143bdaa4fafca87d961546bc9eebb8885ac42ae598d
      ].freeze
    }.freeze

    # The exact previously reviewed launchers may already be installed.
    # Accept that intermediate state only for the reviewed marker migration.
    SCRIPT_INTERMEDIATE_PREIMAGES = {
      "/etc/rc.d/brgen" => "24af7424886c6b9a30c0dcb5998969fc483e50d2989f4c6387d76bf77febaf36",
      "/etc/rc.d/amber" => "842503c2dc381f4175898649fd7f256b256c854567e08194f3bdf491b84bec1f",
      "/etc/rc.d/bsdports" => "34a5d83b4b1e751d91c511f226398e96ac320757d8528d356155049a94bf1376"
    }.freeze

    def mirror_transition_admitted?(path, entry, installed, readiness: false)
      reviewed = SECURITY_PREIMAGES[path] || SCRIPT_PREIMAGES[path]
      if reviewed
        return (installed == reviewed.first || installed == SCRIPT_INTERMEDIATE_PREIMAGES[path]) &&
          reviewed.last == entry.fetch(:hash) &&
          entry.fetch(:source) == "OPENBSD/mirror#{path}" &&
          Digest::SHA256.hexdigest(entry.fetch(:bytes)) == entry.fetch(:hash)
      end

      (mirror_apply_path?(path) || (readiness && dns_source?(path))) &&
        known_mirror_preimage?(entry.fetch(:source), installed, desired: entry.fetch(:hash))
    end

    def mirror_apply_path?(path)
      (@name == "dns" && dns_source?(path)) || (@name == "dns-topology" && path == NSD_CONFIG) || path == ACME_CONFIG || WEB_CONFIG.key?(path) || path.match?(%r{\A/usr/local/(?:bin|libexec|man/man8)/[A-Za-z0-9_.-]+\z})
    end

    def dns_source?(path)
      path.match?(%r{\A/var/nsd/zones/master/[a-z0-9][a-z0-9.-]*[a-z0-9]\.zone\z})
    end

    def dns_domain(path)
      File.basename(path, ".zone")
    end

    def pinned_mirror_bytes(path)
      entry = git("ls-tree", @sha, "--", "OPENBSD/mirror#{path}")
      oid = entry[/\A100(?:644|755) blob ([0-9a-f]{40,64})\t/, 1]
      raise Failure, "missing pinned mirror source #{path}" unless oid

      mirror_blob(oid)
    end

    # First issuance is an explicit admission, not a scheduled renewal.
    # Existing certificates and keys remain untouched; native acme-client owns
    # their renewal. No relayd restart occurs until the guarded mirror release.
    # While some domains are degraded, prepare only independently admitted
    # chains. Do not alter a live HTTP configuration or activate relayd.
    def prepare_ready_certificates!(domains)
      return if domains.empty?
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      unless mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }
        log "tls0: deferred partial certificate preparation; HTTP-01 configuration differs"
        return
      end

      log "tls0: preparing admitted domains despite pending fleet DNS: #{domains.join(', ')}"
      issue_certificates!(domains:)
    rescue RevisionAdvanced
      raise
    rescue Failure => error
      log "tls0: partial certificate preparation incomplete: #{error.message}"
      raise if @lock_handed_off
    end

    def issue_certificates!(domains: nil)
      raise Failure, "certificate admission requires a manual invocation" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      locked { admit_and_issue_certificates!(domains) }
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::OpenSSLError => error
      raise Failure, "certificate admission: #{error.message}"
    end

    def admit_and_issue_certificates!(domains)
      verify_dns_topology!
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      raise Failure, "HTTP-01 configuration differs from main" unless mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }

      root_script("/usr/sbin/rcctl check httpd")
      all_handles = StaticDns.certificates(root: @root)
      handles = domains ? all_handles.slice(*domains) : all_handles
      raise Failure, "unknown certificate preparation domain" if domains && handles.keys.sort != domains.uniq.sort

      acme_handles(pinned_mirror_bytes(ACME_CONFIG))
      missing = handles.select { |domain, _| certificate_chain(domain).empty? }
      blocked = certificate_preflight_failures(missing)
      admitted = handles.reject { |domain, _| blocked.key?(domain) }
      pending = missing.slice(*admitted.keys)
      admit unless pending.empty?
      completed, failures = issue_admitted_certificates!(admitted, pending)
      failures = blocked.values.flatten + failures
      assert_revision!
      ensure_relayd_keypair_links!(all_handles, owners: completed)
      assert_revision!
      log "tls0: #{completed.size}/#{handles.size} certificate chains verified; no relayd activation"
      unless failures.empty?
        raise Failure, "certificate admission incomplete; successful chains retained:\n#{failures.join("\n")}"
      end
    end

    def certificate_preflight_failures(missing)
      return {} if missing.empty?

      shared = StaticDns.primary_glue_errors(root: @root)
      shared += StaticDns.registry_delegation_errors(root: @root, domains: ["brgen.no"])
      raise Failure, "shared DNS admission: #{shared.join('; ')}" unless shared.empty?

      blocked = missing.each_with_object({}) do |(domain, names), failures|
        findings = certificate_dns_findings(domain, names)
        failures[domain] = findings unless findings.empty?
      end
      eligible = missing.reject { |domain, _| blocked.key?(domain) }
      unless eligible.empty?
        assert_revision!
        http = probe_http_challenge!(eligible.flat_map { |domain, names| [domain, *names] })
        eligible.each do |domain, names|
          findings = http.values_at(domain, *names).compact
          blocked[domain] = findings unless findings.empty?
        end
      end
      blocked.each_value { |findings| findings.each { |finding| log "tls0: #{finding}" } }
      blocked
    end

    def certificate_dns_findings(domain, names)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
      authority = StaticDns.authority_findings(root: @root, domains: [domain], unsigned:)
      groups = {
        delegation: StaticDns.registry_delegation_errors(root: @root, domains: [domain]),
        replication: authority.fetch(:replication),
        dnssec: authority.fetch(:dnssec) + StaticDns.public_errors(root: @root, domains: [domain], unsigned:),
        ingress: StaticDns.address_errors([domain, *names], root: @root, unsigned:)
      }
      # A CA may validate HTTP-01 despite a failed secondary. Permit a request
      # only under the already admitted, freshly rechecked secondary-only
      # outage; never waive CA validation or full public DNS acceptance.
      if manual_fleet? && @degraded_dns_domains&.include?(domain) &&
         secondary_only_domains(groups, [domain], unsigned) == [domain]
        verify_primary_topology!
        log "tls0: #{domain}: secondary pending; HTTP-01 and CA validation still required"
        return []
      end

      groups.values.flatten
    end

    def issue_admitted_certificates!(handles, missing)
      completed = []
      failures = []
      handles.each do |domain, names|
        assert_revision!
        begin
          issue_certificate!(domain) if missing.key?(domain)
          verify_certificate_chain!(domain, [domain, *names], certificate_chain(domain))
          ensure_certificate_link!(domain, domain)
          completed << domain
        rescue Failure, OpenSSL::OpenSSLError => error
          # Only definitive failures allow another independent issuance.
          # A lost remote process retains the lock and stops the batch.
          raise if @lock_handed_off

          failures << "#{domain}: #{error.message}"
          log "tls0: #{failures.last}"
        end
      end
      [completed, failures]
    end

    def issue_certificate!(domain)
      root_script(<<~SH)
        test ! -e '/etc/ssl/#{domain}.fullchain.pem'
        test ! -L '/etc/ssl/#{domain}.fullchain.pem'
        test ! -e '/etc/ssl/#{domain}.crt'
        test ! -L '/etc/ssl/#{domain}.crt'
        key='/etc/ssl/private/#{domain}.key'
        test ! -L "$key"
        if test -e "$key"; then
          test -f "$key"
          test "$(stat -f %u "$key")" = 0
          mode=$(stat -f %Lp "$key")
          test "$((0$mode & 077))" -eq 0
        fi
        /usr/sbin/acme-client -n -f #{ACME_CONFIG} '#{domain}' >/dev/null
      SH
      log run_acme_issuance!(domain)
    end

    # Additional SNI handles may refer to an admitted SAN, never a new
    # independent ACME order. Existing links must prove the same keypair.
    def ensure_relayd_keypair_links!(handles, owners: handles.keys)
      relayd_keypair_names(pinned_mirror_bytes("/etc/relayd.conf")).each do |name|
        next if handles.key?(name)

        candidates = handles.select { |_, names| names.include?(name) }.keys
        raise Failure, "ambiguous certificate owner for #{name}" unless candidates.one?
        next unless owners.include?(candidates.first)

        ensure_certificate_link!(name, candidates.first)
      end
    end

    def certificate_chain(domain)
      root_script("path='/etc/ssl/#{domain}.fullchain.pem'; if test -L \"$path\"; then exit 1; elif test -f \"$path\"; then cat \"$path\"; elif test ! -e \"$path\"; then :; else exit 1; fi")
    end

    def verify_certificate_chain!(domain, names, pem, store: nil, now: Time.now)
      certificates = pem.scan(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/).map { |text| OpenSSL::X509::Certificate.new(text) }
      leaf = certificates.shift
      raise Failure, "#{domain}: certificate chain missing or incomplete" unless leaf && certificates.any?
      raise Failure, "#{domain}: certificate outside validity window" unless leaf.not_before <= now && leaf.not_after > now + 86_400
      raise Failure, "#{domain}: existing certificate lacks required SANs; authorize renewal separately" unless names.all? { |name| OpenSSL::SSL.verify_certificate_identity(leaf, name) }
      unless store
        store = OpenSSL::X509::Store.new
        store.set_default_paths
      end
      raise Failure, "#{domain}: certificate trust chain invalid: #{store.error_string}" unless store.verify(leaf, certificates)

      true
    end

    def ensure_certificate_link!(name, owner)
      full = "/etc/ssl/#{owner}.fullchain.pem"
      certificate = "/etc/ssl/#{name}.crt"
      source_key = "/etc/ssl/private/#{owner}.key"
      key = "/etc/ssl/private/#{name}.key"
      # Native ACME atomically replaces the full-chain path on renewal.
      # A symlink follows it; a copied certificate would silently go stale.
      root_script(<<~SH)
        test -f '#{full}'
        test ! -L '#{full}'
        test -f '#{source_key}'
        test ! -L '#{source_key}'
        test "$(stat -f %u '#{source_key}')" = 0
        mode=$(stat -f %Lp '#{source_key}')
        test "$((0$mode & 077))" -eq 0
        cert_public=$(/usr/bin/openssl x509 -in '#{full}' -noout -pubkey)
        key_public=$(/usr/bin/openssl pkey -in '#{source_key}' -pubout)
        test -n "$cert_public"
        test "$cert_public" = "$key_public"
        #{certificate_link_guard(full, certificate)}
        #{name != owner ? certificate_key_guard(key, source_key) : ":"}
      SH
    end

    def certificate_link_guard(full, certificate)
      <<~SH
        if test -L '#{certificate}'; then
          link=$(readlink '#{certificate}')
          if test "$link" != '#{full}' && test "$link" != '#{File.basename(full)}'; then exit 1; fi
        elif test -e '#{certificate}'; then
          echo 'existing certificate is not a renewal-safe link: #{certificate}' >&2; exit 1
        else
          ln -s '#{full}' '#{certificate}'
        fi
      SH
    end

    def certificate_key_guard(key, source_key)
      <<~KEY
        if test -L '#{key}'; then
          link=$(readlink '#{key}')
          if test "$link" != '#{source_key}' && test "$link" != '#{File.basename(source_key)}'; then exit 1; fi
        elif test -e '#{key}'; then
          echo 'existing alias key is not owned by the ACME handle: #{key}' >&2; exit 1
        else
          ln -s '#{source_key}' '#{key}'
        fi
      KEY
    end

    def probe_http_challenge!(hosts)
      token = "pub6-#{SecureRandom.hex(24)}"
      path = "/var/www/acme/#{token}"
      body = SecureRandom.hex(32)
      root_script("test -d /var/www/acme; test ! -L /var/www/acme; umask 022; set -C; printf '%s' '#{body}' > '#{path}'")
      begin
        hosts.uniq.sort.each_with_object({}) do |host, failures|
          http = Net::HTTP.new(host, 80, nil)
          http.open_timeout = 4
          http.read_timeout = 4
          http.max_retries = 0
          response = http.get("/.well-known/acme-challenge/#{token}")
          unless response.code == "200" && response.body == body
            failures[host] = "#{host}: HTTP-01 probe failed"
          end
        rescue IOError, SystemCallError, SocketError, Timeout::Error, Net::HTTPBadResponse, Net::ProtocolError => error
          failures[host] = "#{host}: HTTP-01 probe unavailable (#{error.class})"
        end
      ensure
        root_script("test -f '#{path}' && test ! -L '#{path}' && test \"$(sha256 -q '#{path}')\" = '#{Digest::SHA256.hexdigest(body)}' && rm '#{path}'")
      end
    end

    def admitted_dns_paths
      errors = StaticDns.errors(root: @root)
      raise Failure, "DNS inventory: #{errors.join('; ')}" unless errors.empty?

      StaticDns.zone_declarations(root: @root).map { |domain, _| "/var/nsd/zones/master/#{domain}.zone" }
    end

    def prepare_dns_sources!
      paths = admitted_dns_paths
      locked do
        actual = mirror_hashes(paths + paths.map { |path| "#{path}.signed" })
        todo = first_use_dns_sources!(paths, actual)
        assert_revision!
        sign_first_use_sources!(todo) unless todo.empty?
        verify_topology_sources!
        assert_revision!
      end
    rescue IOError, SystemCallError, SocketError, Timeout::Error => error
      raise Failure, "DNS preparation unavailable: #{error.message}"
    end

    def first_use_dns_sources!(paths, actual)
      todo = []
      paths.each do |path|
        wanted = Digest::SHA256.hexdigest(pinned_mirror_bytes(path))
        source_hash = actual.fetch(path)
        signed_hash = actual.fetch("#{path}.signed")
        if source_hash != "missing"
          raise Failure, "unknown unsigned preimage #{path}" unless source_hash == wanted || known_mirror_preimage?("OPENBSD/mirror#{path}", source_hash)
        end
        if signed_hash != "missing"
          raise Failure, "signed zone without unsigned source: #{path}" if source_hash == "missing"
          next
        end
        raise Failure, "first-use source differs from main: #{path}" unless ["missing", wanted].include?(source_hash)

        # Absence of a local key is not proof that an existing domain may
        # safely be re-keyed. Require explicit negative answers, not timeouts.
        StaticDns.first_use!(dns_domain(path), root: @root,
                             confirm_secondary: manual_fleet? ? method(:confirm_first_transfer!) : nil,
                             confirm_unsigned: manual_fleet? ? method(:confirm_unsigned_delegation!) : nil)
        todo << [path, source_hash]
      end
      todo
    end

    def sign_first_use_sources!(todo)
      admit
      stage = root_script("umask 077; mktemp -d /var/tmp/pub6-mirror.XXXXXXXXXX").strip
      raise Failure, "unsafe DNS staging directory" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      { "nsd.conf" => NSD_CONFIG, "acme.conf" => ACME_CONFIG, "dns-signer" => DNS_SIGNER }.each do |name, path|
        stage_dns_payload!(stage, name, pinned_mirror_bytes(path))
      end
      todo.each_with_index { |(path, _), i| stage_dns_payload!(stage, "#{i}.zone", pinned_mirror_bytes(path)) }
      root_script("nsd-checkconf #{stage}/nsd.conf")
      sign_todo_zones!(todo, stage)
      log "dns0: staged #{todo.size} first-use signed sources; no NSD activation; backup #{stage}"
    end

    def sign_todo_zones!(todo, stage)
      todo.each_with_index do |(path, source_hash), i|
        domain = dns_domain(path)
        bytes = pinned_mirror_bytes(path)
        expected = Digest::SHA256.hexdigest(bytes)
        verify_dns_directory!
        root_script(dns_source_guard(path, source_hash, expected))
        assert_revision!
        # Additive and resumable. Never erase a generated private key or
        # signed file after an ambiguous SSH failure. Retain the lock for
        # operator inspection rather than race an orphaned host process.
        output = run_dns_bootstrap!(dns_bootstrap_script(domain, stage, i, path, source_hash, expected))
        log output.strip
      end
    end

    def dns_source_guard(path, source_hash, expected)
      <<~SH
        test ! -e '#{path}.signed' && test ! -L '#{path}.signed' || { echo "dns0: signed target appeared: #{path}.signed" >&2; exit 1; }
        #{if source_hash == "missing"
            "test ! -e '#{path}' && test ! -L '#{path}' || { echo 'dns0: source target appeared: #{path}' >&2; exit 1; }"
          else
            "test -f '#{path}' && test ! -L '#{path}' && test \"$(sha256 -q '#{path}')\" = '#{expected}' || { echo 'dns0: unsigned source changed: #{path}' >&2; exit 1; }"
          end}
      SH
    end

    def dns_bootstrap_script(domain, stage, i, path, source_hash, expected)
      <<~SH
        PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin
        export PATH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        nsd-checkzone '#{domain}' #{stage}/#{i}.zone
        #{source_hash == "missing" ? "temporary=$(mktemp /var/nsd/zones/master/.pub6-source.XXXXXXXXXX)\ntrap 'rm -f \"$temporary\"' EXIT\ninstall -o root -g _nsd -m 640 #{stage}/#{i}.zone \"$temporary\"\nln \"$temporary\" '#{path}'\nrm \"$temporary\"\ntrap - EXIT" : ":"}
        test "$(sha256 -q '#{path}')" = '#{expected}'
        NSD_CONF=#{stage}/nsd.conf ACME_CONF=#{stage}/acme.conf OPENBSD_APPLY_PARENT_PID=$$ OPENBSD_APPLY_OWNER=#{Shellwords.escape(@lock_owner)} ruby #{stage}/dns-signer --bootstrap '#{domain}'
        ldns-verify-zone '#{path}.signed'
      SH
    end

    # A synchronous native command that has definitively exited cannot race
    # a retry. If SSH disappears or no completion marker arrives, retain the
    # lock. Never remove partial key material or presume successful issuance.
    def run_dns_bootstrap!(script)
      run_locked_command!(script, kind: "dns", label: "DNS signing", success: [0])
    end

    def run_acme_issuance!(domain)
      marker = "pub6-acme-exit-#{SecureRandom.hex(16)}"
      stage = "/var/tmp/pub6-acme.#{marker.split('-').last}"
      owner = Shellwords.escape(@lock_owner)
      output = launch_acme_worker!(domain, stage:, marker:, owner:)
      status = acme_exit_status(output, marker)
      unless status
        # A fresh connection may prove the original command finished. It
        # never repeats issuance, clears a foreign lock or guesses from age.
        status = probe_acme_receipt!(domain, stage:, owner:, marker:)
      end
      unless status
        publish_acme_terminal!(stage:, owner:)
        raise Failure, "ACME issuance completion unproved; apply lock retained; receipt #{stage}"
      end

      @lock_handed_off = false
      detail = output.lines.reject { |line| line.strip == "#{marker} #{status}" }.join.strip
      raise Failure, "ACME issuance failed (exit #{status}):\n#{detail}\nreceipt: #{stage}" unless [0, 2].include?(status)

      detail
    end

    # A synchronous native command that has definitively exited cannot race
    # a retry. If SSH disappears or no completion marker arrives, retain the
    # lock. Never remove partial key material or presume successful issuance.
    def launch_acme_worker!(domain, stage:, marker:, owner:)
      script = <<~SH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        # HTTP-01 tokens must be readable by httpd; the enclosing receipt stays private.
        umask 022
        exec /usr/sbin/acme-client -v -f #{ACME_CONFIG} #{Shellwords.escape(domain)}
      SH
      log "tls0: #{domain}: issuance receipt #{stage}"
      @lock_handed_off = true
      worker = acme_worker_script(script:, stage:, marker:, owner:)
      begin
        root_script(<<~SH)
          umask 077
          test "$(cat #{LOCK}/owner)" = #{owner}
          mkdir -m 700 #{stage}
          printf '%s\\n' #{owner} > #{stage}/owner
          # The lease stays occupied if this SSH session disappears.
          nohup /bin/sh -ec #{Shellwords.escape(worker)} </dev/null > #{stage}/worker.log 2>&1 &
          wait "$!"
          cat #{stage}/output
          cat #{stage}/status
        SH
      rescue Failure => error
        log "tls0: #{domain}: #{error.message}; checking durable receipt"
        ""
      end
    end

    def acme_worker_script(script:, stage:, marker:, owner:)
      <<~SH
        umask 077
        test "$(cat #{LOCK}/owner)" = #{owner}
        rc=0
        /bin/sh -ec #{Shellwords.escape(script)} > #{stage}/output 2>&1 || rc=$?
        printf '\\n#{marker} %s\\n' "$rc" > #{stage}/status.new
        mv #{stage}/status.new #{stage}/status
      SH
    end

    def probe_acme_receipt!(domain, stage:, owner:, marker:)
      begin
        receipt = root_script(<<~SH)
          test "$(cat #{LOCK}/owner)" = #{owner}
          test -d #{stage} && test ! -L #{stage}
          test "$(stat -f %u #{stage})" = 0
          test "$(stat -f %Lp #{stage})" = 700
          test "$(cat #{stage}/owner)" = #{owner}
          # The detached worker may still be completing its native order.
          for attempt in 1 2 3 4 5 6; do
            test ! -L #{stage}/status
            test ! -f #{stage}/status || break
            sleep 2
          done
          test -f #{stage}/status && test ! -L #{stage}/status
          cat #{stage}/status
        SH
        status = acme_exit_status(receipt, marker)
      rescue Failure => error
        log "tls0: #{domain}: receipt unavailable: #{error.message}"
      end
      status
    end

    # Only this abandoning client may publish the terminal pointer. A
    # worker finishing while the client is still active cannot release
    # a lease that protects subsequent certificate reconciliation.
    def publish_acme_terminal!(stage:, owner:)
      begin
        root_script(<<~SH)
          umask 077
          test "$(cat #{LOCK}/owner)" = #{owner}
          test -d #{stage} && test ! -L #{stage}
          test "$(cat #{stage}/owner)" = #{owner}
          set -C
          printf '%s\\n' #{stage} > #{LOCK}/terminal
        SH
      rescue Failure => error
        log "lock0: ACME abandonment pointer unavailable: #{error.message}"
      end
    end

    # Accept one nonce-bound, nonsignal exit record; trailing SSH diagnostics
    # cannot hide it. A signal or malformed/duplicate record proves nothing.
    def acme_exit_status(output, marker)
      records = output.lines.filter_map { |line| line.strip[/\A#{Regexp.escape(marker)} (\d+)\z/, 1] }
      return unless records.one?

      status = Integer(records.first)
      status if status.between?(0, 127)
    end

    def run_locked_command!(script, kind:, label:, success:)
      marker = "pub6-#{kind}-exit-#{SecureRandom.hex(16)}"
      @lock_handed_off = true
      output = root_script(<<~SH)
        rc=0
        /bin/sh -ec #{Shellwords.escape(script)} || rc=$?
        printf '\\n#{marker} %s\\n' "$rc"
      SH
      lines = output.lines
      status = lines.last.to_s.strip[/\A#{Regexp.escape(marker)} (\d+)\z/, 1]
      raise Failure, "#{label} completion unproved; apply lock retained" unless status && Integer(status).between?(0, 255)

      @lock_handed_off = false
      detail = lines[0...-1].join.strip
      raise Failure, "#{label} failed (exit #{status}):\n#{detail}" unless success.include?(Integer(status))

      detail
    end

    # vm23 previously assigned the primary directory to _nsd:_nsd (97:97,
    # 0750). Root ownership prevents the service from replacing zone files;
    # preserving group and mode retains NSD's read/traverse access.
    # Only the admitted public zone sources and their signed counterparts
    # may undergo the observed _nsd:_nsd 0640 -> root:_nsd 0640 transition.
    # No recursive chown, no private keys, no changed bytes or wider access.
    def reconcile_dns_file_ownership!(paths)
      raise Failure, "DNS file ownership repair requires manual fleet" unless manual_fleet?
      unless paths.all? { |path| dns_source?(path) } && (paths - admitted_dns_paths).empty?
        raise Failure, "unadmitted DNS file ownership scope"
      end

      locked do
        assert_revision!
        verify_dns_directory!(repair: true)
        output = root_script(dns_file_ownership_script(paths))
        log output.strip unless output.strip.empty?
      end
    end

    def dns_file_ownership_script(paths)
      raise Failure, "DNS file ownership repair requires the manual fleet lock" unless manual_fleet? && @lock_owner
      files = paths.flat_map { |path| [path, "#{path}.signed"] }.map { |path| Shellwords.escape(path) }.join(" ")
      owner = Shellwords.escape(@lock_owner)
      <<~SH
        test "$(cat #{LOCK}/owner)" = #{owner}
        #{dns_ownership_check_loop(files).strip}
        #{dns_ownership_repair_loop(files, owner).strip}
      SH
    end

    def dns_ownership_check_loop(files)
      <<~SH
        for file in #{files}; do
          if test -L "$file" || ! test -f "$file" || test "$(stat -f %l "$file")" != 1; then
            echo "dns0: unsafe zone file: $file (missing, symlink, nonregular or hard-linked)" >&2
            exit 1
          fi
          uid=$(stat -f %u "$file")
          gid=$(stat -f %g "$file")
          mode=$(stat -f %Lp "$file")
          if test "$uid" = 0 && test "$((0$mode & 022))" -eq 0; then
            continue
          fi
          if test "$uid:$gid:$mode" != 97:97:640 || test "$(id -u _nsd)" != 97 || test "$(id -g _nsd)" != 97; then
            echo "dns0: unsafe zone file: $file uid=$uid gid=$gid mode=$mode; ownership repair not admitted" >&2
            exit 1
          fi
        done
      SH
    end

    def dns_ownership_repair_loop(files, owner)
      <<~SH
        for file in #{files}; do
          test ! -L "$file" && test -f "$file" && test "$(stat -f %l "$file")" = 1
          uid=$(stat -f %u "$file")
          mode=$(stat -f %Lp "$file")
          if test "$uid" = 0 && test "$((0$mode & 022))" -eq 0; then
            continue
          fi
          test "$(stat -f '%u:%g:%Lp' "$file")" = 97:97:640
          test "$(cat #{LOCK}/owner)" = #{owner}
          before=$(stat -f '%d:%i' "$file")
          hash=$(sha256 -q "$file")
          chown -h 0 "$file"
          test ! -L "$file" && test -f "$file"
          test "$(stat -f '%d:%i' "$file")" = "$before"
          test "$(stat -f '%u:%g:%Lp:%l' "$file")" = 0:97:640:1
          test "$(sha256 -q "$file")" = "$hash"
          echo "dns0: reconciled $file owner 97 -> 0; group 97, mode 640 and bytes retained"
        done
      SH
    end

    def reconcile_dns_directory!
      locked do
        assert_revision!
        verify_dns_directory!(repair: manual_fleet?)
      end
    end

    def verify_dns_directory!(repair: false)
      repair_script = nil
      if repair
        raise Failure, "DNS directory repair requires the manual fleet lock" unless manual_fleet? && @lock_owner

        repair_script = dns_directory_repair_script
      end
      output = root_script(<<~SH)
        for dir in /var /var/nsd /var/nsd/zones /var/nsd/zones/master; do
          if test -L "$dir" || ! test -d "$dir"; then
            echo "dns0: unsafe directory: $dir (missing, symlink or non-directory)" >&2
            exit 1
          fi
          uid=$(stat -f %u "$dir")
          gid=$(stat -f %g "$dir")
          mode=$(stat -f %Lp "$dir")
          #{repair_script}
          if test "$uid" != 0 || test "$((0$mode & 022))" -ne 0; then
            echo "dns0: unsafe directory: $dir uid=$uid gid=$gid mode=$mode; expected root-owned, not group/other writable" >&2
            exit 1
          fi
        done
      SH
      log output.strip unless output.strip.empty?
      log "dns0: primary zone directory ownership and permissions verified"
    end

    def dns_directory_repair_script
      <<~SH
        if test "$dir" = /var/nsd/zones/master && test "$uid:$gid:$mode" = 97:97:750 &&
           test "$(id -u _nsd)" = 97 && test "$(id -g _nsd)" = 97; then
          test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
          before=$(stat -f '%d:%i' "$dir")
          chown -h 0 "$dir"
          test ! -L "$dir" && test -d "$dir"
          test "$(stat -f '%d:%i' "$dir")" = "$before"
          test "$(stat -f '%u:%g:%Lp' "$dir")" = 0:97:750
          echo "dns0: reconciled $dir owner 97 -> 0; group 97 and mode 750 retained"
          uid=0
        fi
      SH
    end

    def confirm_unsigned_delegation!(domain)
      return false if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      @unsigned_review ||= {}
      return true if @unsigned_review[domain]
      # The DNS layer checks both resolvers and registry authorities first.
      if domain == "bsdports.net"
        log "dns0: #{domain}: approved unsigned delegation review"
        return @unsigned_review[domain] = true
      end

      File.open("/dev/tty", "r+") do |tty|
        tty.puts "dns0: #{domain}: both resolvers and two .net registry servers return no DS; DNSSEC denial lacks AD"
        tty.puts "Verify at Domeneshop that this domain has no registered DS records. Do not remove any existing DS."
        tty.print "Confirm unsigned delegation? [y/N] "
        tty.flush
        @unsigned_review[domain] = tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      false
    end

    def confirm_first_transfer!(domain, detail)
      return false if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      if manual_fleet? && APPROVED_FIRST_TRANSFER.include?(domain)
        log "dns0: #{domain}: approved first-transfer review (#{detail})"
        return true
      end

      File.open("/dev/tty", "r+") do |tty|
        tty.puts "dns0: #{domain}: secondary has no usable SOA (#{detail}); primary is absent and parent DS admission passed"
        tty.puts "Confirm in Domeneshop that this is a new secondary zone, with no previous DNS data or keys to recover."
        tty.print "Prepare this zone? [y/N] "
        tty.flush
        tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      false
    end

    def stage_dns_payload!(stage, name, bytes)
      root_script("umask 077; printf '%s' #{Shellwords.escape(bytes)} > #{stage}/#{name}; " \
                  "test \"$(sha256 -q #{stage}/#{name})\" = '#{Digest::SHA256.hexdigest(bytes)}'")
    end

    def verify_topology_sources!
      paths = admitted_dns_paths
      actual = mirror_hashes(paths)
      paths.each do |path|
        hash = actual.fetch(path)
        expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(path))
        unless hash == expected || known_mirror_preimage?("OPENBSD/mirror#{path}", hash)
          raise Failure, "DNS source missing or unknown: #{path}; run redeploy dns-prepare"
        end
        root_script("test -f '#{path}' && test ! -L '#{path}' && test -f '#{path}.signed' && test ! -L '#{path}.signed' && nsd-checkzone '#{dns_domain(path)}' '#{path}.signed' && ldns-verify-zone '#{path}.signed'")
      end
    end

    def prepare_topology_update!(confirm_unsigned: nil)
      # Explicit scope: a changed topology can retire previously served names.
      # Do not run it implicitly in an unattended fleet tick.
      raise Failure, "DNS topology change requires a manual invocation" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      @topology_snapshot = topology_snapshot
      @unsigned_preserved_domains = []
      failures = []
      @topology_snapshot.each do |domain, (serial, keys)|
        preserve = ->(name) { existing_authorities_match?(name, serial, keys) }
        begin
          StaticDns.parent_ds_compatible!(domain, keys, confirm_unsigned:, preserve_existing: preserve)
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
          failures << error.message
        end
      end
      raise Failure, "DNS topology baseline unavailable:\n#{failures.map { |failure| "dns0: #{failure}" }.join("\n")}" unless failures.empty?

      log "dns0: explicit topology activation; names absent from main will retire"
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      raise Failure, "DNS topology baseline unavailable: #{error.message}"
    end

    # This is a primary-only transaction. No DS exists at the parent, and
    # the already served primary must match the verified local signed zone.
    # A broken secondary must not prevent reconfiguring and notifying NSD.
    # Both authorities and authenticated parent DS remain mandatory for
    # public admission; this path never creates or replaces signing keys.
    def existing_authorities_match?(domain, serial, keys)
      authority = StaticDns.nameserver(root: @root)
      soa = StaticDns.query_authority(authority, domain, "SOA")
      observed_keys = StaticDns.query_authority(authority, domain, "DNSKEY")
      ns = StaticDns.query_authority(authority, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
      matches = soa.one? && soa.first.split[2] == serial.to_s &&
        StaticDns.canonical_keys(observed_keys) == StaticDns.canonical_keys(keys) &&
        ns == %w[ns.brgen.no ns.hyp.net]
      if matches
        (@unsigned_preserved_domains ||= []) << domain
        log "dns0: #{domain}: existing primary and signed source match; secondary and DS pending public admission"
      else
        log "dns0: #{domain}: existing primary differs from signed source"
      end
      matches
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      log "dns0: #{domain}: existing primary continuity unproved: #{error.message}"
      false
    end

    def signed_zone_snapshot(path)
      domain = dns_domain(path)
      output = root_script("ldns-read-zone -E DNSKEY '#{path}.signed'")
      keys = output.lines.filter_map { |line| line[/\sIN\s+DNSKEY\s+(\d+\s+\d+\s+\d+\s+[A-Za-z0-9+\/=]+)/, 1] }
      raise Failure, "#{domain}: signed DNSKEY set missing" if keys.empty?

      [runtime_soa(path), keys]
    end

    def topology_snapshot
      admitted_dns_paths.to_h { |path| [dns_domain(path), signed_zone_snapshot(path)] }
    end

    def verify_primary_topology!
      snapshot = @topology_snapshot || topology_snapshot
      server = StaticDns.nameserver(root: @root)
      snapshot.each do |domain, (expected, expected_keys)|
        soa = StaticDns.query_authority(server, domain, "SOA")
        keys = StaticDns.query_authority(server, domain, "DNSKEY")
        ns = StaticDns.query_authority(server, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
        raise Failure, "#{domain}: primary SOA or DNSKEY not confirmed" unless soa.one? && soa.first.split[2] == expected.to_s && StaticDns.canonical_keys(keys) == StaticDns.canonical_keys(expected_keys) && ns == %w[ns.brgen.no ns.hyp.net]
      end
      log "dns0: #{snapshot.size} primary zones confirmed; secondary and parent DS remain separate"
    rescue IOError, SystemCallError, SocketError => error
      raise Failure, "DNS topology verification: #{error.message}"
    end

    # Zone-content changes are independent of new delegation and topology.
    # Existing native configuration must already match the pinned inventory.
    def verify_dns_topology!
      errors = StaticDns.errors(root: @root)
      raise Failure, "DNS inventory: #{errors.join('; ')}" unless errors.empty?
      expected = [NSD_CONFIG, ACME_CONFIG].to_h { |path| [path, Digest::SHA256.hexdigest(pinned_mirror_bytes(path))] }
      raise Failure, "DNS topology or ACME configuration requires separate admission" unless mirror_hashes(expected.keys) == expected
    end

    def runtime_soa(path)
      output = root_script("ldns-read-zone -E SOA '#{path}.signed'")
      serial = output.lines.filter_map { |line| line[/\sIN\s+SOA\s+\S+\s+\S+\s+(\d+)\b/, 1] }
      raise Failure, "missing or invalid runtime SOA #{path}" unless serial.one? && Integer(serial.first).between?(0, 0xffffffff)

      Integer(serial.first)
    end

    def prepare_soa_contact_repair!(path)
      domain = dns_domain(path)
      @dns_baseline, @soa_contact_keys = signed_zone_snapshot(path)
      verify_soa_contact_primary!(domain, @dns_baseline, @soa_contact_keys)
      StaticDns.parent_ds_compatible!(domain, @soa_contact_keys, preserve_existing: ->(name) { name == domain })
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      raise Failure, "#{domain}: SOA contact repair baseline unavailable: #{error.message}"
    end

    def verify_soa_contact_primary!(domain, serial, keys, contact: nil)
      server = StaticDns.nameserver(root: @root)
      soa = StaticDns.query_authority(server, domain, "SOA")
      ns = StaticDns.query_authority(server, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
      observed = StaticDns.query_authority(server, domain, "DNSKEY")
      fields = soa.one? ? soa.first.split : []
      unless fields[0]&.downcase == "ns.brgen.no." && fields[2] == serial.to_s &&
             (!contact || fields[1]&.downcase == contact) &&
             ns == %w[ns.brgen.no ns.hyp.net] &&
             StaticDns.canonical_keys(observed) == StaticDns.canonical_keys(keys)
        raise Failure, "#{domain}: primary SOA or DNSKEY continuity unproved"
      end
    end

    def prepare_dns_update!(paths)
      raise Failure, "DNS scope accepts existing unsigned sources only" unless paths.all? { |path| dns_source?(path) }
      # One zone per transaction bounds propagation and rollback work.
      raise Failure, "DNS release needs one changed zone at a time" unless paths.one?

      domain = dns_domain(paths.first)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
      findings = StaticDns.authoritative_errors(root: @root, domains: [domain], unsigned:)
      findings += StaticDns.public_errors(root: @root, domains: [domain], unsigned:)
      raise DnsBaselinePending, "DNS baseline: #{findings.join('; ')}" unless findings.empty?

      @dns_baseline = runtime_soa(paths.first)
      verify_dns_serial!(domain, @dns_baseline)
    rescue IOError, SystemCallError, SocketError => error
      raise Failure, "DNS baseline unavailable: #{error.message}"
    end

    def verify_dns_serial!(domain, expected)
      [StaticDns.nameserver(root: @root), "ns.hyp.net"].each do |server|
        soa = StaticDns.query_authority(server, domain, "SOA")
        raise Failure, "#{domain}: #{server} SOA has not reached #{expected}" unless soa.one? && soa.first.split[2] == expected.to_s
      end
    end

    def verify_dns_update!(path)
      domain = dns_domain(path)
      serial = runtime_soa(path)
      delta = (serial - @dns_baseline) % (1 << 32)
      raise Failure, "#{domain}: runtime SOA did not advance" unless delta.between?(1, (1 << 31) - 1)

      if @soa_contact_repair == path
        verify_soa_contact_update!(domain, serial)
        return
      end

      # Wait off-host for the secondary transfer; the detached worker retains
      # its lock and restores the source if acknowledgement never arrives.
      deadline = @clock.call + 240
      loop do
        begin
          verify_dns_serial!(domain, serial)
          unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
          findings = StaticDns.authoritative_errors(root: @root, domains: [domain], unsigned:)
          findings += StaticDns.public_errors(root: @root, domains: [domain], unsigned:)
          raise Failure, findings.join("; ") unless findings.empty?
          log "dns0: #{domain} SOA #{serial}; both authorities verified; #{unsigned.include?(domain) ? 'unsigned delegation admitted' : 'parent DS verified'}"
          return
        rescue Failure, IOError, SystemCallError, SocketError => error
          raise Failure, "DNS confirmation failed: #{error.message}" if @clock.call >= deadline

          @sleep.call(5)
        end
      end
    end

    def verify_soa_contact_update!(domain, serial)
      # NSD reload acknowledgement means queued, not already served.
      deadline = @clock.call + 30
      begin
        verify_soa_contact_primary!(domain, serial, @soa_contact_keys, contact: "hostmaster.brgen.no.")
      rescue Failure, IOError, SystemCallError, SocketError, Timeout::Error => error
        raise Failure, "#{domain}: SOA contact activation unconfirmed: #{error.message}" if @clock.call >= deadline

        @sleep.call(2)
        retry
      end
      StaticDns.parent_ds_compatible!(domain, @soa_contact_keys, preserve_existing: ->(name) { name == domain })
      log "dns0: #{domain} SOA #{serial}; source metadata reconciled, primary keys retained; public admission pending"
    end

    # Reviewed one-time transitions from the predecessor history, whose
    # blobs are not ancestors of this checkout. Bind both exact byte hashes
    # and the path; never extend this exception to configuration admission.
    MIGRATION_PREIMAGES = {
      # 27a51affdbacb97c91c06534d022eee7072d3d94: remove retired app.
      "OPENBSD/mirror/usr/local/libexec/ci-prepare.ksh" => %w[
        8982eaebba9e2ddb6b67811aa68d9b929ed1dd84282ecd2bb675ca748183de89
        ccc1c00c515775b907691017d6e619008558b5e1f1dc285ff1b796786adc7240
      ].freeze,
      # Reviewed installed diff (2026-12-13): retire mrdamascy, refuse host installs,
      # and bound database tasks by elapsed time as well as CPU.
      "OPENBSD/mirror/usr/local/libexec/rails-task.ksh" => %w[
        0dc0d5511c89505df6160ecc317ae1b618ea58dc1d8fa7cc3409e8f63f1e33a1
        6503dc6af01be43a51b2349123d6e8e8a4556fad9ec5a778dfaef53b8dfa4f11
      ].freeze,
      # f1789f748619892adcf6d1753c572a537656fb15: current off-host release manual.
      "OPENBSD/mirror/usr/local/man/man8/vps-deploy.8" => %w[
        9b26798c6cb27fef6105bda1cc838dd11a3966648ee913eecbb6d7802b0504c0
        12beb9a1c15170396dfcba8567548fe8f23ac55a7875e0ffd73300203e8c756e
      ].freeze
    }.freeze

    def known_mirror_preimage?(source, hash, desired: nil)
      return true if desired && MIGRATION_PREIMAGES[source] == [hash, desired]

      !mirror_preimage(source, hash).nil?
    end

    def mirror_preimage(source, hash)
      return unless hash&.match?(/\A[0-9a-f]{64}\z/)

      # Older production installations can predate the last 20 changes.
      # Read the complete committed path history off-host; hash each blob once.
      @mirror_history ||= {}
      candidates = @mirror_history[source] ||= git("log", "--format=%H", @sha, "--", source).lines.filter_map do |revision|
        git("ls-tree", revision.strip, "--", source)[/\A100(?:644|755) blob ([0-9a-f]{40,64})\t/, 1]
      end.uniq
      candidates.each do |oid|
        bytes = mirror_blob(oid)
        return bytes if Digest::SHA256.hexdigest(bytes) == hash
      end
      nil
    end

    def verify_mirror_source!(entry)
      bytes = entry.fetch(:bytes)
      raise Failure, "non-text mirror payload" unless bytes.dup.force_encoding(Encoding::UTF_8).valid_encoding? && !bytes.include?("\0")

      source = entry.fetch(:source)
      return if SECURITY_PREIMAGES.key?(source.delete_prefix("OPENBSD/mirror"))
      return if mirror_config_admission!(source, bytes)
      return if source.end_with?(".8")

      verify_mirror_syntax!(source, bytes)
    end

    def mirror_config_admission!(source, bytes)
      if @name == "dns" && dns_source?(source.delete_prefix("OPENBSD/mirror"))
        raise Failure, "external or generated DNS records: #{source}" if bytes.match?(/^\s*\$(?:INCLUDE|GENERATE)\b/i)
        return true
      end

      if @name == "dns-topology" && source == "OPENBSD/mirror#{NSD_CONFIG}"
        raise Failure, "external NSD configuration include" if bytes.match?(/^\s*include\s*:/i)
        return true
      end

      if source == "OPENBSD/mirror#{ACME_CONFIG}"
        acme_handles(bytes)
        raise Failure, "external configuration include: #{source}" if bytes.match?(/^\s*include\b/i)
        return true
      end
      if WEB_CONFIG.key?(source.delete_prefix("OPENBSD/mirror"))
        raise Failure, "external configuration include: #{source}" if bytes.match?(/^\s*include\b/i)

        # Native parser admission is a lightweight operational check on the
        # staged configuration, not a production test suite or build.
        return true
      end
      false
    end

    def verify_mirror_syntax!(source, bytes)
      interpreter = case bytes.lines.first.to_s
                    when /\A#!.*\bruby\b/ then RbConfig.ruby
                    when %r{\A#!\s*/bin/ksh\b} then "ksh"
                    when %r{\A#!\s*/bin/sh\b} then "/bin/sh"
                    when /\A#!.*\bzsh\b/ then "zsh"
                    else
                      raise Failure, "no admitted syntax verifier for #{source}" unless source.end_with?(".rb")

                      RbConfig.ruby
                    end
      Dir.mktmpdir("mirror-check-") do |directory|
        path = File.join(directory, File.basename(source))
        File.binwrite(path, bytes)
        sh!("mirror syntax #{source}", interpreter, interpreter == RbConfig.ruby ? "-c" : "-n", path)
      end
    end

    def acme_handles(bytes)
      names = bytes.scan(/^domain[ \t]+"([a-z0-9][a-z0-9.-]*[a-z0-9])"[ \t]*\{/).flatten
      count = bytes.lines.count { |line| line.match?(/^domain[ \t]+/) }
      raise Failure, "invalid or duplicate ACME handles" if names.empty? || names.size != count || names.uniq != names
      raise Failure, "ACME handle inventory differs from admitted zones" unless names.sort == StaticDns.zone_declarations(root: @root).map(&:first).sort

      bytes.scan(/^domain\s+"([^"]+)"\s*\{(.*?)^\}/m).each do |domain, body|
        unless body.scan(/^\s*domain key "([^"]+)"/).flatten == ["/etc/ssl/private/#{domain}.key"] &&
               body.scan(/^\s*domain full chain certificate "([^"]+)"/).flatten == ["/etc/ssl/#{domain}.fullchain.pem"] &&
               body.scan(/^\s*challengedir "([^"]+)"/).flatten == ["/var/www/acme"]
          raise Failure, "noncanonical ACME paths for #{domain}"
        end
      end

      names
    end

    def root_script(script)
      remote("doas -n /bin/sh -ec #{Shellwords.escape(script)}")
    end

    MIRROR_CONFIRM_POLLS = 30
    MIRROR_STATUS_POLLS = 45
    MIRROR_POLL_GAP = 5

    def apply_mirror_files!(changed, actual, expected, cutover: [], master_cutover: nil, boot_enabled: nil)
      verify_mirror_transaction_scope!(changed, master_cutover, boot_enabled)
      # Stage root-owned bytes, not a user-writable archive in /tmp.
      stage = root_script("umask 077; mktemp -d /var/tmp/pub6-mirror.XXXXXXXXXX").strip
      raise Failure, "unsafe mirror staging directory" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      log "mirror0: backup #{stage}"
      dns_paths = @name == "dns" ? changed.keys : []
      web_services = stage_mirror_payloads!(stage, changed, actual, cutover, master_cutover, dns_paths)
      preflight = mirror_preflight_steps(changed, actual, stage, dns_paths)
      install = mirror_install_steps(changed, actual, stage, dns_paths)
      rollback = mirror_rollback_steps(changed, actual, stage)
      activation, restore_services = mirror_activation_steps(stage, changed, web_services, dns_paths)
      app_preflight, app_activation, app_restore = cutover_steps(stage, cutover) unless cutover.empty?
      if master_cutover
        app_preflight, app_activation, app_restore, master_start, master_stop = master_launcher_steps(stage, actual.fetch(MASTER_LAUNCHER), expected.fetch(MASTER_LAUNCHER))
        activation = [activation, master_start].reject(&:empty?).join("\n")
      end
      worker = mirror_worker_script(stage, preflight:, install:, rollback:, activation:, restore_services:,
                                    app_preflight:, app_activation:, app_restore:, master_stop:,
                                    poll_confirm: dns_paths.empty? && !changed.key?(NSD_CONFIG) && cutover.empty? && !master_cutover)
      run_mirror_transaction!(stage, worker, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
    ensure
      @cutover_poll_limit = nil
    end
    def verify_mirror_transaction_scope!(changed, master_cutover, boot_enabled)
      if master_cutover && changed.keys != [MASTER_LAUNCHER]
        raise Failure, "MASTER launcher transaction must be isolated"
      end
      if boot_enabled && changed.keys != [BOOT_CONFIG]
        raise Failure, "boot policy transaction must be isolated"
      end
    end

    def stage_mirror_payloads!(stage, changed, actual, cutover, master_cutover, dns_paths)
      rows = changed.to_a
      unless dns_paths.empty?
        signer = pinned_mirror_bytes(DNS_SIGNER)
        root_script("umask 077; printf '%s' #{Shellwords.escape(signer)} > #{stage}/dns-signer; " \
                    "test \"$(sha256 -q #{stage}/dns-signer)\" = '#{Digest::SHA256.hexdigest(signer)}'")
      end
      web_services = WEB_CONFIG.filter_map { |path, service| service if changed.key?(path) }
      # The durable manifest maps each numbered backup to its actual path.
      manifest = JSON.pretty_generate(revision: @sha, owner: @lock_owner, cutover: cutover, master_cutover: !master_cutover.nil?, files: rows.map.with_index do |(path, entry), index|
        { index:, path:, before: actual.fetch(path), after: entry.fetch(:hash), mode: entry.fetch(:mode) }
      end)
      root_script("umask 077; printf '%s' #{Shellwords.escape(manifest)} > #{stage}/manifest.json")
      rows.each_with_index do |(_path, entry), index|
        root_script("umask 077; printf '%s' #{Shellwords.escape(entry[:bytes])} > #{stage}/#{index}.new; " \
                    "test \"$(sha256 -q #{stage}/#{index}.new)\" = '#{entry[:hash]}'")
      end
      web_services
    end

    def mirror_preflight_steps(changed, actual, stage, dns_paths)
      changed.to_a.each_with_index.map do |(path, entry), index|
        checks = mirror_preflight_base(path, entry, actual, stage, index)
        mirror_preflight_syntax_checks!(checks, path, stage, index)
        mirror_preflight_service_checks!(checks, path, entry, stage, index, dns_paths)
        checks.join("\n")
      end.join("\n")
    end

    def mirror_preflight_base(path, entry, actual, stage, index)
      parents = File.dirname(path).split("/").reject(&:empty?).each_with_object([]) do |part, chain|
        chain << "#{chain.last}/#{part}"
      end
      checks = parents.map { |parent| "safe_dir '#{parent}'" }
      checks << "safe_file '#{path}'"
      checks << "test \"$(sha256 -q '#{path}')\" = '#{actual.fetch(path)}'"
      checks << "test \"$(sha256 -q #{stage}/#{index}.new)\" = '#{entry[:hash]}'"
      checks << "cp -p '#{path}' #{stage}/#{index}.old"
      checks
    end

    def mirror_preflight_syntax_checks!(checks, path, stage, index)
      if path == "/etc/pf.conf"
        # This admitted transition is comment-only. Validate both files,
        # but never reload PF or disturb the active ruleset or states.
        checks << "/sbin/pfctl -n -f #{stage}/#{index}.old"
        checks << "/sbin/pfctl -n -f #{stage}/#{index}.new"
      elsif path == "/etc/doas.conf"
        checks << "/usr/bin/doas -C #{stage}/#{index}.old"
        checks << "/usr/bin/doas -C #{stage}/#{index}.new"
      elsif SCRIPT_PREIMAGES.key?(path) || path == MASTER_LAUNCHER
        interpreter = path.start_with?("/etc/rc.d/") ? "/bin/ksh" : "/bin/sh"
        checks << "#{interpreter} -n #{stage}/#{index}.old"
        checks << "#{interpreter} -n #{stage}/#{index}.new"
        checks << "test -x '#{path}'"
      end
    end

    def mirror_preflight_service_checks!(checks, path, entry, stage, index, dns_paths)
      if (service = WEB_CONFIG[path])
        checks << "/usr/sbin/rcctl check #{service}"
        checks << "/usr/sbin/#{service} -n -f #{stage}/#{index}.old"
        checks << "/usr/sbin/#{service} -n -f #{stage}/#{index}.new"
        checks.concat(relayd_certificate_checks(entry.fetch(:bytes))) if service == "relayd"
      end
      if dns_paths.include?(path)
        checks.concat(mirror_dns_preflight_checks(path, stage, index))
      end
      if path == NSD_CONFIG
        checks << "nsd-checkconf #{stage}/#{index}.old"
        checks << "nsd-checkconf #{stage}/#{index}.new"
        checks << "nsd-control status"
      end
      if path == ACME_CONFIG
        acme_handles(entry.fetch(:bytes)).each do |domain|
          checks << "/usr/sbin/acme-client -n -f #{stage}/#{index}.new '#{domain}'"
        end
      end
    end

    def mirror_dns_preflight_checks(path, stage, index)
      domain = dns_domain(path)
      ["safe_file '#{path}.signed'",
       "nsd-checkzone '#{domain}' #{stage}/#{index}.old",
       "nsd-checkzone '#{domain}' #{stage}/#{index}.new",
       "ldns-verify-zone '#{path}.signed'",
       "nsd-control status"]
    end

    def mirror_install_steps(changed, actual, stage, dns_paths)
      changed.to_a.each_with_index.map do |(path, entry), index|
        <<~SH
          test "$(sha256 -q '#{path}')" = '#{actual.fetch(path)}'
          touch #{stage}/#{index}.intent
          replace '#{path}' #{stage}/#{index}.old #{stage}/#{index}.new #{WEB_CONFIG.key?(path) || SECURITY_PREIMAGES.key?(path) || path == BOOT_CONFIG || path == ACME_CONFIG || path == NSD_CONFIG || dns_paths.include?(path) ? "$(stat -f %Lp #{stage}/#{index}.old)" : entry[:mode]}
          test "$(sha256 -q '#{path}')" = '#{entry[:hash]}'
        SH
      end.join("\n")
    end

    def mirror_rollback_steps(changed, actual, stage)
      changed.to_a.each_with_index.to_a.reverse.map do |(path, entry), index|
        <<~SH
          if [ -f #{stage}/#{index}.intent ]; then
            if [ -L '#{path}' ] || [ ! -f '#{path}' ]; then
              failed=1
            else
              current=$(sha256 -q '#{path}') || current=unreadable
              case "$current" in
                '#{actual.fetch(path)}') ;;
                '#{entry.fetch(:hash)}')
                  mode=$(stat -f %Lp #{stage}/#{index}.old) &&
                    replace '#{path}' #{stage}/#{index}.old #{stage}/#{index}.old "$mode" &&
                    test "$(sha256 -q '#{path}')" = '#{actual.fetch(path)}' || failed=1
                  ;;
                *) echo "foreign mirror change: #{path}" >&2; failed=1 ;;
              esac
            fi
          fi
        SH
      end.join("\n")
    end

    def mirror_activation_steps(stage, changed, web_services, dns_paths)
      activation = web_services.map do |service|
        "touch #{stage}/#{service}.intent\n/usr/sbin/rcctl restart #{service}\n/usr/sbin/rcctl check #{service}"
      end.join("\n")
      restore_services = web_services.map do |service|
        "if [ -f #{stage}/#{service}.intent ]; then /usr/sbin/rcctl restart #{service} && /usr/sbin/rcctl check #{service} || failed=1; fi"
      end.join("\n")
      if changed.key?(NSD_CONFIG)
        activation, restore_services = mirror_nsd_activation(stage, activation, restore_services)
      end
      dns_paths.each do |path|
        activation, restore_services = mirror_dns_activation(stage, path, activation, restore_services)
      end
      [activation, restore_services]
    end

    def mirror_nsd_activation(stage, activation, restore_services)
      marker = "#{stage}/nsd.intent"
      activation = [activation, "touch #{marker}", "nsd-control reconfig", "nsd-control status", "nsd-control notify"].reject(&:empty?).join("\n")
      restore_services = [restore_services, "if [ -f #{marker} ]; then nsd-control reconfig && nsd-control status && nsd-control notify || failed=1; fi"].reject(&:empty?).join("\n")
      [activation, restore_services]
    end

    def mirror_dns_activation(stage, path, activation, restore_services)
      domain = dns_domain(path)
      marker = "#{stage}/dns.intent"
      # Use the exact staged signer for forward and compensating updates,
      # even if other installed maintenance scripts differ.
      resign = "OPENBSD_APPLY_PARENT_PID=$$ OPENBSD_APPLY_OWNER=#{Shellwords.escape(@lock_owner)} ruby #{stage}/dns-signer --resign '#{domain}'"
      reload = "nsd-control reload '#{domain}'"
      notify = "nsd-control notify '#{domain}'"
      activate = "#{reload} && #{notify}"
      activation = [activation, "touch #{marker}", resign, reload, notify].reject(&:empty?).join("\n")
      restore_services = [restore_services, "if [ -f #{marker} ]; then #{resign} && #{activate} || failed=1; fi"].reject(&:empty?).join("\n")
      [activation, restore_services]
    end

    def mirror_worker_script(stage, preflight:, install:, rollback:, activation:, restore_services:,
                             app_preflight:, app_activation:, app_restore:, master_stop:, poll_confirm:)
      <<~SH
        umask 077
        PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin
        export PATH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        # Record ownership before the first mutation; only this worker may
        # claim a staged transaction, even if a transport retries its launch.
        mkdir #{stage}/running
        #{mirror_worker_functions}
        #{mirror_worker_replace}
        #{mirror_worker_finish(stage, master_stop, rollback, app_restore, restore_services)}
        #{preflight}
        #{app_preflight}
        #{app_activation}
        #{install}
        #{activation}
        touch #{stage}/ready
        remaining=#{poll_confirm ? MIRROR_CONFIRM_POLLS : 180}
        while [ ! -f #{stage}/decision ] && [ "$remaining" -gt 0 ]; do
          sleep #{MIRROR_POLL_GAP}
          remaining=$((remaining - 1))
        done
        # Hard-link arbitration: timeout and acknowledgement cannot both win.
        ln #{stage}/abort #{stage}/decision 2>/dev/null || true
        test "$(cat #{stage}/decision)" = commit
      SH
    end

    def mirror_worker_functions
      <<~SH
        unsafe_path() {
          echo "mirror0: unsafe $1: $2" >&2
          stat -f 'uid=%u gid=%g mode=%Lp links=%l' "$2" >&2 || true
          exit 1
        }
        safe_dir() {
          test -d "$1" && test ! -L "$1" && test "$(stat -f %u "$1")" = 0 &&
            mode=$(stat -f %Lp "$1") && test "$((0$mode & 022))" -eq 0 || unsafe_path directory "$1"
        }
        safe_file() {
          test -f "$1" && test ! -L "$1" && test "$(stat -f %u "$1")" = 0 &&
            test "$(stat -f %l "$1")" = 1 &&
            mode=$(stat -f %Lp "$1") && test "$((0$mode & 022))" -eq 0 || unsafe_path file "$1"
        }
        dir_id() {
          test -d "$1" && test ! -L "$1" || return 1
          stat -f %i "$1"
        }
      SH
    end

    def mirror_worker_replace
      <<~SH
        replace() {
          temporary=$(mktemp "$1.pub6.XXXXXXXXXX") || return 1
          if cp -p "$2" "$temporary" && cat "$3" > "$temporary" &&
             chmod "$4" "$temporary" && mv -f "$temporary" "$1"; then
            return 0
          fi
          rm -f "$temporary"
          return 1
        }
      SH
    end

    def mirror_worker_finish(stage, master_stop, rollback, app_restore, restore_services)
      <<~SH
        finish() {
          result=$?
          trap - 0 INT TERM
          #{mirror_worker_result_branch(stage, master_stop, rollback, app_restore, restore_services)}
          if test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}; then
            # No mutation follows this receipt. A later invocation can finish
            # release if this worker is interrupted before the atomic rename.
            printf '%s\\n' #{stage} > #{LOCK}/terminal
            #{terminal_lock_reaper_command(stage)}
          fi
          exit "$result"
        }
        trap finish 0
        trap '' HUP
        trap 'exit 1' INT TERM
      SH
    end

    def mirror_worker_result_branch(stage, master_stop, rollback, app_restore, restore_services)
      <<~SH
        if [ "$result" -ne 0 ]; then
          failed=0
          #{master_stop || ":"}
          if [ "$failed" -eq 0 ]; then
            #{rollback}
          fi
          if [ "$failed" -eq 0 ]; then
            #{app_restore || ":"}
            if [ "$failed" -eq 0 ]; then
              #{restore_services.empty? ? ":" : restore_services}
            fi
          fi
          if [ "$failed" -ne 0 ]; then
            touch #{stage}/rollback-incomplete
            exit 1
          fi
          touch #{stage}/rolled-back
        else
          touch #{stage}/complete
        fi
      SH
    end

    def run_mirror_transaction!(stage, worker, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      root_script("umask 077; printf '%s' #{Shellwords.escape(worker)} > #{stage}/worker; " \
                  "printf commit > #{stage}/commit; printf abort > #{stage}/abort")
      # From this point only the detached transaction may release the host
      # lock. Ambiguous launch or rollback retains it for inspection.
      @lock_handed_off = true
      root_script("nohup /bin/sh -e #{stage}/worker </dev/null >#{stage}/worker.log 2>&1 &")
      @cutover_poll_limit = 300 if master_cutover || !cutover.empty?
      await_mirror_state!(stage, "ready")
      ready = true
      verify_mirror_acceptance!(stage, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      acknowledgement_started = true
      root_script("test -f #{stage}/ready && ln #{stage}/commit #{stage}/decision")
      await_mirror_state!(stage, "complete")
      @lock_handoff_complete = true
      log "mirror0: installed #{changed.size} files; previous bytes retained at #{stage}"
    rescue MirrorRevisionAdvanced => error
      # A newer main is retryable only after the original worker proves that
      # it restored the old state AND released its own lease.
      request_mirror_abort!(stage) if ready && !acknowledgement_started
      raise RevisionAdvanced, error.message if @lock_handoff_complete

      raise Failure, "#{error.message}; rollback or lock release unconfirmed; refusing automatic retry"
    rescue TransportUnconfirmed
      # An uncertain remote command must not be followed by another mutation.
      raise
    rescue Failure, Interrupt
      request_mirror_abort!(stage) if ready && !acknowledgement_started
      raise
    end

    def verify_mirror_acceptance!(stage, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      verify_host
      if changed.key?("/etc/doas.conf")
        # A new SSH connection must still elevate without a password. The
        # detached root worker restores the old policy if this fails.
        raise Failure, "operator elevation lost; unconfirmed transaction will roll back" unless remote("/usr/bin/doas -n /usr/bin/id -u").strip == "0"
      end
      raise Failure, "OPENBSD mirror postcondition failed; unconfirmed transaction will roll back" unless mirror_hashes(expected.keys) == expected

      verify_web_services!(web_services) unless web_services.empty?
      verify_cutover_apps!(cutover) unless cutover.empty?
      master_cutover.verify_launcher_cutover! if master_cutover
      if boot_enabled
        raise Failure, "boot service set changed unexpectedly; rolling back" unless remote("/usr/sbin/rcctl ls on").split.sort == boot_enabled
      end
      dns_paths.each { |path| verify_dns_update!(path) }
      verify_primary_topology! if changed.key?(NSD_CONFIG)
      assert_mirror_revision!
    end

    def assert_mirror_revision!
      previous = @mirror_revision_check
      @mirror_revision_check = true
      assert_revision!
    ensure
      @mirror_revision_check = previous
    end

    # A rejected acceptance check need not hold the host idle until timeout.
    # The original worker alone performs rollback and releases its lease.
    def request_mirror_abort!(stage)
      raise Failure, "unsafe mirror recovery stage" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      root_script(<<~SH)
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        test -d #{stage} && test ! -L #{stage}
        test -f #{stage}/ready && test ! -L #{stage}/ready
        test -f #{stage}/abort && test ! -L #{stage}/abort
        ln #{stage}/abort #{stage}/decision 2>/dev/null || true
        test -f #{stage}/decision && test ! -L #{stage}/decision
        test "$(cat #{stage}/decision)" = abort
      SH
      log "mirror0: abort acknowledged; waiting for verified rollback"
      await_mirror_state!(stage, "rolled-back")
      @lock_handoff_complete = true
      log "mirror0: rollback confirmed; apply lock released"
    rescue Failure, Interrupt, SystemCallError => error
      log "mirror0: rollback unconfirmed: #{error.message}; worker retains authority"
    end

    # MASTER may still serve from the predecessor checkout, with no app
    # directory at all. Stop with the old launcher, install and start with
    # the new one. On failure stop with the new launcher BEFORE restoring
    # the old bytes. The detached worker owns all directory moves.
    def master_launcher_steps(stage, before, after)
      raise Failure, "unsafe MASTER launcher stage" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z}) &&
        [before, after, @sha].all? { |hash| hash.match?(/\A[0-9a-f]{40,64}\z/) }

      live = "/home/master/app"
      staged = "/home/master/release.new"
      backup = "#{live}.pub6-#{stage.split('.').last}.old"
      failed = "#{live}.pub6-#{stage.split('.').last}.failed"
      marker = "#{stage}/master.intent"
      started = "#{stage}/master.start-intent"
      [master_launcher_preflight(stage, live, staged, backup, failed),
       master_launcher_activate(stage, live, staged, backup, marker),
       master_launcher_restore(stage, live, backup, failed, marker, before),
       master_launcher_start(started, after),
       master_launcher_stop(started, after)]
    end

    def master_launcher_preflight(stage, live, staged, backup, failed)
      <<~SH
        test ! -e '#{backup}' && test ! -L '#{backup}' || exit 1
        test ! -e '#{failed}' && test ! -L '#{failed}' || exit 1
        if test -e '#{live}' || test -L '#{live}'; then dir_id '#{live}'; else echo absent; fi > '#{stage}/master.old-id'
        dir_id '#{staged}' > '#{stage}/master.new-id'
        test "$(cat '#{staged}/REVISION')" = '#{@sha}'
        /usr/sbin/rcctl check master
      SH
    end

    def master_launcher_activate(stage, live, staged, backup, marker)
      <<~SH
        touch '#{marker}'
        /usr/sbin/rcctl stop master
        if /usr/bin/nc -z -w 1 127.0.0.1 53187; then exit 1; fi
        test "$(dir_id '#{staged}')" = "$(cat '#{stage}/master.new-id')"
        if test "$(cat '#{stage}/master.old-id')" = absent; then
          test ! -e '#{live}' && test ! -L '#{live}' || exit 1
        else
          test "$(dir_id '#{live}')" = "$(cat '#{stage}/master.old-id')"
          mv '#{live}' '#{backup}'
        fi
        mv '#{staged}' '#{live}'
      SH
    end

    def master_launcher_start(started, after)
      <<~SH
        test "$(sha256 -q '#{MASTER_LAUNCHER}')" = '#{after}'
        touch '#{started}'
        /usr/sbin/rcctl start master
        /usr/sbin/rcctl check master
      SH
    end

    def master_launcher_stop(started, after)
      <<~SH
        if test -f '#{started}'; then
          if test "$(sha256 -q '#{MASTER_LAUNCHER}')" != '#{after}'; then
            failed=1
          elif /usr/sbin/rcctl check master >/dev/null 2>&1; then
            /usr/sbin/rcctl stop master || failed=1
          fi
          if /usr/bin/nc -z -w 1 127.0.0.1 53187; then failed=1; fi
        fi
      SH
    end

    def master_launcher_restore(stage, live, backup, failed, marker, before)
      <<~SH
        restore_master() {
          if test -d '#{backup}'; then
            test "$(dir_id '#{backup}')" = "$(cat '#{stage}/master.old-id')" || return 1
            if test -e '#{live}' || test -L '#{live}'; then
              test "$(dir_id '#{live}')" = "$(cat '#{stage}/master.new-id')" || return 1
              test ! -e '#{failed}' && test ! -L '#{failed}' || return 1
              mv '#{live}' '#{failed}' || return 1
            fi
            mv '#{backup}' '#{live}' || return 1
          elif test "$(cat '#{stage}/master.old-id')" = absent; then
            if test -e '#{live}' || test -L '#{live}'; then
              test "$(dir_id '#{live}')" = "$(cat '#{stage}/master.new-id')" || return 1
              test ! -e '#{failed}' && test ! -L '#{failed}' || return 1
              mv '#{live}' '#{failed}' || return 1
            fi
          else
            test "$(dir_id '#{live}')" = "$(cat '#{stage}/master.old-id')" || return 1
          fi
          #{master_launcher_restart_master(before)}
        }
        if test -f '#{marker}'; then restore_master || failed=1; fi
      SH
    end

    # Indentation past the first line carries into the assembled function body.
    def master_launcher_restart_master(before)
      <<~SH
        test "$(sha256 -q '#{MASTER_LAUNCHER}')" = '#{before}' || return 1
          if ! /usr/sbin/rcctl check master >/dev/null 2>&1; then
            if /usr/bin/nc -z -w 1 127.0.0.1 53187; then return 1; fi
            /usr/sbin/rcctl start master || return 1
          fi
          /usr/sbin/rcctl check master
      SH
    end

    def relayd_keypair_names(bytes)
      names = bytes.scan(/^\s*tls keypair "([a-z0-9][a-z0-9.-]*[a-z0-9])"\s*$/i).flatten.uniq
      count = bytes.lines.count { |line| line.match?(/^\s*tls keypair\b/) }
      raise Failure, "unrecognized relayd keypair declaration" if names.empty? || names.size != count

      names
    end

    def relayd_certificate_checks(bytes)
      relayd_keypair_names(bytes).flat_map do |name|
        ["test -s '/etc/ssl/#{name}.crt'", "test -s '/etc/ssl/private/#{name}.key'",
         "/usr/bin/openssl x509 -in '/etc/ssl/#{name}.crt' -noout -checkend 86400"]
      end
    end

    # Never acknowledge a service change on a local rcctl result alone.
    # TLS verifies the canonical host name and chain in the off-host client.
    def verify_web_services!(services)
      # Check every configured virtual host, not only the four app apexes.
      # An app can be healthy while a city or vertical is missing TLS coverage.
      web_hostnames.each do |host|
        if services.include?("httpd")
          uri = URI("http://#{host}/")
          response = release_http(uri)
          unless response.code == "301" && response["location"] == "https://#{host}/"
            raise Failure, "httpd external redirect failed for #{host}"
          end
        end
        if services.include?("relayd")
          uri = URI("https://#{host}/up")
          response = release_http(uri)
          raise Failure, "relayd external TLS health failed for #{host}" unless response.code == "200"
        end
      rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError => error
        raise Failure, "web service health failed for #{host}: #{error.class}"
      end
      log "mirror0: #{@origin_ip ? 'direct origin web health verified; public DNS separate' : 'external web health verified'}"
    end

    def web_hostnames
      domains = StaticDns.certificates(root: @root).flat_map { |domain, sans| [domain, *sans] }
      raise Failure, "empty web host inventory" if domains.empty?

      domains.uniq.sort
    end

    def await_mirror_state!(stage, desired)
      (@cutover_poll_limit || MIRROR_STATUS_POLLS).times do
        status = root_script(<<~SH).strip
          if [ -f #{stage}/rollback-incomplete ]; then echo rollback-incomplete
          elif [ -f #{stage}/released ] && [ -f #{stage}/rolled-back ]; then echo rolled-back
          elif [ -f #{stage}/released ] && [ -f #{stage}/complete ]; then echo complete
          elif [ -f #{stage}/ready ] && [ ! -f #{stage}/decision ]; then echo ready
          else echo pending; fi
        SH
        return if status == desired
        if %w[rolled-back rollback-incomplete complete].include?(status)
          report_worker_failure(stage)
          raise Failure, "mirror transaction #{status}: #{stage}"
        end

        @sleep.call(MIRROR_POLL_GAP)
      end
      report_worker_failure(stage)
      raise Failure, "mirror transaction not confirmed: #{stage}; inspect detached worker and lock"
    end

    def report_worker_failure(stage)
      return unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      output = root_script("test -d '#{stage}' && test ! -L '#{stage}' && test -f '#{stage}/worker.log' && test ! -L '#{stage}/worker.log' && cat '#{stage}/worker.log'")
      log "mirror0: worker log: #{stage}/worker.log"
      output.each_line { |line| log "worker0: #{line.chomp}" }
    rescue Failure => error
      log "mirror0: worker log unavailable: #{error.message}"
    end
  end

  # MASTER's web face at its domain. The host steps are RailsRelease's; the
  # build is the verified native source tree and its supervised falcon
  # rehearsal, and health means the live page is this revision's page.
  class MasterWebRelease < RailsRelease
    HOME = "/home/master"
    BUNDLE = "/home/brgen/.bundle/gems" # brgen's installed bundle; see rc.d/master
    CONNECTED = ['name="master-runtime" content="preview"', 'name="master-runtime" content="connected"'].freeze

    # Only FleetRelease's detached transaction can activate a changed launcher.
    def stage_launcher_cutover!(owner:)
      with_delegated_host_lock do
        verify_host
        raise Failure, "MASTER cutover revision changed" unless pinned_revision == @sha
        lock_check = "test \"$(cat #{LOCK}/owner)\" = #{Shellwords.escape(owner)}"
        remote("doas -n /bin/sh -ec #{Shellwords.escape(lock_check)}")
        enabled_services
        transfer_and_stage!
      end
    end

    def verify_launcher_cutover!
      raise Failure, "MASTER cutover revision mismatch" unless remote("cat #{HOME}/app/REVISION").strip == @sha
      raise Failure, "MASTER cutover health failed" unless healthy?

      log "health0: #{@app.domain} #{health_claim}"
    end

    private

    def rails_app
      app = Inventory.new(root: @root).apps.find { |candidate| candidate.name == @name }
      raise Failure, "#{@name} is not the MASTER web release" unless app&.deploy_group == "master"
      raise Failure, "MASTER web has no database; --migrate does not apply" if @migrate

      app
    end

    def build
      @staged = MasterRelease.new(root: @root).stage(@work)
      MasterRelease.new(root: @root).verify(@staged, revision: @sha)
      sh!("package", "tar", "-C", @staged, "-czf", "#{@work}/release.tgz", ".")
      log "build0: native source staged and verified, release #{File.size("#{@work}/release.tgz") / 1024} KB"
    rescue ArgumentError, IOError => e
      raise Failure, "build: #{e.message}"
    end

    def boot_check
      web = File.join(@staged, "RAILS/master")
      sh!("rehearse", RbConfig.ruby, "probe.rb", "--rehearse", env: { "BUNDLE_GEMFILE" => File.join(web, "Gemfile") }, chdir: web)
      log "boot0: staged tree passes the falcon rehearsal"
    end

    def pending_migrations = [].tap { log "compat0: no database" }

    def transfer = copy("#{@work}/release.tgz", "#{@upload_dir}/master.tgz")

    def staged_root = "#{HOME}/release.new"
    def staged_app = "#{staged_root}/RAILS/master"
    def bundle_env = "BUNDLE_GEMFILE=#{staged_app}/Gemfile BUNDLE_PATH=#{BUNDLE} BUNDLE_FROZEN=true #{super}"

    # Read-only to the service user, as rc.d/master expects.
    def stage
      remote(<<~SH)
        doas sh -ec 'cd #{HOME} && rm -rf release.new && mkdir release.new
        nice -n 10 tar -xzf #{@upload_dir}/master.tgz -C release.new && rm -f #{@upload_dir}/master.tgz
        echo #{@sha} > release.new/REVISION && chown -R dev:_pub5ci release.new && find release.new -type d -exec chmod 755 {} +'
      SH
    end

    def swap_script = "doas sh -ec 'cd #{HOME} && rm -rf app.prev && mv app app.prev && mv release.new app'"
    def restore_script = "doas sh -ec 'cd #{HOME} && rm -rf app.failed && mv app app.failed && mv app.prev app'"
    def health_claim = "answers /up and serves this revision's face"

    def installed_healthy?
      expected = File.read(File.join(@staged || @root, "RAILS/master/index.html"), encoding: "UTF-8").sub(*CONNECTED)
      status, body = public_get("/")
      public_get("/up").first == 200 && status == 200 && body.to_s.dup.force_encoding("UTF-8") == expected
    end

    def healthy?
      30.times.any? do
        @sleep.call(5)
        installed_healthy?
      end
    end
  end
end
