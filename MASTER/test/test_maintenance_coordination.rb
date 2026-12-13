# frozen_string_literal: true

require_relative "helper"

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

  def test_uptime_reads_current_checkout_and_refuses_unknown_inventory
    source = File.read(File.join(BIN, "uptime-check.sh"))
    assert_includes source, 'PUB6_ROOT=${PUB6_ROOT:-/home/dev/pub6}'
    assert_includes source, %q{' "$PUB6_ROOT" 2>/dev/null}
    refute_includes source, "PUB5_ROOT"
    assert_match(/targets=\$FALLBACK\n\s+fail=1\n\s+down=" \(fleet inventory unavailable\)"/, source)
  end
end
