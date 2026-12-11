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
end
