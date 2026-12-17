# frozen_string_literal: true

require "base64"
require "fileutils"
require "json"
require "net/http"
require "openssl"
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
    # Never storage: SQLite keeps its journal beside the path it opened, so a
    # second hard-linked path has a second journal, and a stale one replayed
    # over the shared file damaged Brgen's database on 2026-12-17.
    PRESERVE = %w[.bundle .ruby-version log vendor tmp/cache public/assets].freeze
    # Shared with renew-certs and the mirror apply: one change at a time.
    LOCK = "/var/run/pub6-apply.lock"
    # The apps load MASTER contracts at boot from here (Shared::Contracts).
    BOX_MASTER = "/home/dev/pub6"
    # One vCPU: admit only while no average shows a waiting process.
    ADMIT = { one: 1.0, five: 1.0, fifteen: 1.0 }.freeze
    ADMISSION_WAIT = 900
    SAMPLE_GAP = 30
    IDLE_WINDOW = 10
    IDLE_ENOUGH = 60
    BURST_LOAD = 3.0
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

    # A catalogue is data, not a new release. Reuse identity, admission and
    # the apply lease; never install gems, migrate, restart or fetch feeds here.
    def refresh_affiliate_catalogue!(path)
      raise Failure, "production host: catalogue preparation prohibited" if Master::ProductionHost.detected?
      raise Failure, "unsupported catalogue app" unless %w[brgen amber].include?(@name)
      raise Failure, "invalid catalogue file" unless File.file?(path) && File.size(path).between?(1, 4 * 1024 * 1024)

      @app = rails_app
      @meta = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml")).fetch("meta")
      @sha = pinned_revision
      verify_host
      locked do
        revision = remote("cat /home/#{@name}/app/REVISION").strip
        raise Failure, "unverified installed app revision" unless revision.match?(/\A[0-9a-f]{40}\z/)
        log "catalogue0: #{@name} installed revision #{revision}"
        deliver_affiliate_catalogue!(path)
      end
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
        { name: @name, domain: @app.domain, port: @app.port, previous:, services: @services }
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

    def deliver_affiliate_catalogue!(path)
      directory = "/tmp/pub6-affiliate-#{SecureRandom.hex(16)}"
      remote("umask 077; mkdir -m 700 #{directory}")
      copy(path, "#{directory}/snapshot.json")
      admit
      output = remote(affiliate_load_command(directory))
      receipt = output.lines.map(&:strip).grep(/\Acatalogue0: PASS products: \d+ vouchers: \d+\z/)
      raise Failure, "catalogue load receipt missing or ambiguous" unless receipt.one?

      log receipt.first
      receipt.first
    end

    def affiliate_load_command(directory)
      app = @name
      load = "cd /home/#{app}/app && set -a && . /etc/#{app}.env && set +a && " \
             "export HOME=/home/#{app} RAILS_ENV=production PUB6_ROOT=#{BOX_MASTER} " \
             "BUNDLE_WITHOUT=development:test BUNDLE_VERSION=system RUBY_YJIT_ENABLE=0 AFFILIATE_SNAPSHOT=- && " \
             "exec nice -n 10 /usr/local/bin/bundle exec bin/rails affiliate:catalog:load"
      <<~SH
        set -eu
        trap 'rm -f #{directory}/snapshot.json; rmdir #{directory}' EXIT
        test -f #{directory}/snapshot.json && test ! -L #{directory}/snapshot.json
        doas -n su -m #{app} -c #{Shellwords.escape(load)} < #{directory}/snapshot.json
      SH
    end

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

      dirty = git("status", "--porcelain=v1", "--", @app.deploy_root, "RAILS/__shared", "MASTER", *trym_sources)
      raise Failure, "uncommitted changes in the release scope:\n#{dirty}" unless dirty.empty?

      sha
    end

    def trym_sources
      return [] unless @app.name == "brgen"

      %w[trym/trym.html data/dilla.json].map { |path| "STUDIO/dilla/#{path}" }
    end

    def package_trym!(out)
      return if trym_sources.empty?

      root = File.join(app_dir, "trym_public")
      trym_sources.each do |path|
        destination = File.join(root, path.delete_prefix("STUDIO/dilla/"))
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.cp(File.join(out, path), destination)
      end
    end

    def build
      out = "#{@work}/export"
      FileUtils.mkdir_p(out)
      # Written to files: a pipeline reports only its last command, so a failed
      # git archive would pass as an empty or short release.
      sh!("export", "git", "-C", @root, "archive", "-o", "#{@work}/export.tar", @sha, @app.deploy_root, "RAILS/__shared", *trym_sources)
      sh!("export", "tar", "-xf", "#{@work}/export.tar", "-C", out)
      package_trym!(out)
      env = build_env
      sh!("sass", "bin/rails", "dartsass:build", env:, chdir: app_dir)
      sh!("precompile", "bin/rails", "assets:precompile", env:, chdir: app_dir)
      manifest = JSON.parse(File.read(File.join(app_dir, "public/assets/.manifest.json")))
      raise Failure, "build: application.css missing from the asset manifest" unless manifest.key?("application.css")

      File.write(File.join(app_dir, "REVISION"), "#{@sha}\n")
      sh!("package", "tar", "-C", File.dirname(app_dir), "-czf", "#{@work}/release.tgz", File.basename(app_dir), "__shared")
      sh!("package", "git", "-C", @root, "archive", "--prefix=pub6/", "-o", "#{@work}/master.tgz", @sha, "MASTER")
      log "build0: #{manifest.size} assets, release #{File.size("#{@work}/release.tgz") / 1_048_576} MB"
    end

    # The build answers in production mode here before vm23 ever runs it.
    def boot_check
      # Rails lets DATABASE_URL override database.yml, and this loads a schema.
      inherited = ENV.keys.grep(/(?:\A|_)DATABASE_URL\z/).to_h { |key| [key, nil] }
      env = build_env.merge(inherited, "DISABLE_DATABASE_ENVIRONMENT_CHECK" => "1")
      sh!("boot", "bin/rails", "db:schema:load", env:, chdir: app_dir)
      # An empty schema lacks rows an app refuses to serve without (Brgen's
      # cities); the app owns them in db/boot_fixtures.rb, as production does.
      sh!("boot", "bin/rails", "runner", "db/boot_fixtures.rb", env:, chdir: app_dir) if File.file?(File.join(app_dir, "db/boot_fixtures.rb"))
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

        status, _, location = local_get(port, "/", host: host)
        raise Failure, "boot: #{host} answered #{status}" unless status == 200 || own_redirect?(status, location, [@app.domain, *@cutover_hosts])
      end
      unless trym_sources.empty?
        host = "playlist.brgen.no"
        status, page = local_get(port, "/studio/machine", host:)
        raise Failure, "boot: TRYM is missing from Radio" unless status == 200 && page.include?("TRYM3000")
        raise Failure, "boot: TRYM sounds unavailable" unless local_get(port, "/data/dilla.json", host:).first == 200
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
        idle = idle_share if second[:swap] <= first[:swap] && second[:load].values.max < BURST_LOAD
        if idle && idle >= IDLE_ENOUGH
          log "admission0: load #{second[:load].values.join(' ')} comes from short bursts; processor #{idle}% idle, swap steady"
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

    # Load counts everything that starts at once, and five cron jobs share one
    # minute on this single processor. What is idle is the better witness.
    # An unreadable answer is no evidence, so the wait continues.
    def idle_share
      fields = admission_read("vmstat -w #{IDLE_WINDOW} -c 2").lines.last.to_s.split
      fields.size >= 17 && fields.last.match?(/\A\d{1,3}\z/) ? Integer(fields.last, 10) : nil
    rescue Failure
      nil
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
        # One command per line: sh -e ignores a failure before the last &&.
        remote(<<~SH)
          doas sh -ec 'cd /home/dev
          rm -rf pub6.new
          mkdir pub6.new
          nice -n 10 tar -xzf #{@upload_dir}/master.tgz -C pub6.new
          echo #{@sha} > pub6.new/pub6/REVISION
          chown -R dev:_pub5ci pub6.new
          chmod -R u=rwX,go=rX pub6.new
          if [ -d pub6 ]; then rm -rf pub6.prev; mv pub6 pub6.prev; fi
          mv pub6.new/pub6 pub6
          rmdir pub6.new
          rm -f #{@upload_dir}/master.tgz'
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
    # Storage is one directory: the staged release reaches the live one through
    # a symlink, and the swap moves the directory itself.
    def stage
      remote(<<~SH)
        doas sh -ec 'cd /home/#{@name}
        rm -rf release.new
        mkdir release.new
        nice -n 10 tar -xzf #{@upload_dir}/app.tgz -C release.new
        mv release.new/#{File.basename(@app.deploy_root)} release.new/app
        chown -R #{@name}:$(id -gn #{@name}) release.new
        rm -f #{@upload_dir}/app.tgz
        cd app
        for p in #{PRESERVE.join(' ')}; do if [ -e "$p" ]; then pax -rw -l -k -pe "$p" ../release.new/app/; fi; done
        rm -rf ../release.new/app/storage
        ln -s /home/#{@name}/app/storage ../release.new/app/storage'
      SH
    end

    # As the service will: resolve the installed bundle and find the server.
    # A gem built for another platform, a version vm23 lacks or a missing
    # launcher stops here, before the live release is touched.
    def runnable!
      out, ok = @runner.call("ssh", *ssh_args, <<~SH)
        doas su -m #{@name} -c 'cd #{staged_app} && export HOME=/home/#{@name} RAILS_ENV=production #{bundle_env} && nice -n 10 /usr/local/bin/bundle check && nice -n 10 /usr/local/bin/bundle exec sh -c "command -v falcon"' 2>&1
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
        doas sh -ec 'cd /home/#{@name} && rm -rf app.prev __shared.prev && mv app app.prev && mv release.new/app app &&
        rm app/storage && mv app.prev/storage app/storage &&
        mv __shared __shared.prev && mv release.new/__shared __shared && rmdir release.new'
      SH
    end

    def restore_script
      "doas sh -ec 'cd /home/#{@name} && rm -rf app.failed __shared.failed && mv app app.failed && mv app.prev app && mv app.failed/storage app/storage && mv __shared __shared.failed && mv __shared.prev __shared'"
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
      [response.code.to_i, response.body, response["Location"]]
    rescue StandardError
      [0, "", nil]
    end

    # A host that is not a page of its own (mail.brgen.no) may send a browser,
    # permanently and over HTTPS, to one of this app's own hosts.
    def own_redirect?(status, location, hosts)
      target = URI(location.to_s)
      [301, 308].include?(status) && target.scheme == "https" && hosts.include?(target.host)
    rescue URI::InvalidURIError
      false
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
      raise Failure, "unknown fleet scope #{@name}" unless ["all", "rails", *Inventory::HOST_TARGETS].include?(@name)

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
                 when *Inventory::HOST_TARGETS then []
                 else raise Failure, "unknown fleet scope #{@name}"
                 end
      raise Failure, "empty fleet scope" if selected.empty? && !Inventory::HOST_TARGETS.include?(@name)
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
        key = verification_key(name)
        if key && (proven = verified_content[key])
          log "verify0: #{name} #{@sha} PASS (content verified at #{proven[0, 12]})"
          next
        end
        log "verify0: #{name}: start"
        failure = verification_failure(name, args, path)
        verify_result_revision!(failure)
        remember_verified!(key) if key && !failure
        log(failure ? "verify0: #{name} FAIL" : "verify0: #{name} #{@sha} PASS")
        failure
      end
      raise Failure, failures.join("\n") unless failures.empty?
    end

    # Shared checks read across applications. Reuse a PASS only for the
    # same tracked tree, check and runtime; do not guess its dependency closure.
    def verification_key(name)
      return unless @sha

      listing = git("ls-tree", "-r", @sha)
      Digest::SHA256.hexdigest([name, *verification_runtime, listing].join("\n"))
    end

    def verification_runtime
      [RUBY_DESCRIPTION, RbConfig.ruby, OpenSSL::VERSION, OpenSSL::OPENSSL_LIBRARY_VERSION]
    end

    def verify_cache_path = File.join(@state_dir, "verified.json")

    def verified_content
      @verified_content ||= begin
        cache = JSON.parse(File.read(verify_cache_path))
        cache.is_a?(Hash) && cache.all? { |key, sha| key.match?(/\A\h{64}\z/) && sha.to_s.match?(/\A\h{40}\z/) } ? cache : {}
      rescue Errno::ENOENT, JSON::ParserError
        {}
      end
    end

    def remember_verified!(key)
      require "tempfile"
      verified_content.delete(key)
      verified_content[key] = @sha
      kept = verified_content.to_a.last(64).to_h
      FileUtils.mkdir_p(@state_dir, mode: 0o700)
      Tempfile.create(["verified-", ".json"], @state_dir) do |file|
        file.write(JSON.generate(kept) + "\n")
        file.flush
        File.rename(file.path, verify_cache_path)
      end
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
        doas sh -ec 'cd #{HOME}
        rm -rf release.new
        mkdir release.new
        nice -n 10 tar -xzf #{@upload_dir}/master.tgz -C release.new
        rm -f #{@upload_dir}/master.tgz
        echo #{@sha} > release.new/REVISION
        chown -R dev:_pub5ci release.new
        find release.new -type d -exec chmod 755 {} +'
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
  end
end

require_relative "release/dns"
require_relative "release/readiness"
require_relative "release/cutover"
require_relative "release/certificates"
require_relative "release/mirror"
