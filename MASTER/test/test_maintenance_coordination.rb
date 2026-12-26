# frozen_string_literal: true

require_relative "helper"
require "open3"
require "shellwords"

class TestMaintenanceCoordination < Minitest::Test
  include TestHelpers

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

  # Each of these gives up when the lock is taken, so two that start in the same
  # minute cost one of them its run: core-reclaim an hour, renew-certs a week.
  def test_jobs_that_share_the_lease_never_start_together
    crontab = File.read(File.expand_path("../../OPENBSD/data/root.crontab", __dir__))
    starts = %w[relayd-watchdog renew-certs.sh core-reclaim.sh keep-warm.sh].to_h do |job|
      field = crontab[/^(\S+) \S+ \S+ \S+ \S+ (?:\S+=\S+ )*#{Regexp.escape("/usr/local/bin/#{job}")}/, 1]
      [job, cron_minutes(field)]
    end

    starts.to_a.combination(2) do |(first, held), (second, wanted)|
      assert_empty held & wanted, "#{first} and #{second} start together and share #{LOCK}"
    end
  end

  def cron_minutes(field)
    range, step = field.split("/")
    first, last = range == "*" ? [0, 59] : range.split("-").map { |part| Integer(part, 10) }
    (first..(last || first)).step(Integer(step || "1", 10)).to_a
  end

  def test_renewal_waits_a_bounded_time_for_the_lease
    requires "zsh"

    Dir.mktmpdir do |fixture|
      lock = File.join(fixture, "lock")
      acme = File.join(fixture, "acme-client.conf")
      File.write(acme, "")
      env = { "OPENBSD_APPLY_LOCK_DIR" => lock, "RENEW_CERTS_ACME_CONF" => acme, "RENEW_CERTS_SSL_DIR" => fixture }
      script = File.join(BIN, "renew-certs.sh")

      Dir.mkdir(lock)
      output, status = Open3.capture2e(env.merge("RENEW_CERTS_LOCK_WAIT" => "0"), "zsh", script)
      assert_equal 75, status.exitstatus, output
      assert_includes output, "lock unavailable after 0s"

      release = Thread.new { sleep 1; Dir.rmdir(lock) }
      output, status = Open3.capture2e(env.merge("RENEW_CERTS_LOCK_WAIT" => "20"), "zsh", script)
      release.join
      assert_equal 1, status.exitstatus, output
      assert_includes output, "no held certificate matches"
      refute File.exist?(lock), "renewal left its lock behind"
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
    requires "ksh"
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

  def test_service_alerts_ignore_allowed_failures_and_observe_the_quiet_window
    requires "ksh"

    Dir.mktmpdir do |fixture|
      clock = File.join(fixture, "clock")
      log = File.join(fixture, "alerts")
      syslog = File.join(fixture, "syslog")
      uptime_command(fixture, "date", 'case "$1" in +%s) cat "$TEST_CLOCK" ;; *) echo 2026-12-26T12:00:00Z ;; esac')
      uptime_command(fixture, "logger", 'printf "%s\n" "$*" >> "$TEST_SYSLOG"')
      uptime_command(fixture, "rcctl", 'test "$*" = "ls failed" || exit 1; printf "%s\n" brgen_jobs relayd httpd')
      uptime_command(fixture, "df", ":")
      uptime_command(fixture, "swapctl", "exit 1")
      uptime_command(fixture, "sysctl", "exit 1")
      env = {
        "PUB5_ALERT_PATH_PREFIX" => fixture, "PUB5_ALERT_LOG" => log,
        "PUB5_ALERT_STATE" => File.join(fixture, "state"), "PUB5_ALERT_QUIET" => "60",
        "PUB5_ALERT_ALLOW_FAILED" => "brgen_jobs", "PUB5_ALERT_LOGGER" => File.join(fixture, "logger"),
        "PUB5_DR_MARKER" => clock, "PUB5_ALERT_CPU_HEARTBEAT" => clock,
        "PUB5_ALERT_NETWORK_HEARTBEAT" => clock, "TEST_CLOCK" => clock, "TEST_SYSLOG" => syslog
      }

      [1_000, 1_059, 1_060].each_with_index do |time, index|
        File.write(clock, "#{time}\n")
        output, status = Open3.capture2e(env, "ksh", File.join(BIN, "pub5-alert"), "watch")
        assert status.success?, output
        assert_service_alerts(log, syslog, index == 2 ? 2 : 1)
      end
    end
  end

  def assert_service_alerts(log, syslog, passes)
    services = %w[relayd httpd] * passes
    lines = File.readlines(log)
    assert_equal services.map { |name| "failed-#{name}" }, lines.map { |line| line.split.fetch(1) }
    assert_equal services, File.readlines(syslog).map { |line| line[/failed-([a-z]+):/, 1] }
    lines.zip(services).each { |line, name| assert_includes line, "rcctl restart #{name}" }
  end

  def test_uptime_reads_current_checkout_and_refuses_unknown_inventory
    source = File.read(File.join(BIN, "uptime-check.sh"))
    assert_includes source, 'PUB6_ROOT=${PUB6_ROOT:-/home/dev/pub6}'
    assert_includes source, %q{' "$PUB6_ROOT" 2>/dev/null}
    refute_includes source, "PUB5_ROOT"
    assert_match(/targets=\$FALLBACK\n\s+fail=1\n\s+down=" \(fleet inventory unavailable\)"/, source)
  end

  def test_uptime_requires_direct_http_200
    requires "zsh"

    Dir.mktmpdir do |fixture|
      uptime_command(fixture, "ruby", "echo 'brgen,https://example.test/up'")
      uptime_command(fixture, "logger", ":")
      uptime_command(fixture, "curl", 'printf "%s" "$HTTP_CODE"; exit "$CURL_EXIT"')

      { "200" => 0, "204" => 1, "302" => 1, "503" => 1, "000" => 1 }.each do |code, expected|
        env = { "UPTIME_PATH_PREFIX" => fixture, "UPTIME_FAIL_STATE" => File.join(fixture, "failures"),
                "PUB4_ALERT" => File.join(fixture, "no-alert"), "HTTP_CODE" => code,
                "CURL_EXIT" => (code == "000" ? "28" : "0") }
        output, status = Open3.capture2e(env, "zsh", "-fc",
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
