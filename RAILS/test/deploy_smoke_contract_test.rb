# frozen_string_literal: true

require "minitest/autorun"

class DeploySmokeContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  OPENBSD_ROOT = File.expand_path("../../OPENBSD", __dir__)
  APPS = %w[amber brgen bsdports].freeze
  RAILS_APPS = APPS

  def test_all_deployed_apps_expose_rails_health_up_route
    APPS.each do |app|
      routes = read(File.join(ROOT, app, "config/routes.rb"))
      assert_match(%r{get\s+["']up["']}, routes, "#{app} missing /up health route")
      assert_includes routes, "rails/health#show", "#{app} should use rails health controller"
    end
  end

  def test_all_deployed_apps_have_rc_d_scripts_in_repo
    APPS.each do |app|
      script = File.join(OPENBSD_ROOT, "mirror/etc/rc.d", app)
      assert File.file?(script), "missing #{script}"
      body = File.read(script)
      assert_match(/daemon_execdir=/, body, "#{app} rc.d should set daemon_execdir")
      assert_match(/rc_cmd/, body, "#{app} rc.d should invoke rc_cmd")
    end
  end

  def test_rails_runtime_check_precompiles_assets
    shared = read(File.join(ROOT, "_assets.sh"))
    assert_includes shared, "rails_assets_precompile_as_app"
    assert_includes shared, "assets:precompile"
  end

  def test_deploy_has_no_on_host_scan_or_separate_engine_sync
    deploy = read(File.join(ROOT, "_deploy.sh"))
    runtime = read(File.join(ROOT, "_runtime_check.sh"))
    sync = read(File.join(ROOT, "_sync.sh"))
    broker = read(File.join(OPENBSD_ROOT, "mirror/usr/local/libexec/rails-sync.ksh"))
    policy = read(File.join(OPENBSD_ROOT, "mirror/etc/doas.conf"))

    assert_includes deploy, 'rails_sync_app_tree "$app_name" app'
    assert_includes deploy, 'rails_sync_app_tree "$app_name" shared'
    assert_includes deploy, "VPS_DEPLOY_CI_SHA"
    assert_includes runtime, "VPS_DEPLOY_CI_SHA"
    refute_includes runtime, "master_scan_dep"
    refute_includes runtime, "bin/check --scan-only"
    refute_includes policy, "SKIP_MASTER_SCAN"
    refute_match(/rails_sync_app_tree.*verticals/, deploy)
    refute_match(/^\s*verticals\)/, sync)
    refute_match(/^\s*verticals\)/, broker)
  end

  def test_sqlite_file_relocation_and_migrations_follow_a_verified_service_stop
    deploy = read(File.join(ROOT, "_deploy.sh"))
    stop_check = deploy.index('if pub4_rcctl check "$app_name"')
    stop = deploy.index('pub4_rcctl stop "$app_name"')
    stopped_check = deploy.index('if pub4_rcctl check "$app_name"', stop + 1)
    relocate = deploy.index('migrate_sqlite_db_to_storage_if_needed "$APP_NAME" "$APP_DIR"')
    prepare = deploy.index('db_create_migrate_as_app "$APP_NAME" "$APP_DIR"')

    refute_nil stop_check
    refute_nil stop
    refute_nil stopped_check
    refute_nil relocate
    refute_nil prepare
    assert_operator stop_check, :<, stop
    assert_operator stop, :<, stopped_check
    assert_operator stopped_check, :<, relocate
    assert_operator relocate, :<, prepare
    assert_includes deploy, "refusing database changes"
  end

  def test_production_baseline_serves_precompiled_assets
    baseline = read(File.join(ROOT, "__shared/config/environments/production_baseline.rb"))
    assert_includes baseline, "config.public_file_server.enabled = true"
    assert_includes baseline, "config.public_file_server.headers"
    assert_includes baseline, 'ENV["CDN_ASSET_HOST"]'
    assert_includes baseline, "config.asset_host"
    sample = read(File.join(ROOT, "env.sample"))
    assert_includes sample, "CDN_ASSET_HOST"
  end

  def test_brgen_solid_cache_schema_present
    cache = read(File.join(ROOT, "brgen/db/cache_schema.rb"))
    assert_includes cache, "solid_cache_entries"
    refute_includes cache, "define(version: 0)"
  end

  def test_stimulus_controllers_do_not_use_method_trailing_commas
    RAILS_APPS.each do |app|
      Dir.glob(File.join(ROOT, app, "app/javascript/controllers/**/*_controller.js")).each do |controller|
        body = read(controller)
        refute_match(/^\s{2}},\s*$/m, body, "#{controller} has a trailing comma after a class method")
        body.lines.grep(/StimulusReflex\.register|textContent|addEventListener|removeEventListener|style\.height/).each do |line|
          refute_match(/,\s*$/, line, "#{controller} has a trailing comma after a statement")
        end
      end
    end
  end

  private

  def read(path)
    File.read(path, encoding: "UTF-8")
  rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
    File.read(path).force_encoding("UTF-8").scrub
  rescue Errno::ENOENT
    flunk "missing file: #{path}"
  end
end
