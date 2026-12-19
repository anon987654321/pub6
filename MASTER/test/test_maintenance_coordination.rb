# frozen_string_literal: true

require_relative "helper"
require "open3"
require "shellwords"

class TestMaintenanceCoordination < Minitest::Test
  BIN = File.expand_path("../../OPENBSD/mirror/usr/local/bin", __dir__)
  LOCK = "/var/run/pub6-apply.lock"

  def test_optional_maintenance_acquires_the_shared_lease
    %w[core-reclaim.sh keep-warm.sh resource_guard.sh].each do |name|
      source = File.read(File.join(BIN, name))
      assert_includes source, "APPLY_LOCK=#{LOCK}"
      assert_includes source, 'mkdir -m 700 "$APPLY_LOCK"'
      assert_includes source, %q{trap 'rmdir "$APPLY_LOCK"' EXIT}
    end
  end

  def test_shedding_remains_available_during_release
    source = File.read(File.join(BIN, "resource_guard.sh"))
    shed = source.split("if [[ $shed -eq 1 ]]; then").last.split("# Restore path:").first
    assert_includes shed, 'rcctl stop "$svc"'
    refute_includes shed, 'mkdir -m 700 "$APPLY_LOCK"'
    restore = source.split("# Restore path:").last
    assert_operator restore.index('mkdir -m 700 "$APPLY_LOCK"'), :<, restore.index('rcctl start "$svc"')
  end

  def test_watchdog_defers_while_a_transaction_owns_the_lease
    source = File.read(File.join(BIN, "relayd-watchdog"))
    assert_includes source, "with_apply_lock { main }"
    assert_includes source, "Dir.mkdir(path, 0o700)"
    assert_includes source, "Dir.rmdir(path)"
  end

  def test_watchdog_reports_a_failed_restart_for_both_health_paths
    path = File.join(BIN, "relayd-watchdog")
    watchdog = Object.new.extend(Module.new.tap { |scope| scope.module_eval(File.read(path), path) })
    watchdog.stub(:run, ->(*) { [false, "fixture restart refused"] }) do
      [false, true].each do |running|
        logs = []
        attempts = []
        watchdog.stub(:relayd_running?, running) do
          watchdog.stub(:stale_backends, [{ name: "fixture" }]) do
            watchdog.stub(:log, ->(message) { logs << message }) do
              watchdog.stub(:record_restart, ->(reason) { attempts << reason }) do
                assert_equal 1, watchdog.main
              end
            end
          end
        end
        assert_includes logs, "relayd restart failed: fixture restart refused"
        assert_match(/restart failed\z/, attempts.fetch(0))
      end
    end
  end

  # The helper reads the load through the sourcing script's at_least. Without
  # one, ksh reports it missing and the cleanup returns success having done nothing.
  def test_emergency_relief_runs_the_stale_worker_cleanup
    source = File.read(File.join(BIN, "emergency_cpu.sh"))
    helper = File.expand_path("../libexec/stale_ci_cleanup.ksh", BIN)
    load_helper = source[/^GUARD_HELPER=.*?^fi\n/m].sub(/^GUARD_HELPER=.*/) { "GUARD_HELPER=#{helper.shellescape}" }
    cleanup = source[/^echo "=== kill stale CI.*?^fi\n/m]
    script = "set -euo pipefail\nlogger() { :; }\npkill() { print -r -- \"pkill $*\"; }\n#{load_helper}#{cleanup}"
    skip "requires ksh for the OpenBSD cleanup script" unless ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, "ksh")) }
    output, status = Open3.capture2e("ksh", "-c", script)
    assert status.success?, output
    assert_includes output, "pkill -f bin/rails test"
  end

  def test_process_ids_expand_in_lock_and_staging_names
    assert_includes File.read(File.join(BIN, "renew-certs.sh")), '"pid=$$ started='
    assert_includes File.read(File.expand_path("../libexec/rails-sync.ksh", BIN)), "archive_root=$target/.archive.$$\n"
  end

  # OpenBSD ksh reads 08 as octal and stops: a load of 1.08 ended the whole watch.
  def test_load_fractions_are_read_as_decimal
    assert_includes File.read(File.join(BIN, "pub5-alert")), 'load1=$(( ip * 100 + 10#$fp ))'
  end

  def test_uptime_reads_current_checkout_and_refuses_unknown_inventory
    source = File.read(File.join(BIN, "uptime-check.sh"))
    assert_includes source, 'PUB6_ROOT=${PUB6_ROOT:-/home/dev/pub6}'
    assert_includes source, %q{' "$PUB6_ROOT" 2>/dev/null}
    refute_includes source, "PUB5_ROOT"
    assert_match(/targets=\$FALLBACK\n\s+fail=1\n\s+down=" \(fleet inventory unavailable\)"/, source)
  end

  def test_uptime_requires_direct_http_200
    shell = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).find { |dir| File.executable?(File.join(dir, "zsh")) }
    skip "requires zsh in ksh mode for the monitored script" unless shell

    Dir.mktmpdir do |fixture|
      uptime_command(fixture, "ruby", "echo 'brgen,https://example.test/up'")
      uptime_command(fixture, "logger", ":")
      uptime_command(fixture, "curl", 'printf "%s" "$HTTP_CODE"; exit "$CURL_EXIT"')

      { "200" => 0, "204" => 1, "302" => 1, "503" => 1, "000" => 1 }.each do |code, expected|
        env = { "UPTIME_PATH_PREFIX" => fixture, "UPTIME_FAIL_STATE" => File.join(fixture, "failures"),
                "PUB4_ALERT" => File.join(fixture, "no-alert"), "HTTP_CODE" => code,
                "CURL_EXIT" => (code == "000" ? "28" : "0") }
        output, status = Open3.capture2e(env, File.join(shell, "zsh"), "-fc",
                                       'emulate ksh; . "$1"', "--", File.join(BIN, "uptime-check.sh"))
        assert_equal expected, status.exitstatus, output
        assert_includes output, "DOWN https://example.test/up (#{code})" unless expected.zero?
      end
    end
  end

  def uptime_command(dir, name, body)
    path = File.join(dir, name)
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o700, path)
  end

  def test_config_drift_refuses_unobserved_required_configuration
    cases = {
      "missing" => /missing required configuration: \/var\/nsd\/etc\/nsd\.conf/,
      "empty" => /empty required configuration: \/var\/nsd\/etc\/nsd\.conf/
    }
    cases.each do |scenario, message|
      output, status = run_drift_fixture(scenario)
      assert_equal 2, status.exitstatus, output
      assert_match message, output
      refute_includes output, "config-drift ok"
    end
    output, status = run_drift_fixture("legacy")
    assert status.success?, output
    assert_includes output, "1 active zones"
  end

  def run_drift_fixture(scenario)
    fixture = <<~'RUBY'
      require "open3"
      script, scenario = ARGV
      configs = {
        "/etc/relayd.conf" => "block request\n",
        "/etc/acme-client.conf" => "# fixture\n"
      }
      configs["/etc/nsd.conf"] = "zone:\n  name: \"example.test\"\n" unless scenario == "missing"
      configs["/var/nsd/etc/nsd.conf"] = "\n" if scenario == "empty"
      File.define_singleton_method(:read) { |path, **| configs.fetch(path) { raise Errno::ENOENT, path } }
      Dir.define_singleton_method(:[]) { |pattern| pattern.end_with?("/*.zone") ? ["/var/nsd/zones/master/example.test.zone"] : [] }
      Open3.define_singleton_method(:capture2e) { |*| ["relayd(ok)", Struct.new(:success?).new(true)] }
      Kernel.define_method(:system) { |*| raise "unexpected host command" }
      load script
    RUBY
    Open3.capture2e(RbConfig.ruby, "-e", fixture, File.join(BIN, "config-drift-check"), scenario)
  end
end
