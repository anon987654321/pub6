# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "yaml"

class CoveragePolicyTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  APPS = %w[amber brgen bsdports].freeze

  def test_every_rails_app_starts_coverage_before_application_boot
    APPS.each do |app|
      source = File.read(File.join(ROOT, app, "test/test_helper.rb"))
      coverage = source.index('require_relative "../../__shared/test/coverage"')
      boot = source.index('require_relative "../config/environment"')
      refute_nil coverage, "#{app}: test helper does not load the coverage policy"
      refute_nil boot, "#{app}: test helper no longer boots Rails"
      assert_operator coverage, :<, boot, "#{app}: coverage starts after Rails boot"
    end
  end

  def test_every_app_coverage_scope_points_at_the_real_app_tree
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))

    APPS.each do |app|
      assert_includes source, 'cover "#{app_dir}/app/**/*.rb"',
                      "#{app}: coverage scope must resolve to RAILS/#{app}/app, not RAILS/app"
    end
  end

  def test_coverage_policy_includes_app_engines_and_shared_code
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))
    assert_includes source, 'cover "#{app_dir}/engines/**/app/**/*.rb"'
    assert_includes source, 'cover "__shared/app/**/*.rb"'
    assert_includes source, 'cover "__shared/lib/**/*.rb"'
    assert_includes source, 'cover_views "#{app_dir}/app/views/**/*.erb"'
    assert_includes source, 'cover_views "#{app_dir}/engines/**/app/views/**/*.erb"'
    assert_includes source, 'cover_views "__shared/app/views/**/*.erb"'
  end

  def test_coverage_policy_has_explicit_application_groups
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))
    %w[Application Libraries Engines Shared].each do |group|
      assert_includes source, %Q[group "#{group}"],
                      "missing SimpleCov group #{group.inspect}"
    end
  end

  def test_all_rails_apps_pin_the_same_simplecov_major_minor_line
    versions = APPS.map do |app|
      gemfile = File.read(File.join(ROOT, app, "Gemfile"))
      lockfile = File.read(File.join(ROOT, app, "Gemfile.lock"))

      assert_includes gemfile, 'gem "simplecov", "~> 1.2", require: false'
      assert_includes lockfile, "simplecov (~> 1.2)"
      lockfile[/^    simplecov \(([^)]+)\)$/, 1] or
        flunk("#{app}: Gemfile.lock does not resolve simplecov")
    end

    assert_equal 1, versions.uniq.size,
                 "apps resolve different simplecov versions: #{versions.inspect}"
    assert versions.first.start_with?("1."),
           "simplecov must stay on the 1.x line, got #{versions.first}"
  end

  def test_coverage_policy_tracks_runtime_dimensions
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))
    assert_includes source, "enable_coverage :branch"
    assert_includes source, "enable_coverage :method"
    assert_includes source, "enable_coverage :eval"
    assert_includes source, "track_tests"
  end
  # The enforced number is a recorded floor per app. Without an entry the check would
  # raise at load for that app, and a floor outside 1..100 would pass nothing or
  # everything.
  def test_every_app_has_a_recorded_coverage_floor_for_each_criterion
    floors = YAML.safe_load_file(File.join(ROOT, "__shared/test/coverage_floors.yml"))

    APPS.each do |app|
      %w[line branch method].each do |criterion|
        value = floors.dig(app, criterion)
        assert_kind_of Numeric, value, "#{app}: no #{criterion} floor in coverage_floors.yml"
        assert_operator value, :>, 0, "#{app}: #{criterion} floor must be above zero"
        assert_operator value, :<=, 100, "#{app}: #{criterion} floor is a percentage"
      end
    end
  end

  # One-file runs cannot reach a whole-app number, so the minimum applies to full
  # runs only; strict mode keeps the 100%-per-file target reachable on request.
  def test_the_minimum_applies_to_full_runs_and_strict_mode_keeps_the_old_target
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))
    assert_includes source, 'ENV["PUB5_COVERAGE_STRICT"] == "1"'
    assert_includes source, 'ENV["FULL_COVERAGE"] == "1" || ENV["PUB5_CI_GUARD"] == "1"'
    assert_includes source, "minimum 100, per: own_source"
  end

  def test_full_run_floors_judge_only_the_apps_own_groups
    source = File.read(File.join(ROOT, "__shared/test/coverage.rb"))

    assert_includes source, '%w[Application Libraries Engines].each do |name|'
    assert_includes source, "minimum floors.fetch(criterion.to_s), per: group(name)"
  end
end
