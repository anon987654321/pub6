# frozen_string_literal: true

require "fileutils"
require "json"
require "net/http"
require "open3"
require "rbconfig"
require "socket"
require "time"
require "tmpdir"
require "yaml"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../../lib/master/master_release"
require_relative "../../../lib/master/production_host"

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

    # Host state a release never replaces: hard-linked into the new release.
    PRESERVE = %w[.bundle .ruby-version log storage vendor tmp/cache public/assets].freeze
    # Shared with renew-certs and the mirror apply: one change at a time.
    LOCK = "/var/run/pub5-openbsd-apply.lock"
    # The apps load MASTER contracts at boot from here (Shared::Contracts).
    BOX_MASTER = "/home/dev/pub6"
    # One vCPU: admit only while no average shows a waiting process.
    ADMIT = { one: 1.0, five: 1.0, fifteen: 1.0 }.freeze
    ADMISSION_WAIT = 900
    SAMPLE_GAP = 30
    BANDWIDTH_KBIT = 8_000
    SSH = %w[-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=15 -o IdentitiesOnly=yes].freeze

    def initialize(root:, app:, io: $stdout, ledger: nil, runner: nil, sleeper: Kernel.method(:sleep), clock: Time.method(:now), migrate: false, revision: nil, reuse: false)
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

    # Pure: quiet means every average under its ceiling and swap not growing.
    def self.quiet?(first, second)
      ADMIT.all? { |key, ceiling| second[:load][key] < ceiling } && second[:swap] <= first[:swap]
    end

    private

    def release_in(work)
      @work = work
      build
      boot_check
      verify_host
      locked do
        admit
        @services = enabled_services
        pending = pending_migrations
        transfer
        stage
        runnable!
        migrate!(pending) if pending.any?
        swap_and_restart
      end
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
      raise Failure, "HEAD #{sha} is not origin/main" unless sha == git("rev-parse", "--verify", "origin/main")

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
      pid = Process.spawn(env, "bin/rails", "server", "-p", port.to_s, "-b", "127.0.0.1",
                          chdir: app_dir, out: "#{@work}/boot.log", err: [:child, :out], pgroup: true)
      begin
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

        log "boot0: production build answers /up, / and #{stylesheet}"
      ensure
        stop_boot_server(pid)
      end
    end

    def stop_boot_server(pid)
      Process.kill("TERM", -pid)
    rescue Errno::ESRCH
      nil # The process already exited.
    ensure
      reap_boot_server(pid)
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

    def locked
      remote("doas mkdir -m 700 #{LOCK} && echo 'pid=release #{@name} #{@sha} started=#{@clock.call.utc.iso8601}' | doas tee #{LOCK}/owner >/dev/null")
    rescue Failure => e
      raise Failure, "vm23 apply lock unavailable; another change may be running (#{LOCK}): #{e.message}"
    else
      begin
        yield
      ensure
        remote("doas rm -f #{LOCK}/owner; doas rmdir #{LOCK}")
      end
    end

    def admit
      deadline = @clock.call + ADMISSION_WAIT
      loop do
        first = sample
        @sleep.call(SAMPLE_GAP)
        second = sample
        if self.class.quiet?(first, second)
          log "admission0: load #{second[:load].values.join(' ')}, swap #{second[:swap]} KB steady"
          return
        end
        log "admission0: waiting, load #{second[:load].values.join(' ')}, swap #{first[:swap]} -> #{second[:swap]} KB"
        raise Failure, "vm23 stayed busy for #{ADMISSION_WAIT / 60} minutes; nothing changed" if @clock.call > deadline
      end
    end

    def sample
      load, swap = remote("sysctl -n vm.loadavg; swapctl -sk").lines
      { load: self.class.loads(load), swap: self.class.swap_used(swap) }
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
      backup = "/home/#{@name}/production.sqlite3.before-#{@sha[0, 12]}"
      check = remote(<<~SH)
        doas su -m #{@name} -c 'cd /home/#{@name}/app && sqlite3 storage/production.sqlite3 ".backup #{backup}" && sqlite3 #{backup} "pragma integrity_check;"'
      SH
      unless check.strip == "ok"
        remote("doas rm -rf /home/#{@name}/release.new")
        raise Failure, "the database backup failed its integrity check; live release untouched: #{check.strip[0, 200]}"
      end
      log "backup0: #{backup} integrity ok"
      out, ok = @runner.call("ssh", *ssh_args, <<~SH)
        doas su -m #{@name} -c 'cd /home/#{@name}/release.new/app && set -a && . /etc/#{@name}.env && set +a && env HOME=/home/#{@name} RAILS_ENV=production BUNDLE_WITHOUT=development:test BUNDLE_VERSION=system RUBY_YJIT_ENABLE=0 nice -n 10 /usr/local/bin/bundle exec bin/rails db:migrate:primary' 2>&1
      SH
      return log("migrate0: #{pending.size} migrations applied") if ok

      remote("doas rm -rf /home/#{@name}/release.new")
      raise Failure, "migration failed; live release untouched, database backup at #{backup}: #{out.lines.map(&:strip).reject { _1.empty? || _1.start_with?("from ") }.first(3).join(" ")[0, 300]}"
    end

    def transfer
      if remote("cat #{BOX_MASTER}/REVISION 2>/dev/null; true").strip != @sha
        copy("#{@work}/master.tgz", "/tmp/release_master.tgz")
        remote(<<~SH)
          doas sh -ec 'cd /home/dev && rm -rf pub6.new && mkdir pub6.new
          nice -n 10 tar -xzf /tmp/release_master.tgz -C pub6.new && echo #{@sha} > pub6.new/pub6/REVISION
          chown -R dev:_pub5ci pub6.new && chmod -R u=rwX,go=rX pub6.new
          if [ -d pub6 ]; then rm -rf pub6.prev; mv pub6 pub6.prev; fi
          mv pub6.new/pub6 pub6 && rmdir pub6.new && rm -f /tmp/release_master.tgz'
        SH
        log "master0: #{BOX_MASTER} at #{@sha}"
      end
      copy("#{@work}/release.tgz", "/tmp/release_#{@name}.tgz")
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
        nice -n 10 tar -xzf /tmp/release_#{@name}.tgz -C release.new && mv release.new/#{File.basename(@app.deploy_root)} release.new/app
        chown -R #{@name}:$(id -gn #{@name}) release.new && rm -f /tmp/release_#{@name}.tgz && cd app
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
      remote(swap_script)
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
      remote(restore_script)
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
      raise Failure, "#{step}: #{argv.join(' ')[0, 80]} failed:\n#{out.lines.last(15).join}" unless ok

      out
    end

    def public_get(path) = http_get(URI("https://#{@app.domain}#{path}"), {})

    def local_get(port, path)
      http_get(URI("http://127.0.0.1:#{port}#{path}"), { "Host" => @app.domain, "X-Forwarded-Proto" => "https" })
    end

    def http_get(uri, headers)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 30) do |http|
        http.get(uri.request_uri, headers)
      end
      [response.code.to_i, response.body]
    rescue StandardError
      [0, ""]
    end

    def free_port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }

    def capture(*argv, env: {}, chdir: nil)
      out, status = Open3.capture2e(env, *argv, **(chdir ? { chdir: } : {}))
      [out, status.success?]
    end

    def git(*args)
      out, ok = @runner.call("git", "-C", @root, *args, env: {}, chdir: nil)
      raise Failure, "git #{args.join(' ')}: #{out.strip}" unless ok

      out.strip
    end

    def log(line) = @io.puts(line)
  end

  # One workstation invocation, one exact revision, one application at a time.
  # The existing release owners retain their host lock and rollback authority.
  class FleetRelease < RailsRelease
    def initialize(root:, target:, state_dir:, io: $stdout, ledger: nil, migrate: false, runner: nil, release_factory: nil)
      super(root:, app: target, io:, ledger:, migrate:, runner:)
      @state_dir = state_dir
      @release_factory = release_factory || ->(app, **options) {
        (app.deploy_group == "master" ? MasterWebRelease : RailsRelease).new(**options)
      }
    end

    def run
      raise Failure, "release preparation prohibited on the production host" if Master::ProductionHost.detected?

      inventory = Inventory.new(root: @root)
      selected = case @name
                 when "all" then inventory.ordered_apps(degraded: true)
                 when "rails" then inventory.ordered_apps(group: "rails")
                 when "openbsd" then []
                 else raise Failure, "unknown fleet scope #{@name}"
                 end
      raise Failure, "empty fleet scope" if selected.empty? && @name != "openbsd"
      raise Failure, "invalid fleet inventory: #{inventory.mirror_errors.join('; ')}" unless inventory.mirror_errors.empty?

      FileUtils.mkdir_p(@state_dir, mode: 0o700)
      File.open(File.join(@state_dir, "fleet-release.lock"), File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lease|
        raise Failure, "unsafe fleet lease" unless lease.stat.file? && lease.stat.uid == Process.euid && lease.stat.nlink == 1 && (lease.stat.mode & 0o077).zero?
        raise Failure, "another fleet release is active" unless lease.flock(File::LOCK_EX | File::LOCK_NB)

        @meta = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml")).fetch("meta")
        @sha = fleet_revision
        verify_host
        verify_mirror! if %w[all openbsd].include?(@name)
        verify_apps!(selected)
        completed = []
        selected.each do |app|
          assert_revision!
          release = @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                          migrate: @migrate && app.deploy_group == "rails", revision: @sha, reuse: true)
          begin
            actual = release.run
            raise Failure, "#{app.name}: wrong release revision #{actual}" unless actual == @sha
          rescue Failure => error
            raise Failure, "#{error.message}; already released: #{completed.empty? ? 'none' : completed.join(', ')}"
          end
          completed << app.name
        end
        log "fleet0: PASS #{@sha} #{completed.join(' ')}"
        @ledger&.record(tool: "fleet_release", target: @name, ok: true, after: @sha, output: completed.join(", "))
        @sha
      end
    rescue Failure => error
      @ledger&.record(tool: "fleet_release", target: @name, ok: false, after: @sha, output: error.message)
      raise
    end

    private

    def fleet_revision
      git("fetch", "--quiet", "origin", "main")
      sha = git("rev-parse", "--verify", "HEAD")
      unless git("branch", "--show-current") == "main" &&
             git("rev-parse", "--verify", "origin/main") == sha &&
             git("status", "--porcelain=v1", "--untracked-files=all").empty?
        raise Failure, "fleet requires clean main at fresh origin/main"
      end

      sha
    end

    def assert_revision!
      raise Failure, "fleet revision changed during release" unless fleet_revision == @sha
    end

    def verify_apps!(apps)
      if apps.any? { |app| app.deploy_group == "master" }
        sh!("MASTER verification", RbConfig.ruby, "-S", "rake", "verify", chdir: File.join(@root, "MASTER"))
        assert_revision!
      end
      apps.each do |app|
        sh!("#{app.name} verification", RbConfig.ruby, "bin/ci", chdir: File.join(@root, app.deploy_root))
        assert_revision!
        log "verify0: #{app.name} #{@sha} PASS"
      end
    end

    # The mirror includes privilege and network policy. Until an independently
    # validated apply/rollback path exists, compare bytes without replacing
    # live configuration, DNSSEC material or operator state.
    def verify_mirror!
      paths = git("ls-tree", "-r", "--name-only", @sha, "--", "OPENBSD/mirror").lines.map(&:strip)
      raise Failure, "empty OPENBSD mirror" if paths.empty?
      expected = paths.to_h do |path|
        relative = path.delete_prefix("OPENBSD/mirror/")
        unless relative.match?(%r{\A(?:etc|usr/local|var/nsd)/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) &&
               (relative.split("/") & %w[. ..]).empty?
          raise Failure, "unsafe mirror path #{path}"
        end
        source = File.join(@root, path)
        raise Failure, "unsafe mirror source #{path}" unless File.file?(source) && !File.symlink?(source)

        ["/#{relative}", Digest::SHA256.file(source).hexdigest]
      end
      locked do
        # Read only the tracked paths, not the entire production filesystem.
        # All path characters were constrained above.
        script = expected.keys.map { |path| "printf '%s ' '#{path}'; if doas -n test -f '#{path}' && ! doas -n test -L '#{path}'; then doas -n sha256 -q '#{path}'; else echo missing; fi" }.join("\n")
        actual = remote(script).lines.to_h { |line| line.strip.split(" ", 2) }
        changed = expected.keys.select { |path| actual[path] != expected[path] }
        changed.each { |path| log "mirror0: BLOCKED #{path}" }
        raise Failure, "OPENBSD mirror differs at #{changed.size} paths; unattended apply not admitted" unless changed.empty?
      end
      log "mirror0: #{expected.size} tracked files match; no host configuration changed"
    end
  end

  # MASTER's web face at its domain. The host steps are RailsRelease's; the
  # build is the verified native source tree and its supervised falcon
  # rehearsal, and health means the live page is this revision's page.
  class MasterWebRelease < RailsRelease
    HOME = "/home/master"
    BUNDLE = "/home/brgen/.bundle/gems" # brgen's installed bundle; see rc.d/master
    CONNECTED = ['name="master-runtime" content="preview"', 'name="master-runtime" content="connected"'].freeze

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

    def transfer = copy("#{@work}/release.tgz", "/tmp/release_master.tgz")

    def staged_root = "#{HOME}/release.new"
    def staged_app = "#{staged_root}/RAILS/master"
    def bundle_env = "BUNDLE_GEMFILE=#{staged_app}/Gemfile BUNDLE_PATH=#{BUNDLE} BUNDLE_FROZEN=true #{super}"

    # Read-only to the service user, as rc.d/master expects.
    def stage
      remote(<<~SH)
        doas sh -ec 'cd #{HOME} && rm -rf release.new && mkdir release.new
        nice -n 10 tar -xzf /tmp/release_master.tgz -C release.new && rm -f /tmp/release_master.tgz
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
