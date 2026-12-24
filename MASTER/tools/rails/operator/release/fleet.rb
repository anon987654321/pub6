# frozen_string_literal: true

# FleetRelease lives here rather than in release.rb so the base class and the
# two subclasses can be read on their own. Loaded by release.rb, after
# Deploy::RailsRelease is defined.

module Deploy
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

      keep_awake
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
        settled = timed_stage("comparison") { settled_apps(selected) }
        prove_before_spending!(selected - settled)
        timed_stage("preparation") { manual_fleet_preparation! }
        dns_updates = timed_stage("readiness") { fleet_readiness!(inventory) } if %w[all readiness cutover].include?(@name)
        selected = select_cutover_apps(inventory, selected)
        settled = verify_forced!(selected, settled)
        assert_revision!
        timed_stage("dns") { release_dns_updates!(dns_updates) } if %w[all cutover].include?(@name)
        timed_stage("dns-prepare") { prepare_dns_sources! } if @name == "dns-prepare"
        timed_stage("certificates") { issue_certificates! } if @name == "certificates"
        selected, completed = timed_stage("cutover") { cutover_apps!(selected) }
        timed_stage("mirror") { release_mirror! } if %w[all openbsd acme dns dns-topology].include?(@name)
        # After the mirror, so a new schedule never starts an old script.
        timed_stage("cron") { release_cron! } if @name == "all"
        completed = timed_stage("master") { launch_master_if_reviewed!(selected, completed) }
        timed_stage("apps") { release_remaining_apps!(selected, completed, settled) }
        timed_stage("acceptance") { complete_fleet_release!(completed) }
        @sha
      end
    rescue Failure => error
      @ledger&.record(tool: "fleet_release", target: @name, ok: false, after: @sha, output: error.message)
      raise
    end

    private

    CAFFEINATE = "/usr/bin/caffeinate"

    # A Mac that sleeps mid-release leaves vm23 holding the apply lock. The
    # helper ends with this process.
    def keep_awake
      return unless File.executable?(CAFFEINATE)

      Process.detach(Process.spawn(CAFFEINATE, "-i", "-w", Process.pid.to_s, in: File::NULL, out: File::NULL, err: File::NULL))
    rescue SystemCallError => error
      log "redeploy0: sleep prevention unavailable: #{error.message}"
    end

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

    # The cheap host answer first, then the suites that take minutes.
    def prove_before_spending!(apps)
      timed_stage("host") { preflight_host_gems!(apps) }
      verify_stage!(apps)
    end

    def verify_stage!(apps)
      timed_stage("verification") { verify_apps!(apps) } unless apps.empty?
    end

    # Every gem an application resolves that vm23 does not carry, in one answer
    # and before the suites run. The staged bundle check finds them one release
    # at a time, each after a full verification. vm23 neither resolves nor
    # compiles for a release, so the gap is closed from verified .gem files.
    def preflight_host_gems!(apps)
      return if apps.empty?

      gaps = apps.flat_map { |app| host_gem_gaps(app) }
      return log("host0: every production gem is installed on vm23") if gaps.empty?

      raise Failure, "vm23 lacks #{gaps.size} installed gem#{'s' unless gaps.size == 1}:\n  #{gaps.join("\n  ")}"
    end

    def host_gem_gaps(app)
      installed = installed_host_gems(app)
      production_gems(app).reject { |gem| installed.any? { |have| have == gem || have.start_with?("#{gem}-") } }
                          .map { |gem| "#{app.name}: #{gem}" }
    end

    # The registry gems the application loads in production, as name-version.
    # Git and path gems live in the tree and are not installed from a gem file;
    # bundler knows which is which, so ask it instead of reading its listing.
    PRODUCTION_REGISTRY_GEMS = <<~'RUBY_SOURCE'.freeze
      Bundler.definition.requested_specs.to_a
             .select { |spec| spec.source.is_a?(Bundler::Source::Rubygems) }
             .each { |spec| puts "#{spec.name}-#{spec.version}" }
    RUBY_SOURCE

    def production_gems(app)
      out, status = Open3.capture2e({ "BUNDLE_WITHOUT" => "development:test" }, "bundle", "exec", RbConfig.ruby, "-e",
                                    PRODUCTION_REGISTRY_GEMS, chdir: app.deploy_root)
      raise Failure, "#{app.name}: bundler could not list its gems: #{out.lines.last(3).join.strip}" unless status.success?

      out.lines.map(&:strip).grep(/\A[A-Za-z0-9_.-]+-\d[\w.]*\z/)
    end

    def installed_host_gems(app)
      out = remote("doas /bin/sh -c 'ls /home/#{app.name}/.bundle/gems/ruby/*/specifications " \
                   "/usr/local/lib/ruby/gems/*/specifications/default 2>/dev/null; true'")
      out.lines.map(&:strip).select { _1.end_with?(".gemspec") }.map { _1.delete_suffix(".gemspec") }
    end

    # What already runs this content needs no suite, build, upload or restart.
    def settled_apps(selected)
      settled = selected.select { |app| fleet_app_release(app).settled? }
      shipping = selected - settled
      log "plan0: ship #{shipping.empty? ? 'nothing' : shipping.map(&:name).join(' ')}; " \
          "unchanged #{settled.empty? ? 'none' : settled.map(&:name).join(' ')}" unless selected.empty?
      settled
    end

    def verify_forced!(selected, settled)
      forced = @name == "cutover" ? selected : forced_apps(settled)
      verify_stage!(forced)
      settled - forced
    end

    # A coordinated cutover or a new launcher restarts an app whatever its
    # content, so its suite is owed after all.
    def forced_apps(settled)
      settled.select do |app|
        (manual_fleet? && @cutover_routes&.key?(app.name)) ||
          (app.name == "master" && manual_fleet? && @startup_review&.key?(MASTER_LAUNCHER))
      end
    end

    def fleet_app_release(app)
      @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                 migrate: @migrate && app.deploy_group == "rails", revision: @sha, reuse: true, **origin_release_options)
    end

    def release_remaining_apps!(selected, completed, settled = [])
      selected.each do |app|
        assert_revision!
        release = fleet_app_release(app)
        # Health can change while others ship. Then this is a release like any
        # other, and it starts with its suite.
        verify_apps!([app]) if settled.include?(app) && !release.settled?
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
          # The commit under release is pushed and was verified as itself. A later
          # push does not change what was tested; release it and let the next run
          # carry the newer work.
          note_pinned_revision(sha, upstream)
          return sha
        end
        raise Failure, "fleet requires clean main at fresh origin/main"
      end

      sha
    end

    def note_pinned_revision(sha, upstream)
      return if @pinned_noted == upstream

      @pinned_noted = upstream
      log "redeploy0: origin/main advanced to #{upstream[0, 8]}; releasing the verified #{sha[0, 8]}"
    end

    def assert_revision!
      raise Failure, "fleet revision changed during release" unless fleet_revision == @sha
    end

    def verify_apps!(apps)
      checks = []
      checks << ["MASTER", ["-S", "rake", "verify"], "MASTER"] if apps.any? { |app| app.deploy_group == "master" }
      checks.concat(apps.map { |app| [app.name, ["bin/ci"], app.deploy_root] })
      # MASTER first: its suites read files the application builds rewrite. The
      # applications then verify together; wall time is the slowest one.
      master, applications = checks.partition { |name, _, _| name == "MASTER" }
      failures = master.filter_map { |name, args, path| verify_check(name, args, path) }
      failures.concat(verify_together(applications))
      raise Failure, failures.join("\n") unless failures.empty?
    end
    
    def verify_check(name, args, path)
      assert_revision!
      key = verification_key(name)
      if key && (proven = verified_content[key])
        log "verify0: #{name} #{@sha} PASS (content verified at #{proven[0, 12]})"
        return
      end
      log "verify0: #{name}: start"
      failure = verification_failure(name, args, path)
      verify_result_revision!(failure)
      remember_verified!(key) if key && !failure
      log(failure ? "verify0: #{name} FAIL" : "verify0: #{name} #{@sha} PASS")
      failure
    end
    
    # Git, the cache and the log stay on this thread. Threads only run the suites.
    # One advisory database serves every application, so only the first updates it.
    def verify_together(checks)
      assert_revision!
      pending = unproven_checks(checks)
      runs = pending.each_with_index.map do |(name, args, path, _key), index|
        env = index.zero? ? {} : { "BUNDLER_AUDIT_UPDATE" => "0" }
        Thread.new do
          [verification_failure(name, args, path, env:), nil]
        rescue StandardError => error
          [nil, error]
        end
      end
      results = runs.map(&:value)
      results.filter_map { |_, error| error }.first&.then { |error| raise error }
      pending.zip(results).filter_map do |(name, _args, _path, key), (failure, _)|
        verify_result_revision!(failure)
        remember_verified!(key) if key && !failure
        log(failure ? "verify0: #{name} FAIL" : "verify0: #{name} #{@sha} PASS")
        failure
      end
    end

    def unproven_checks(checks)
      checks.filter_map do |name, args, path|
        key = verification_key(name)
        if key && (proven = verified_content[key])
          log "verify0: #{name} #{@sha} PASS (content verified at #{proven[0, 12]})"
          next
        end
        log "verify0: #{name}: start"
        [name, args, path, key]
      end
    end

    # Shared checks read across applications. Reuse a PASS only for the
    # same tracked tree, check and runtime; do not guess its dependency closure.
    def verification_key(name)
      return unless @sha

      listing = git("ls-tree", "-r", @sha)
      listing = listing.lines.reject { |line| UNREAD_BY_APPLICATIONS.match?(line.split("\t", 2).last.to_s) }.join unless name == "MASTER"
      Digest::SHA256.hexdigest([name, *verification_runtime, listing].join("\n"))
    end

    # Written by the suites or kept as MASTER bookkeeping; no application step
    # reads them (bin/ci runs the app directory, the shared lints and the app
    # suites). MASTER keeps them in its own key, whose suites read the ledgers.
    UNREAD_BY_APPLICATIONS = %r{\A(?:RAILS/test/screenshots/|(?:[A-Za-z]+/)?TODO\.md\n?\z)}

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

    def verification_failure(name, args, path, env: {})
      argv = [RbConfig.ruby, *args]
      out, ok = @verification_runner.call(*argv, chdir: File.join(@root, path), env:)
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
end
