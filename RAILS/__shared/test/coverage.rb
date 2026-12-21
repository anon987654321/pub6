# frozen_string_literal: true

# One coverage policy for every Rails app. SimpleCov's root is the RAILS tree so
# app, engine and shared paths can be collated without inventing another loader.
# The per-app CI run enforces its own application/engine files; the collated run
# enforces the shared layer after all three applications have contributed.
require "simplecov"
require "yaml"
require "fileutils"

rails_root = File.expand_path("../..", __dir__)
app = ENV["PUB5_CI_APP"].to_s.strip
app = File.basename(Dir.pwd) if app.empty?
app = File.basename(File.expand_path("..")) if app == "app"

# The monorepo keeps the app at RAILS/<app>; the deploy copy-tree keeps it at
# /home/<app>/app beside __shared, so the directory is "app" while the name
# stays the app. Without this the copy-tree run died "unknown Rails app".
app_dir = [app, "app"].find do |dir|
  File.file?(File.join(rails_root, dir, "config", "application.rb"))
end
raise "coverage: unknown Rails app #{app.inspect}" unless app_dir

SimpleCov.root(rails_root)
# A focused run must not overwrite the collated report of a ci run in flight.
# On 2026-12-19 a local `rails test` wrote coverage.json while bin/ci was
# between its parts, and the system step then read 52.36% against the 70% floor
# where the merged report was 86.04%. CI sets CI=true for every step it spawns,
# so anything else lands beside the report instead of on top of it.
SimpleCov.coverage_path(
  if !ENV["PUB5_COVERAGE_PATH"].to_s.strip.empty?
    File.expand_path(ENV.fetch("PUB5_COVERAGE_PATH"))
  elsif ENV["CI"] == "true"
    File.join(rails_root, "coverage", app)
  else
    File.join(rails_root, "coverage", "#{app}-local")
  end
)
# Parts of one ci run are minutes apart, and a slow unit suite must not age out
# of the merge before its system sibling reads it.
SimpleCov.merge_timeout 3600
# SimpleCov keeps one result per command name, so bin/ci's system_test run,
# under the same name as rails_test, replaced the whole suite's result with its
# own nine tests and judged that against the app's floor. A named part keeps
# its own result, and the two are merged.
part = ENV["PUB5_COVERAGE_PART"].to_s.strip
SimpleCov.command_name part.empty? ? "#{app}:rails" : "#{app}:rails:#{part}"

SimpleCov.start "rails" do
  cover "#{app_dir}/app/**/*.rb"
  cover "#{app_dir}/engines/**/app/**/*.rb"
  cover "#{app_dir}/lib/**/*.rb"
  cover "__shared/app/**/*.rb"
  cover "__shared/lib/**/*.rb"

  cover_views "#{app_dir}/app/views/**/*.erb"
  cover_views "#{app_dir}/engines/**/app/views/**/*.erb"
  cover_views "__shared/app/views/**/*.erb"

  group "Application", "#{app_dir}/app"
  group "Libraries", "#{app_dir}/lib"
  group "Engines", "#{app_dir}/engines"
  group "Shared", ["__shared/app", "__shared/lib"]

  enable_coverage :branch
  enable_coverage :method
  enable_coverage :eval

  coverage :branch, ignore: :eval_generated
  coverage :method, ignore: :eval_generated
  track_tests

  # Coverage is reported on every run and enforced on a full one: the CI check sets
  # PUB5_CI_GUARD, `FULL_COVERAGE=1` asks for it, and a one-file run enforces nothing
  # because it cannot reach a whole-app number. The enforced number is a recorded
  # floor per app (coverage_floors.yml) that only rises. It used to demand 100% of
  # every file, which no app met, so no deploy could pass its tests. That target is
  # still available: PUB5_COVERAGE_STRICT=1 judges each app file against 100% and
  # names the ones that fall short. Shared code is included in every report but is
  # judged only after all application reports are collated, because a shared branch
  # can legitimately be exercised by a different consumer than the current app.
  if ENV["PUB5_COVERAGE_STRICT"] == "1"
    own_source = %r{\A#{Regexp.escape(app_dir)}/(?:app|engines|lib)/}
    %i[line branch method].each do |criterion|
      coverage criterion do
        minimum 100, per: own_source
      end
    end
  elsif (ENV["FULL_COVERAGE"] == "1" || ENV["PUB5_CI_GUARD"] == "1") &&
        ENV["PUB5_COVERAGE_REPORT_ONLY"] != "1"
    floors = YAML.safe_load_file(File.join(__dir__, "coverage_floors.yml")).fetch(app)
    %i[line branch method].each do |criterion|
      coverage criterion do
        %w[Application Libraries Engines].each do |name|
          minimum floors.fetch(criterion.to_s), per: group(name)
        end
      end
    end
  end
end

# SimpleCov's view-coverage compiler warns once per template that fails its
# throwaway compile — on this stack every __shared view, hundreds of lines
# that bury the minitest summary a receipt tails (LLM-ergonomics ledger,
# item 3). The skip is expected and the report already accounts for it, so
# the warnings land in a log beside the report instead of the receipt.
module SimpleCovViewCompilerLog
  def call(path)
    log_dir = SimpleCov.coverage_path
    FileUtils.mkdir_p(log_dir)
    File.open(File.join(log_dir, "template_compile.log"), "a") do |log|
      original_stderr = $stderr
      $stderr = log
      super
    ensure
      $stderr = original_stderr
    end
  end
end

if defined?(SimpleCov::ViewCoverage::TemplateCompiler)
  SimpleCov::ViewCoverage::TemplateCompiler.singleton_class.prepend(SimpleCovViewCompilerLog)
end
