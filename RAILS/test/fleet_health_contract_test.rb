# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"

class FleetHealthContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  REPO = File.expand_path("../..", __dir__)
  ACTIVE_APPS = %w[amber brgen bsdports].freeze

  def test_active_apps_expose_health_route
    ACTIVE_APPS.each do |app|
      routes = File.read(File.join(ROOT, app, "config", "routes.rb"))
      assert_match(/fleet\.rb/, routes, "#{app} must load shared fleet routes")
    end
    fleet_routes = File.read(File.join(ROOT, "__shared", "config", "routes", "fleet.rb"))
    assert_match(/get ["']health["']/, fleet_routes)
  end

  # The deploy path probes `GET /up` expecting code 200 (relayd, validated
  # against apps.yml by MASTER's deploy inventory), so every active app must
  # actually serve that path — Rails' own liveness route, not an invented shape.
  # The readiness JSON at /health (critical database, degraded when a
  # non-critical check fails, cache as a write/read round trip) lives in
  # FleetHealthController; its runtime behavior needs Rails and stays an
  # app-CI acceptance, not asserted here.
  def test_the_relayd_probe_path_is_the_route_every_app_serves
    probe = File.read(File.join(REPO, "MASTER", "lib", "master", "deploy_inventory.rb"))
    assert_match(%r{check http "/up".*code 200}, probe)

    ACTIVE_APPS.each do |app|
      routes = File.read(File.join(ROOT, app, "config", "routes.rb"))
      assert_match(%r{get ["']up["'].*rails/health\#show}, routes,
                   "#{app} must serve the probed /up through Rails' health controller")
    end
  end

  def test_shared_security_initializers_present
    %w[security_headers.rb content_security_policy.rb].each do |name|
      path = File.join(ROOT, "__shared", "config", "initializers", name)
      assert File.file?(path), "missing #{name}"
      refute_includes File.read(path), "# Rails.application.configure do\n#", "#{name} should be active"
    end
  end

  def test_shared_security_policy_loads_through_the_installed_path_gem
    initializer = File.read(File.join(ROOT, "__shared", "config", "initializers", "security_headers.rb"))
    gemspec = File.read(File.join(ROOT, "__shared", "rails-shared.gemspec"))
    gemfile = File.read(File.join(ROOT, "brgen", "Gemfile"))
    helper = File.read(File.join(REPO, "OPENBSD", "mirror", "usr", "local", "libexec", "rails-sync.ksh"))
    shared_lib = File.join(ROOT, "__shared", "lib")
    feature = File.join(shared_lib, "shared/cross_origin_resource_policy.rb")

    assert_includes initializer, 'require "shared/cross_origin_resource_policy"'
    refute_includes initializer, 'require_relative "../../lib/shared/cross_origin_resource_policy"'
    assert_includes gemspec, 'spec.require_paths = ["lib"]'
    assert_includes gemfile, 'gem "rails-shared", path: "../__shared"'
    assert_includes helper, '"$app_home/__shared"'
    assert File.file?(feature), "shared feature must ship under the gem's lib path"

    stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, "-I", shared_lib, "-e",
      'require "shared/cross_origin_resource_policy"; abort unless defined?(Shared::CrossOriginResourcePolicy)'
    )
    assert status.success?, "shared gem feature failed to load: #{stdout}#{stderr}"
  end

  def test_production_baseline_excludes_health_from_host_auth
    baseline = File.read(File.join(ROOT, "__shared", "config", "environments", "production_baseline.rb"))
    assert_match(%r{/health}, baseline)
    assert_match(/force_ssl = false/, baseline)
  end
end
