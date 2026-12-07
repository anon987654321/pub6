# frozen_string_literal: true

require_relative "../../../MASTER/tools/rails/ci"

Master::RailsCI.refuse_production!
abort "ci0: expected Mr Damascy checkout" unless File.realpath(Dir.pwd) == File.realpath("..", __dir__)
ENV["BUNDLER_AUDIT_UPDATE"] ||= "1"

Master::RailsCI.run("mrdamascy") do
  step "rubocop", "bundle", "exec", "rubocop", "app", "config", "db/migrate", "test"
  audit = ["bundle", "exec", "bundler-audit", "check", "--config", "config/bundler-audit.yml"]
  audit << "--update" if ENV["BUNDLER_AUDIT_UPDATE"] == "1"
  step "bundler_audit", *audit
  step "brakeman", "bundle", "exec", "brakeman", "--quiet", "--no-pager", "--exit-on-warn", "--exit-on-error"
  step "test_db_prepare", "env", "RAILS_ENV=test", "bin/rails", "db:test:prepare"
  step "tests", "env", "RAILS_ENV=test", "bin/rails", "test"
  step "system_tests", "env", "RAILS_ENV=test", "PARALLEL_WORKERS=1", "bin/rails", "test:system"
end
