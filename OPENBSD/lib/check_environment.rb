# frozen_string_literal: true

require_relative "environment"
require_relative "ruby_runner"

module Deploy
  module CheckEnvironment
    Check = Struct.new(:name, :path, :args, :needs, :optional, keyword_init: true) do
      def initialize(name:, path:, args: [], needs: [], optional: false)
        super
      end
    end

    # The deploy-time integrity sequence, in order. Each instrument owns its
    # executable entrypoint; do not restore the retired pub5 runner.
    #
    # `needs` names only what skip_reason consults: :vps, :bundle and :browser.
    # Every check here needs the repo, so saying so decided nothing.
    INTEGRITY_CHECKS = [
      Check.new(name: "deploy_identity", path: "OPENBSD/checks/verify_deploy_identity.rb"),
      Check.new(name: "production", path: "MASTER/checks/lib/production.rb"),
      Check.new(name: "phantom_fk", path: "MASTER/checks/lib/source/phantom_foreign_keys.rb"),
      Check.new(name: "frontend", path: "MASTER/checks/lib/source/frontend_production.rb"),
      Check.new(name: "relayd_smoke", path: "OPENBSD/checks/deploy_smoke_check.rb"),
      Check.new(name: "domain_align", path: "OPENBSD/checks/domain_alignment.rb"),
      Check.new(name: "crawl_inventory", path: "MASTER/tools/rails/crawl_probe.rb"),
      Check.new(name: "schema_migration", path: "OPENBSD/checks/schema_migration.rb"),
      Check.new(name: "asset_freshness", path: "MASTER/checks/lib/source/generated_asset.rb"),
      Check.new(name: "human_walkthrough", path: "MASTER/checks/lib/live/human_walkthrough.rb"),
      Check.new(name: "vps_health", path: "OPENBSD/checks/health_check.rb", args: ["--core"], needs: %i[vps]),
    ].freeze

    module_function

    def skip_reason(check, on_vps: Deploy::Environment.on_vps?)
      needs = Array(check.needs)
      if needs.include?(:vps) && !on_vps
        return "not on VPS"
      end

      if needs.include?(:bundle) && Deploy::RubyRunner.runtime_check_skipped?
        return Deploy::RubyRunner.runtime_skip_reason || "bundle runtime unavailable"
      end
      if needs.include?(:browser) && ENV["PROBE_REQUIRE_BROWSER"] != "1" && ENV["MASTER_CI_BROWSER"] != "1"
        return "browser probe optional"
      end

      nil
    end

    def post_pull_warning
      return unless Deploy::Environment.on_vps?

      <<~WARN
        integrity: note - source updated in /home/dev/pub5; deployed /home/<app>/app trees are unchanged.
        integrity: note - run: zsh OPENBSD/bin/vps-deploy <app>  (serial, one app at a time)
        integrity: note - run repository integrity checks on the workstation, never on the production host
      WARN
    end
  end
end
