# frozen_string_literal: true

require "rbconfig"
require "yaml"
require_relative "../support/check_result"
require_relative "../../lib/master/process_runner"
require_relative "../../lib/master/production_host"

module Deploy
  # Production source contracts. Deployment identity, ingress and live
  # walkthroughs have their own instruments in the integrity chain.
  class ProductionCheck
    ROOT = File.expand_path("../../..", __dir__)
    CONTRACTS = %w[
      rails_stack_contract_test.rb
      ci_contract_test.rb
      app_config_contract_test.rb
      tracked_secrets_test.rb
    ].freeze

    def self.run(root: ROOT, runner: Master::ProcessRunner)
      new(root:, runner:).run
    end

    def initialize(root:, runner:)
      @root = root
      @runner = runner
    end

    def run
      result = CheckResult.new
      apps = YAML.safe_load_file(File.join(@root, "RAILS/apps.yml")).fetch("apps")
      return result.incomplete!("production: no applications declared") if apps.empty?

      require_file(result, "RAILS/env.sample")
      apps.each do |name, spec|
        next if spec["deployed"] == false

        check_app(result, name, spec)
      end
      CONTRACTS.each { |name| contract(result, name) }
      result
    rescue KeyError, Psych::Exception, SystemCallError => error
      CheckResult.from_error(error, check: "production")
    end

    private

    def require_file(result, relative)
      result.checked!
      path = File.join(@root, relative)
      return path if File.file?(path)

      result.fail("missing #{relative}")
      nil
    end

    def active_source(path)
      File.readlines(path, encoding: "UTF-8").reject { |line| line.lstrip.start_with?("#") }.join
    end

    def check_app(result, name, spec)
      relative = spec.fetch("deploy_root")
      unless relative == "RAILS/#{name}" && name.match?(/\A[a-z][a-z0-9_]*\z/)
        return result.fail("#{name}: invalid Rails deploy root #{relative.inspect}")
      end

      gemfile = require_file(result, "#{relative}/Gemfile")
      require_file(result, "#{relative}/config/routes.rb")
      ci = require_file(result, "#{relative}/bin/ci")
      result.fail("#{name}: bin/ci is not executable") if ci && !File.executable?(ci)
      require_file(result, spec.fetch("deploy_script"))

      if name == "master"
        # The API-only face owns production config in application.rb and
        # verifies ingress in its integration tests. A missing bundle cannot
        # certify the candidate, but does not prevent source inspection.
        require_file(result, "#{relative}/config/application.rb")
        result.incomplete!("master: candidate Gemfile.lock absent") unless File.file?(File.join(@root, relative, "Gemfile.lock"))
        return
      end

      require_file(result, "#{relative}/Gemfile.lock")
      config = require_file(result, "#{relative}/config/environments/production.rb")
      return unless config && gemfile

      text = active_source(config)
      if text.include?("production_baseline")
        baseline = require_file(result, "RAILS/__shared/config/environments/production_baseline.rb")
        text += active_source(baseline) if baseline
      end
      check_tls(result, name, text)
      check_queue(result, name, text) if active_source(gemfile).include?('gem "pub5-shared"')
    end

    def check_tls(result, name, text)
      result.checked!
      result.fail("#{name}: relayd TLS requires assume_ssl") unless text.match?(/\bconfig\.assume_ssl\s*=\s*true\b/)
      result.fail("#{name}: Rails must not duplicate relayd TLS") if text.match?(/\bconfig\.force_ssl\s*=\s*true\b/)
      result.fail("#{name}: active example.com placeholder") if text.include?("example.com")
      %w[/up /health].each do |route|
        result.fail("#{name}: missing health host exclusion #{route}") unless text.include?("config.host_authorization") && text.include?(route)
      end
    end

    def check_queue(result, name, text)
      result.checked!
      result.fail("#{name}: missing Solid Cache") unless text.match?(/\bconfig\.cache_store\s*=\s*:solid_cache_store\b/)
      result.fail("#{name}: missing Solid Queue") unless text.match?(/\bconfig\.active_job\.queue_adapter\s*=\s*:solid_queue\b/)

      web = require_file(result, "OPENBSD/mirror/etc/rc.d/#{name}")
      jobs = require_file(result, "OPENBSD/mirror/etc/rc.d/#{name}_jobs")
      result.fail("#{name}: Puma queue setting under Falcon") if web && active_source(web).match?(/SOLID_QUEUE_IN_PUMA\s*=/)
      result.fail("#{name}: worker does not start Solid Queue") if jobs && !active_source(jobs).include?("solid_queue:start")
    end

    def contract(result, name)
      script = require_file(result, "RAILS/test/#{name}")
      return unless script

      output, status = @runner.capture([RbConfig.ruby, script], cwd: @root, timeout: 300)
      result.fail("#{name}: exit #{status}\n#{output}") unless status.zero?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "production check: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::ProductionCheck.run
  exit({ passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(result.render("production: source contracts passed")))
end
