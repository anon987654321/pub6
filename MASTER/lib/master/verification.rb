# frozen_string_literal: true

require "rbconfig"
require_relative "concurrency"
require_relative "production_host"
require_relative "convergence"

module Master
  # Run the existing product-owned checks; do not substitute MASTER's tests
  # for a product suite. Commands are fixed here, never model-proposed.
  class Verification
    PRODUCT = {
      "MASTER" => [["MASTER", %w[rake test], "Rakefile"]],
      "RAILS" => [[".", %w[ruby RAILS/test/run_all.rb], "RAILS/test/run_all.rb"]],
      "STUDIO" => [["STUDIO/repligen", %w[rake check test], "Rakefile"]],
      "BIZ" => [[".", %w[ruby BIZ/verify.rb], "BIZ/verify.rb"]]
    }.freeze
    # A repair inside one STUDIO tree runs that tree's tests. A path outside these
    # trees, or in repligen (the shared client), runs the whole suite.
    STUDIO_SCOPES = { "STUDIO/dilla/" => "dilla", "STUDIO/photo/postpro/" => "photo/postpro", "STUDIO/photo/" => "photo/selfie" }.freeze
    LOCAL = [[%w[bin/rails test], "bin/rails"], [%w[bundle exec rspec], ".rspec"],
             [%w[rake test], "Rakefile"]].freeze

    MIRROR = "OPENBSD/mirror/"
    NATIVE_CHECKS = {
      "etc/pf.conf" => %w[pfctl -n -f],
      "etc/pf.stage1.conf" => %w[pfctl -n -f],
      "etc/httpd.conf" => %w[httpd -n -f],
      "etc/relayd.conf" => %w[relayd -n -f],
      "etc/mail/smtpd.conf" => %w[smtpd -n -f],
      "etc/doas.conf" => %w[doas -C],
      "etc/ssh/sshd_config" => %w[sshd -t -f],
      "var/nsd/etc/nsd.conf" => %w[nsd-checkconf]
    }.freeze

    RAILS_ASSET_BUILD = %w[env RAILS_ENV=test RACK_ENV=test bin/rails dartsass:build].freeze

    def initialize(root:, tools:, log: Log)
      @root = root
      @tools = tools
      @log = log
    end

    def run(files)
      if ProductionHost.detected?
        @log.out("fix", "verification prohibited on production")
        return false
      end

      roots = files.map { |path| path.split("/").first }.uniq
      entries, ui_apps, unowned = verification_plan(files, roots)
      # Evaluate every independent suite even when an earlier one fails.
      results = Concurrency.map(chain_entries(entries.uniq)) do |group|
        group.map { |entry| verify(*entry) }
      end.flatten
      ui_apps.each { |directory, _, _| results << verify_system(directory) }
      native = verify_openbsd(files)
      results.concat(native)
      if results.empty?
        @log.out("fix", "no applicable test command found")
        return false
      end
      # Another product suite cannot certify an unverified host-image scope.
      results << false if roots.include?("OPENBSD") && native.empty?
      results << false unless unowned.empty?
      results.all?
    end

    private

    # Independent suites share one bounded worker pool. An app's asset build
    # stays ahead of its own test by travelling as one sequential chain item;
    # steps that belong to different products never share a chain.
    def chain_entries(entries)
      entries.filter_map do |entry|
        directory, argv, = entry
        if argv == RAILS_ASSET_BUILD
          follower = entries.find { |dir, other, _| dir == directory && other == %w[bin/rails test] }
          follower ? [entry, follower] : [entry]
        elsif argv == %w[bin/rails test] && entries.any? { |dir, other, _| dir == directory && other == RAILS_ASSET_BUILD }
          nil
        else
          [entry]
        end
      end
    end

    def verification_plan(files, roots)
      entries = roots.filter_map { |root| root == "STUDIO" ? studio_entries(files) : PRODUCT[root] }.flatten(1)
      # Product-owned runtime adapters also participate in MASTER's integration suite.
      entries += PRODUCT.fetch("MASTER") if files.any? { |path| path.start_with?("MASTER/tools/rails/operator/") || %w[BIZ/verify.rb MASTER/tools/openbsd/static_dns.rb].include?(path) }
      if roots.include?("RAILS") || files.any? { |path| path == "MASTER/data/tokens.yml" || path.start_with?("MASTER/tools/design_") }
        entries += [[".", %w[ruby MASTER/tools/design_tokens.rb --check], "MASTER/tools/design_tokens.rb"]]
      end
      apps = roots.include?("RAILS") ? rails_apps(files) : []
      # The face has its own byte-exact browser probes and no Sass pipeline.
      ui_apps = apps.reject { |directory, _, _| directory == "RAILS/master" }
                    .select { |directory, _, _| files.any? { |path| system_scope?(path, directory) } }
      entries += ui_apps.map { |directory, _, marker| [directory, RAILS_ASSET_BUILD, marker] }
      entries += apps
      local_files = files.reject do |path|
        owner = path.split("/").first
        PRODUCT.key?(owner) || owner == "OPENBSD"
      end
      local, unowned = local_entries(local_files)
      entries += local
      unowned.each { |path| @log.out("fix", "verify #{path}: no applicable test owner") }
      [entries, ui_apps, unowned]
    end

    def studio_entries(files)
      scopes = files.select { |path| path.start_with?("STUDIO/") }
                    .map { |path| STUDIO_SCOPES.find { |prefix, _| path.start_with?(prefix) }&.last }
      return PRODUCT.fetch("STUDIO") if scopes.include?(nil)

      [["STUDIO/repligen", ["env", "STUDIO_TEST_SCOPE=#{scopes.uniq.join(",")}", *%w[rake check test]], "Rakefile"]]
    end

    # Standalone repositories use the nearest recognised test owner per path.
    # Known product trees keep their explicit fixed commands. Do not execute
    # repository-defined arbitrary verification hooks.
    def local_entries(files)
      entries = []
      unowned = []
      files.each do |path|
        entry = nearest_local_owner(path)
        entry ? entries << entry : unowned << path
      end
      [entries.uniq, unowned]
    end

    def nearest_local_owner(path)
      return if path.start_with?("/") || path.split("/").include?("..")

      directory = File.dirname(path)
      loop do
        marker = LOCAL.find { |_, name| present?(directory, name) }
        return [directory, *marker] if marker
        return if directory == "."

        directory = File.dirname(directory)
      end
    end

    # Native configtest modes only; never load rules, sign, issue certificates
    # or start daemons. A missing parser is a verification gap, not success.
    def verify_openbsd(files)
      mirror = files.select { |path| path.start_with?(MIRROR) }
      unverified = files.select { |path| path.start_with?("OPENBSD/") && !path.start_with?(MIRROR) }
      results = unverified.map do |path|
        @log.out("fix", "verify #{path}: no product-specific verification command")
        false
      end
      return results if mirror.empty? && !files.include?("MASTER/tools/openbsd/static_dns.rb")

      results << verify(".", %w[ruby MASTER/tools/openbsd/static_dns.rb --check], "MASTER/tools/openbsd/static_dns.rb")
      # Mirror syntax checks are per-file processes with no shared state.
      results.concat(Concurrency.map(mirror) { |path| verify_mirror_path(path) }.flatten)
    end

    def verify_mirror_path(path)
      relative = path.delete_prefix(MIRROR)
      return verify_acme(path) if relative == "etc/acme-client.conf"

      argv = native_check(relative, path)
      unless argv
        @log.out("fix", "verify #{path}: no native configuration parser admitted; DNS checks do not verify this file")
        return [false]
      end

      return [verify(".", argv, path)] if argv.first.start_with?("nsd-check") || openbsd?

      @log.out("fix", "verify #{path}: #{argv.first} requires an off-host OpenBSD environment")
      [false]
    end

    def native_check(relative, path)
      # Parse rc.d scripts without executing their service commands.
      return ["ksh", "-n", path] if relative.match?(%r{\Aetc/rc\.d/[a-z][a-z0-9_]*\z})
      if (zone = relative[%r{\Avar/nsd/zones/master/([a-z0-9][a-z0-9.-]*)\.zone\z}i, 1])
        return ["nsd-checkzone", zone, path]
      end

      NATIVE_CHECKS[relative]&.then { |prefix| prefix + [path] }
    end

    def verify_acme(path)
      unless present?(".", path)
        @log.out("fix", "verify #{path}: missing ACME configuration")
        return [false]
      end
      unless openbsd?
        @log.out("fix", "verify #{path}: acme-client requires an off-host OpenBSD environment")
        return [false]
      end

      source = File.read(File.join(@root, path), encoding: "UTF-8")
      handles = source.scan(/^domain[ \t]+"([a-z0-9][a-z0-9.-]*)"[ \t]*\{/i).flatten
      declarations = source.scan(/^domain[ \t]+/).size
      if handles.empty? || handles.size != declarations || handles.uniq != handles
        @log.out("fix", "verify #{path}: missing, unsupported or duplicate certificate handles")
        return [false]
      end
      handles.map { |handle| verify(".", ["acme-client", "-n", "-f", path, handle], path) }
    end

    def openbsd? = RbConfig::CONFIG.fetch("host_os").start_with?("openbsd")

    def rails_apps(files)
      apps = Dir.glob("RAILS/*/bin/rails", base: @root).sort
      shared = files.any? { |path| path.start_with?("RAILS/__shared/", "RAILS/plugins/") || path.count("/") == 1 }
      apps.filter_map do |path|
        directory = File.dirname(File.dirname(path))
        next unless shared || files.any? { |file| file.start_with?("#{directory}/") }

        [directory, %w[bin/rails test], "bin/rails"]
      end
    end

    def system_scope?(path, directory)
      owned = path.start_with?("#{directory}/", "RAILS/__shared/", "RAILS/plugins/")
      owned && (Perception.rails_ui?(path) || path.include?("/test/system/"))
    end

    def verify_system(directory)
      unless ENV["MASTER_BROWSER_ISOLATED"] == "1"
        @log.out("fix", "verify #{directory}: system tests require network-isolated development host")
        return false
      end
      if Dir.glob("#{directory}/test/system/**/*_test.rb", base: @root).empty?
        @log.out("fix", "verify #{directory}: no system tests found")
        return false
      end

      argv = %w[env RAILS_ENV=test RACK_ENV=test bin/rails test:system]
      @log.out("fix", "verify #{directory}: #{argv.join(' ')} starting")
      ok = @tools.run_verification(argv, directory: directory, require_tests: true)
      @log.out("fix", "verify #{directory}: system tests #{ok ? 'PASS' : 'FAIL'}")
      ok
    end

    def present?(directory, marker)
      path = File.join(@root, directory, marker)
      File.file?(path) && File.realpath(path).start_with?("#{File.realpath(@root)}/")
    rescue SystemCallError
      false
    end

    def verify(directory, argv, marker)
      unless present?(directory, marker)
        @log.out("fix", "verify #{directory}: missing #{marker}")
        return false
      end

      target = "#{directory}: #{argv.shelljoin}"
      parent = @tools.last_test_output(target)
      @log.out("fix", "verify #{directory}: #{argv.join(' ')} starting")
      ok = @tools.run_verification(argv, directory: directory)
      delta = TestDelta.compare(parent, @tools.last_test_output(target))
      @log.out("fix", "verify #{directory}: #{ok ? 'PASS' : 'FAIL'}; #{TestDelta.line(delta)}") if delta
      ok
    end
  end
end
