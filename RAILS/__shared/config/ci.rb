# frozen_string_literal: true

require "rbconfig"
require_relative "test_scope"
require_relative "../../../MASTER/tools/rails/ci"

Master::RailsCI.refuse_production!

ENV["BUNDLER_AUDIT_UPDATE"] ||= "1"
ENV["NPM_CONFIG_CACHE"] ||= File.expand_path("~/.npm")
monorepo_rails = File.expand_path("../..", __dir__)
master_rails_tools = File.expand_path("../MASTER/tools/rails", monorepo_rails)
app = File.basename(Dir.pwd)
abort "ci0: unsupported shared app: #{app}" unless %w[brgen amber bsdports].include?(app) &&
  File.realpath(Dir.pwd) == File.realpath(File.join(monorepo_rails, app))

Master::RailsCI.run(app) do
  step "setup", "bin/setup", "--skip-server" if File.file?("bin/setup")
  step "css_build", RbConfig.ruby, File.join(master_rails_tools, "build_all_css.rb"), "--app", app
  master_tools_root = File.expand_path("..", master_rails_tools)
  tool_roots = [master_tools_root, File.join(master_rails_tools, "operator")]
  %w[
    rhythm_lint
    fallback_drift_lint
    empty_state_lint
    adhoc_empty_lint
    chrome_i18n_lint
    dialect_token_drift_check
  ].each do |lint|
    script = tool_roots.map { |root| File.join(root, "#{lint}.rb") }.find { |candidate| File.file?(candidate) }
    step lint, RbConfig.ruby, script || File.join(master_tools_root, "#{lint}.rb")
  end
  step "importmap_audit", "bundle", "exec", RbConfig.ruby, "-e",
       'require "./config/environment"; require "importmap/commands"; Importmap::Commands.start(%w[audit])'
  dirs = %w[app lib config db/migrate test engines].select { |dir| File.directory?(dir) }
  step "rubocop", "bundle", "exec", "rubocop", *dirs
  audit = ["bundle", "exec", "bundler-audit", "check", "--config", File.join(__dir__, "bundler-audit.yml")]
  audit << "--update" if ENV["BUNDLER_AUDIT_UPDATE"] == "1"
  step "bundler_audit", *audit
  step "brakeman", "bundle", "exec", "brakeman", "--quiet", "--no-pager", "--exit-on-warn", "--exit-on-error"
  step "test_db_prepare", "env", "RAILS_ENV=test", "bin/rails", "db:test:prepare"
  unit_ok = if app == "brgen" && Dir.glob("engines/**/test/**/*_test.rb").any?
              step "rails_test", "env", "RAILS_ENV=test", "FULL_COVERAGE=1",
                   "DEFAULT_TEST=#{Pub5TestScope::GLOB}", "DEFAULT_TEST_EXCLUDE=#{Pub5TestScope::EXCLUDE}", "bin/rails", "test"
            else
              step "rails_test", "env", "RAILS_ENV=test", "bin/rails", "test"
            end
  # A red unit step already decides the run; judging the system part's partial
  # coverage against the app floor would add a second verdict that points at
  # coverage instead of the failure.
  coverage = ["PUB5_COVERAGE_PART=system", "FULL_COVERAGE=1"]
  coverage << "PUB5_COVERAGE_REPORT_ONLY=1" unless unit_ok
  step "system_test", "env", "RAILS_ENV=test", "PARALLEL_WORKERS=1", *coverage, "bin/rails", "test:system"
  # Clean the test database after seed validation, only if replant succeeds.
  step "seeds", "env RAILS_ENV=test bin/rake db:seed:replant && env RAILS_ENV=test bin/rake db:truncate_all"
end
