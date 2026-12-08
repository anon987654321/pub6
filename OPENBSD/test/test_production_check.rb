# frozen_string_literal: true

require "minitest/autorun"
require "fileutils"
require "tmpdir"
require_relative "../../MASTER/checks/lib/production"

class ProductionCheckTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir("production-check")
    apps = %w[master brgen].to_h do |name|
      [name, { "deploy_root" => "RAILS/#{name}", "deploy_script" => "RAILS/#{name}/deploy.sh" }]
    end
    write("RAILS/apps.yml", YAML.dump("apps" => apps))
    write("RAILS/env.sample", "")
    apps.each_key do |name|
      %w[Gemfile Gemfile.lock config/routes.rb config/application.rb deploy.sh].each do |path|
        write("RAILS/#{name}/#{path}", "")
      end
      write("RAILS/#{name}/bin/ci", "", mode: 0o755)
    end
    write("RAILS/brgen/Gemfile", %(gem "pub5-shared"\n))
    write("RAILS/brgen/config/environments/production.rb", <<~SOURCE)
      config.assume_ssl = true
      config.force_ssl = false
      config.host_authorization = { exclude: ->(request) { %w[/up /health].include?(request.path) } }
      config.cache_store = :solid_cache_store
      config.active_job.queue_adapter = :solid_queue
    SOURCE
    write("OPENBSD/mirror/etc/rc.d/brgen", "# SOLID_QUEUE_IN_PUMA=true\n")
    write("OPENBSD/mirror/etc/rc.d/brgen_jobs", "exec rake solid_queue:start\n")
    Deploy::ProductionCheck::CONTRACTS.each { |name| write("RAILS/test/#{name}", "exit 0\n") }
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_complete_fixture_passes
    result = check
    assert_equal :passed, result.outcome, result.failures.join("\n")
    assert_operator result.checks_ran, :>, 10
  end

  def test_missing_master_lock_is_inconclusive_even_after_source_checks
    File.unlink(File.join(@root, "RAILS/master/Gemfile.lock"))
    result = check
    assert_equal :inconclusive, result.outcome
    assert_includes result.unchecked, "master: candidate Gemfile.lock absent"
    assert_operator result.checks_ran, :>, 10
  end

  def test_invalid_tls_and_worker_are_named
    config = File.join(@root, "RAILS/brgen/config/environments/production.rb")
    File.open(config, "a") { |file| file.puts "config.force_ssl = true" }
    write("OPENBSD/mirror/etc/rc.d/brgen_jobs", "# solid_queue:start\n")
    result = check
    assert_equal :failed, result.outcome
    assert_includes result.failures, "brgen: Rails must not duplicate relayd TLS"
    assert_includes result.failures, "brgen: worker does not start Solid Queue"
  end

  def test_failed_contract_retains_complete_output
    name = Deploy::ProductionCheck::CONTRACTS.first
    write("RAILS/test/#{name}", "puts 'x' * 10000; exit 7\n")
    result = check
    assert_equal :failed, result.outcome
    assert_includes result.failures, "#{name}: exit 7\n#{'x' * 10000}\n"
  end

  def test_direct_entrypoint_refuses_production_before_reading_inventory
    script = File.expand_path("../../MASTER/checks/lib/production.rb", __dir__)
    output, status = Open3.capture2e({ "MASTER_PRODUCTION" => "1" }, RbConfig.ruby, script)
    refute status.success?
    assert_includes output, "REFUSED production host"
  end

  private

  def check = Deploy::ProductionCheck.run(root: @root)

  def write(relative, content, mode: 0o644)
    path = File.join(@root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    File.chmod(mode, path)
  end
end
