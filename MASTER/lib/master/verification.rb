# frozen_string_literal: true

require "rbconfig"
require_relative "production_host"

module Master
  # Run the existing product-owned checks; do not substitute MASTER's tests
  # for a product suite. Commands are fixed here, never model-proposed.
  class Verification
    PRODUCT = {
      "MASTER" => [["MASTER", %w[rake test], "Rakefile"]],
      "RAILS" => [[".", %w[ruby RAILS/test/run_all.rb], "RAILS/test/run_all.rb"]],
      "OPENBSD" => [[".", %w[ruby OPENBSD/test/run_all.rb], "OPENBSD/test/run_all.rb"]],
      "STUDIO" => [["STUDIO/replicate", %w[rake check test], "Rakefile"]],
      "BIZ" => [[".", %w[ruby BIZ/tools/bp_verify.rb], "BIZ/tools/bp_verify.rb"]]
    }.freeze
    LOCAL = [[".", %w[rake test], "Rakefile"], [".", %w[bin/rails test], "bin/rails"],
             [".", %w[bundle exec rspec], ".rspec"]].freeze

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
      entries = roots.filter_map { |root| PRODUCT[root] }.flatten(1)
      if roots.include?("RAILS") || files.any? { |path| path == "MASTER/data/tokens.yml" || path.start_with?("MASTER/tools/design_") }
        entries += [[".", %w[ruby MASTER/tools/design_tokens.rb --check], "MASTER/tools/design_tokens.rb"]]
      end
      apps = roots.include?("RAILS") ? rails_apps(files) : []
      ui_apps = apps.select { |directory, _, _| files.any? { |path| system_scope?(path, directory) } }
      entries += ui_apps.map { |directory, _, marker| [directory, RAILS_ASSET_BUILD, marker] }
      entries += apps
      if entries.empty?
        local = LOCAL.find { |directory, _, marker| present?(directory, marker) }
        entries = [local].compact
      end
      if entries.empty?
        @log.out("fix", "no applicable test command found")
        return false
      end

      # Evaluate every independent suite even when an earlier one fails.
      results = entries.uniq.map { |entry| verify(*entry) }
      ui_apps.each { |directory, _, _| results << verify_system(directory) }
      results.concat(verify_openbsd(files))
      results.all?
    end

    private

    # Native configtest modes only; never load rules, sign, issue certificates
    # or start daemons. A missing parser is a verification gap, not success.
    def verify_openbsd(files)
      mirror = files.select { |path| path.start_with?(MIRROR) }
      return [] if mirror.empty? && !files.include?("MASTER/tools/openbsd_dns.rb")

      results = [verify(".", %w[ruby MASTER/tools/openbsd_dns.rb --check], "MASTER/tools/openbsd_dns.rb")]
      mirror.each { |path| results.concat(verify_mirror_path(path)) }
      results
    end

    def verify_mirror_path(path)
      relative = path.delete_prefix(MIRROR)
      argv = NATIVE_CHECKS[relative]&.then { |prefix| prefix + [path] }
      if (zone = relative[%r{\Avar/nsd/zones/master/([a-z0-9][a-z0-9.-]*)\.zone\z}i, 1])
        argv = ["nsd-checkzone", zone, path]
      end
      argv = acme_client_argv(relative, path, argv)
      return [] unless argv

      if argv.first.start_with?("nsd-check") || openbsd?
        [verify(".", argv, path)]
      else
        @log.out("fix", "verify #{path}: #{argv.first} requires an off-host OpenBSD environment")
        [false]
      end
    end

    # acme-client.conf is checked with the handle it names; without a handle
    # there is nothing to validate against and the gap is recorded, not passed.
    def acme_client_argv(relative, path, argv)
      return argv unless relative == "etc/acme-client.conf"

      if present?(".", path)
        handle = File.read(File.join(@root, path), encoding: "UTF-8")[/^domain\s+"([a-z0-9][a-z0-9.-]*)"/i, 1]
        return ["acme-client", "-n", "-f", path, handle] if handle
      end
      @log.out("fix", "verify #{path}: no certificate handle")
      nil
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

      @log.out("fix", "verify #{directory}: #{argv.join(' ')} starting")
      ok = @tools.run_verification(argv, directory: directory)
      @log.out("fix", "verify #{directory}: #{ok ? 'PASS' : 'FAIL'}")
      ok
    end
  end
end
