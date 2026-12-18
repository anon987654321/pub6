# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require "open3"
require_relative "helper"
require_relative "../checks/integrity"
require_relative "../checks/lib/source/generated_asset"
require_relative "../checks/lib/source/schema_migration"
require_relative "../checks/lib/live/human_walkthrough"

class IntegrityTest < Minitest::Test
  def test_leaf_exit_codes_render_all_outcomes
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    result = Deploy::CheckResult.new.checked!
    output, = capture_io { assert_equal 0, result.render_exit_code("source checks passed") }
    assert_includes output, "source checks passed"

    result = Deploy::CheckResult.new.inconclusive!("nothing read")
    output, errors = capture_io { assert_equal 3, result.render_exit_code("source checks passed") }
    refute_includes output, "source checks passed"
    assert_includes errors, "nothing read"

    ENV["CHECK_STRICT_INCONCLUSIVE"] = "1"
    capture_io { assert_equal 1, result.render_exit_code("measured") }
    failed = Deploy::CheckResult.new
    failed.fail("unsafe")
    capture_io { assert_equal 1, failed.render_exit_code }
    errored = Deploy::CheckResult.new.errored!("broken check")
    capture_io { assert_equal 1, errored.render_exit_code }
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  # Each edit removes one thing a visitor needs from a copy of the real views.
  def test_the_walkthrough_notices_each_missing_marker
    rails = File.expand_path("../../RAILS", __dir__)
    edits = { ["amber", 'href="#main-content"'] => "skip link", ["amber", 'id="main-content"'] => "landmark",
              ["bsdports", "data-visitor-orientation"] => "orientation", ["brgen", "global_search_path"] => "sidebar search" }
    edits = { nil => nil }.merge(edits)
    edits.each do |(app, marker), finding|
      Dir.mktmpdir do |root|
        copy = File.join(root, "RAILS")
        FileUtils.mkdir_p(copy)
        FileUtils.cp(File.join(rails, "apps.yml"), copy)
        Deploy::HumanWalkthroughCheck::APP_FILES.each_key do |name|
          FileUtils.mkdir_p(File.join(copy, name, "app"))
          FileUtils.cp_r(File.join(rails, name, "app/views"), File.join(copy, name, "app"))
        end
        if app
          Dir.glob(File.join(copy, app, "app/views/**/*.erb")).each do |path|
            source = File.read(path)
            File.write(path, source.gsub(marker, "removed")) if source.include?(marker)
          end
        end
        check = Deploy::HumanWalkthroughCheck.new(rails_root: copy)
        check.define_singleton_method(:live_checks) { |*| nil }
        failures = check.run.failures
        finding ? assert(failures.any? { |line| line.start_with?("#{app}:") && line.include?(finding) }, "#{marker}: #{failures}") : assert_empty(failures)
      end
    end
  end

  def test_route_controllers_may_come_from_the_mounted_shared_engine
    Dir.mktmpdir do |root|
      app = File.join(root, "RAILS/app")
      shared = File.join(root, "RAILS/__shared/app/controllers")
      FileUtils.mkdir_p([File.join(app, "config"), shared])
      File.write(File.join(app, "config/routes.rb"), "get 'about', to: 'pages#about'\n")
      File.write(File.join(shared, "pages_controller.rb"), "")
      check = Deploy::SchemaMigrationCheck.new(root:)

      result = Deploy::CheckResult.new
      check.send(:route_controllers, app, result, "app")
      assert_equal ["app: route target pages#about missing controller"], result.failures

      File.write(File.join(app, "Gemfile"), %(gem "rails-shared", path: "../__shared"\n))
      result = Deploy::CheckResult.new
      check.send(:route_controllers, app, result, "app")
      assert_empty result.failures
    end
  end

  def test_a_column_name_containing_end_does_not_hide_a_later_duplicate
    schema = <<~SCHEMA
      create_table "messages" do |t|
        t.bigint "sender_id"
        t.string "body"
        t.text "body"
      end
    SCHEMA
    result = Deploy::CheckResult.new
    Deploy::SchemaMigrationCheck.new.send(:duplicate_columns_per_table, schema, result, "app")
    assert_equal ["app: duplicate column body on messages in schema.rb"], result.failures
  end

  def test_migrations_without_a_readable_schema_version_fail
    Dir.mktmpdir do |root|
      app = File.join(root, "RAILS/app")
      FileUtils.mkdir_p(File.join(app, "db/migrate"))
      File.write(File.join(app, "db/migrate/20260101000000_create_posts.rb"), "")
      File.write(File.join(app, "db/schema.rb"), "# no version\n")
      inventory = Struct.new(:apps).new([Struct.new(:name).new("app")])
      result = Deploy::Inventory.stub(:new, ->(**) { inventory }) { Deploy::SchemaMigrationCheck.run(root:) }
      assert_equal ["app: schema version unreadable != latest migration 20260101000000"], result.failures
    end
  end

  def test_a_build_older_than_its_source_is_stale_even_in_a_clean_tree
    Dir.mktmpdir do |root|
      app = File.join(root, "app")
      source = File.join(app, "app/assets/stylesheets/application.scss")
      build = File.join(app, "app/assets/builds/application.css")
      [source, build].each { |path| FileUtils.mkdir_p(File.dirname(path)) && File.write(path, "a{top:0}\n") }
      check = Deploy::GeneratedAssetCheck.new
      check.instance_variable_set(:@dirty_paths, Set.new)
      now = Time.now
      File.utime(now, now - 60, build)
      File.utime(now, now, source)
      result = Deploy::CheckResult.new
      check.send(:stale?, app, result, "app")
      assert_equal 1, result.failures.size
      assert_includes result.failures.first, "application.scss newer than application.css"

      File.utime(now, now + 60, build)
      result = Deploy::CheckResult.new
      check.send(:stale?, app, result, "app")
      assert_empty result.failures
    end
  end

  def test_precache_checks_content_not_just_checkout_times
    Dir.mktmpdir do |app|
      public_root = File.join(app, "public")
      FileUtils.mkdir_p(public_root)
      path = File.join(public_root, "icon.svg")
      File.write(path, "original icon")
      entries = [{ revision: Digest::MD5.file(path).hexdigest, url: "icon.svg" },
                 { revision: "offline-v1", url: "/offline" }]
      worker = JSON.generate(entries)
      check = Deploy::GeneratedAssetCheck.new
      result = Deploy::CheckResult.new
      check.send(:precache_freshness, app, worker, result, "app")
      assert_empty result.failures

      File.write(path, "updated icon")
      File.utime(Time.at(0), Time.at(0), path)
      check.send(:precache_freshness, app, worker, result, "app")
      assert_includes result.failures.first, "stale or unsafe precache entry icon.svg"

      result = Deploy::CheckResult.new
      check.send(:precache_freshness, app, JSON.generate([{ revision: "a" * 32, url: "/" }]), result, "app")
      assert_equal 2, result.failures.size
      assert_includes result.failures.first, "lacks the offline precache entry"
    end
  end

  def test_a_result_that_recorded_nothing_is_inconclusive
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    assert_equal :inconclusive, Deploy::CheckResult.new.outcome
    ENV["CHECK_STRICT_INCONCLUSIVE"] = "1"
    assert_equal :failed, Deploy::CheckResult.new.outcome
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  def test_foreign_key_entrypoint_refuses_production
    path = File.expand_path("../checks/lib/source/phantom_foreign_keys.rb", __dir__)
    output, status = Open3.capture2e({ "MASTER_PRODUCTION" => "1" }, RbConfig.ruby, path)
    assert_equal 1, status.exitstatus
    assert_includes output, "REFUSED production host"
    refute_includes output, "source checks passed"
  end

  def test_measured_success_does_not_erase_release_gaps
    with_checks("pass.rb" => "puts 'measured'\n") do |root|
      status, output = run_checks(root, { "pass" => ["pass.rb"] }, gaps: ["rollback"])
      assert_equal 3, status
      assert_includes output, "pass PASS"
      assert_includes output, "measured"
      assert_includes output, "INCONCLUSIVE - rollback"
      refute_includes output, "integrity: clean"
    end
  end

  def test_failure_wins_over_incomplete_and_remaining_checks_run
    with_checks("partial.rb" => "exit 3\n", "failed.rb" => "puts 'x' * 10000; exit 7\n", "later.rb" => "puts 'later'\n") do |root|
      status, output = run_checks(root, { "partial" => ["partial.rb"], "failure" => ["failed.rb"], "later" => ["later.rb"] })
      assert_equal 1, status
      assert_includes output, "integrity: incomplete - partial"
      assert_includes output, "integrity: FAIL - failure"
      assert_includes output, "x" * 10000
      assert_includes output, "later PASS"
    end
  end

  def test_missing_check_is_failure_and_empty_selection_is_inconclusive
    with_checks({}) do |root|
      status, output = run_checks(root, { "missing" => ["missing.rb"] })
      assert_equal 1, status
      assert_includes output, "required check missing: missing.rb"
      status, output = run_checks(root, {})
      assert_equal 3, status
      refute_includes output, "integrity: clean"
    end
  end

  def test_strict_mode_rejects_incomplete_coverage
    previous = ENV["CHECK_STRICT_INCONCLUSIVE"]
    ENV["CHECK_STRICT_INCONCLUSIVE"] = "1"
    with_checks("partial.rb" => "exit 3\n") do |root|
      output = StringIO.new
      assert_equal 1, Deploy::Integrity.run({ "partial" => ["partial.rb"] }, root:, io: output)
      assert_includes output.string, "FAIL - incomplete coverage"
    end
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  def test_production_refuses_before_any_subprocess
    previous = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    error = assert_raises(ArgumentError) { Deploy::Integrity.run({}, root: "/nonexistent") }
    assert_includes error.message, "REFUSED production host"
  ensure
    ENV["MASTER_PRODUCTION"] = previous
  end

  private

  def with_checks(files)
    Dir.mktmpdir do |root|
      files.each { |name, body| File.write(File.join(root, name), body) }
      yield root
    end
  end

  def run_checks(root, checks, gaps: [])
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    output = StringIO.new
    status = Deploy::Integrity.run(checks, root:, io: output, gaps:)
    [status, output.string]
  ensure
    ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end
end
