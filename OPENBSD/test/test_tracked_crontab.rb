# frozen_string_literal: true

require "minitest/autorun"
require "date"
require "fileutils"
require "open3"
require "rbconfig"
require "socket"
require "tmpdir"
# See test_restore_scripts.rb: the weekly integrity run on vm23 invokes these
# under a C locale, where Ruby reads files as US-ASCII and every read of this
# UTF-8 source raises "invalid byte sequence".
require_relative "../lib/utf8"
require_relative "../checks/config_drift_check"

# data/root.crontab is the tracked half of root's crontab, and BOOTSTRAP.sh's
# install_tracked_crontab merges it onto the box. Both halves can be complete
# and correct while the job is not scheduled anywhere, which is the failure this
# file exists for.
#
# Measured 2026-08-18: uptime-check.sh was in root.crontab and in
# usr/local/bin/ since 2026-08-12, and was on neither the box's crontab nor its
# filesystem. Nothing was missing from either file, so nothing read as wrong.
# The merge loop had skipped the line — correctly, since the wrapper was not
# installed and cron would otherwise mail root every five minutes — but
# silently, so the skip taught nobody anything.
class TrackedCrontabTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  TRACKED = File.join(ROOT, "data", "root.crontab")
  OPERATOR = File.join(ROOT, "BOOTSTRAP.sh")

  def crontab_source = @crontab_source ||= File.read(TRACKED)

  def operator_source = @operator_source ||= File.read(OPERATOR)

  # One parser for a cron line, the drift check's, so the shapes it must and must
  # not read (an env prefix, a redirect, a PATH line) have one set of fixtures, in
  # test_config_drift_check.rb, and a new cron line is proved once.
  def scheduled = scheduled_commands(crontab_source)

  def test_env_prefixed_lines_are_parsed
    assert_includes scheduled, "/usr/local/bin/uptime-check.sh" if crontab_source.include?("uptime-check.sh")
  end

  def test_the_tracked_crontab_actually_schedules_something
    refute_empty scheduled,
                 "no cron lines parsed out of data/root.crontab - this test would pass having measured nothing"
  end

  # The repo may not schedule a command it does not ship. If it does, the merge
  # loop skips the line on every run and the job is tracked but never installed.
  def test_every_scheduled_command_is_shipped_by_this_repo
    # Shipped means copied with usr/local/bin/, or named by an `install` line in
    # BOOTSTRAP.sh whose source is in the tree. Where that source sits is the
    # install line's business, so the test reads the line rather than guessing a
    # directory.
    installed = operator_source.scan(%r{install\s[^\n]*?"\$\{SCRIPT_DIR\}/([\w./-]+)"\s+(/usr/local/bin/[\w.-]+)})
                               .select { |source, _| File.file?(File.join(ROOT, source)) }
                               .map(&:last)
    missing = scheduled.reject do |command|
      File.file?(File.join(ROOT, "mirror", "usr", "local", "bin", File.basename(command))) || installed.include?(command)
    end

    assert_empty missing,
                 "data/root.crontab schedules commands this repo does not ship, so " \
                 "install_tracked_crontab will skip them forever:\n#{missing.join("\n")}"
  end

  # install(1) sets the mode on the box, but a non-executable source is a sign
  # the wrapper was written and never wired, and it is free to check here.
  def test_shipped_cron_wrappers_are_executable_in_the_repo
    not_executable = scheduled.filter_map do |command|
      base = File.basename(command)
      path = [File.join(ROOT, "mirror", "usr", "local", "bin", base), File.join(ROOT, base)].find { |p| File.file?(p) }
      path if path && !File.executable?(path)
    end

    assert_empty not_executable, "tracked cron wrappers are not executable:\n#{not_executable.join("\n")}"
  end

  # cron(8) runs with PATH=/bin:/sbin:/usr/bin:/usr/sbin. Every interpreter this
  # box uses is in /usr/local/bin, so without this line an `#!/usr/bin/env ruby`
  # job fails at exec once per tick, forever, one unread line at a time. Four of
  # five jobs here had never run for exactly that reason.
  def test_the_crontab_sets_a_path_that_includes_usr_local_bin
    path_line = crontab_source.each_line.find { |l| l.start_with?("PATH=") }

    refute_nil path_line, "data/root.crontab no longer sets PATH"
    assert_includes path_line, "/usr/local/bin"
  end

  def test_operator_rewrites_the_path_rather_than_appending_it
    assert_includes operator_source, "grep -m1 '^PATH=' $tracked",
                    "install_tracked_crontab no longer carries the PATH line, which the merge loop cannot"
  end

  # The point of this file. Skipping is correct; skipping quietly is what let a
  # tracked job go unscheduled for six days.
  def test_missing_tracked_crontab_fails_closed
    assert_match(/\[\[ -f \$tracked \]\] \|\| \{ log ERROR .*; return 1; \}/,
                 operator_source)
  end

  def test_template_helpers_do_not_eval_repository_content
    install = operator_source[/install_template\(\).*?\n\}\n\nappend_template\(/m]
    append = operator_source[/append_template\(\).*?\n\}\n\ninstall_static\(/m]

    refute_nil install
    refute_nil append
    refute_match(/\beval\b/, install)
    refute_match(/\beval\b/, append)
  end

  def test_a_skipped_cron_line_says_so
    loop_body = operator_source[/while IFS= read -r line; do.*?done < \$tracked/m]

    refute_nil loop_body, "install_tracked_crontab's merge loop moved or changed shape"
    assert_match(/! -x \$cmdpath/, loop_body, "the merge loop no longer checks the command is executable")
    assert_match(/log WARN .*not installed/, loop_body,
                 "install_tracked_crontab skips a tracked cron job without logging it")
  end
end

# The scheduled jobs themselves, run against fixtures rather than read. Each one
# is run only where it cannot touch a real box: rcctl present means vm23, and a
# test there would reach the certificates and the zones.
class ScheduledJobsTest < Minitest::Test
  BIN = File.expand_path("../mirror/usr/local/bin", __dir__)

  def setup
    skip "on an OpenBSD box these would act on live state" if File.executable?("/usr/sbin/rcctl")
    @tmp = Dir.mktmpdir("jobs")
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp
  end

  def write(rel, body)
    path = File.join(@tmp, rel)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
    path
  end

  # ---- nsd-resign -----------------------------------------------------------

  def rrsig(expiry) = "brgen.no. 3600 IN RRSIG SOA 13 2 3600 #{expiry} 20260901000000 4242 brgen.no. c2ln\n"

  # Fixture reader only. Never pretend a signature was cryptographically verified.
  def resign(*args)
    env = { "NSD_ZONES_DIR" => @tmp, "OPENBSD_APPLY_LOCK_DIR" => File.join(@tmp, "apply.lock"),
            "PATH" => [stand_in_reader, ENV.fetch("PATH")].join(":") }
    Open3.capture2e(env, RbConfig.ruby, File.join(BIN, "nsd-resign"), *args)
  end

  def stand_in_reader
    path = write("fakebin/ldns-read-zone", <<~SH)
      #!/bin/sh
      [ "$1" = "-E" ] && [ "$2" = "DNSKEY" ] || exit 1
      grep ' IN DNSKEY ' "$3"
    SH
    File.chmod(0o755, path)
    File.dirname(path)
  end

  def signed_fixture(expiry)
    active = File.read(File.join(@tmp, "Kbrgen.no.+013+04242.key"))
    zsk = File.read(File.join(@tmp, "Kbrgen.no.+013+05242.key"))
    active + zsk + rrsig(expiry)
  end

  # nsd-resign reads NSD_ZONES_DIR once, when it is loaded.
  def with_zones_dir
    previous = ENV["NSD_ZONES_DIR"]
    ENV["NSD_ZONES_DIR"] = @tmp
    Object.send(:remove_const, :ZONES_DIR) if Object.const_defined?(:ZONES_DIR)
    load File.join(BIN, "nsd-resign")
    yield
  ensure
    previous ? ENV["NSD_ZONES_DIR"] = previous : ENV.delete("NSD_ZONES_DIR")
  end

  def write_zone_keys(zone = "brgen.no", ksk: "AAAA", zsk: "AAAB")
    write("K#{zone}.+013+04242.key", "#{zone}. IN DNSKEY 257 3 13 #{ksk}\n")
    write("K#{zone}.+013+05242.key", "#{zone}. IN DNSKEY 256 3 13 #{zsk}\n")
    write("K#{zone}.+013+04242.private", "Private-key-format: v1.3\n")
    write("K#{zone}.+013+05242.private", "Private-key-format: v1.3\n")
  end

  def test_scheduled_jobs_refuse_an_active_apply_without_touching_it
    lock = File.join(@tmp, "apply.lock")
    Dir.mkdir(lock, 0o700)
    owner = write("apply.lock/owner", "pid=1 started=fixture\n")
    out, status = resign
    assert_equal 75, status.exitstatus, out
    assert_includes out, "shared apply lock unavailable"

    _, err, status = renew("")
    assert_equal 75, status.exitstatus, err
    assert_includes err, "shared apply lock unavailable"
    assert_equal "pid=1 started=fixture\n", File.read(owner)
  end

  def test_nsd_resign_reads_the_earliest_signature_expiry
    load File.join(BIN, "nsd-resign")
    signed = write("brgen.no.zone.signed", rrsig("20261201000000") + rrsig("20261015120000"))

    assert_equal Date.new(2026, 10, 15), expiry_date(signed)
  end

  # An unreadable signed zone cannot establish continuity with the parent DS.
  def test_nsd_resign_refuses_an_unparseable_signed_zone
    write("brgen.no.zone", "$ORIGIN brgen.no.\n")
    write_zone_keys
    write("brgen.no.zone.signed", "\x00\xFF not a zone")
    out, status = resign

    assert_includes out, "cannot establish DNSKEY continuity"
    refute status.success?, out
    assert_equal "\x00\xFF not a zone".b, File.binread(File.join(@tmp, "brgen.no.zone.signed"))
    assert_includes out, "FAIL 1 zone(s) not signed: brgen.no"
  end

  def test_nsd_resign_leaves_a_fresh_zone_alone
    write("brgen.no.zone", "$ORIGIN brgen.no.\n")
    write_zone_keys
    write("brgen.no.zone.signed", signed_fixture((Date.today + 25).strftime("%Y%m%d000000")))
    out, status = resign

    assert status.success?, out
    assert_includes out, "all 1 zones valid - nothing to do"
  end

  def test_nsd_resign_fails_when_any_zone_lacks_a_complete_key_pair
    write("brgen.no.zone", "$ORIGIN brgen.no.\n")
    write_zone_keys
    write("brgen.no.zone.signed", signed_fixture((Date.today + 25).strftime("%Y%m%d000000")))
    write("other.example.zone", "$ORIGIN other.example.\n")
    out, status = resign

    refute status.success?
    assert_includes out, "other.example: missing, ambiguous or unpublished active KSK/ZSK key material"
    assert_includes out, "FAIL 1 zone(s) not signed: other.example"
  end

  def test_active_signed_ksk_is_preserved_when_a_new_key_file_appears
    write("brgen.no.zone", "$ORIGIN brgen.no.\n")
    write_zone_keys
    write("Kbrgen.no.+013+06242.key", "brgen.no. IN DNSKEY 257 3 13 AAEA\n")
    write("Kbrgen.no.+013+06242.private", "Private-key-format: v1.3\n")
    active = File.read(File.join(@tmp, "Kbrgen.no.+013+04242.key"))
    zsk = File.read(File.join(@tmp, "Kbrgen.no.+013+05242.key"))
    signed = write("brgen.no.zone.signed", active + zsk + rrsig((Date.today + 25).strftime("%Y%m%d000000")))

    selected = with_zones_dir do
      stub(:native_output, active + zsk) { keys_for("brgen.no", signed) }
    end

    assert_includes selected, File.join(@tmp, "Kbrgen.no.+013+04242")
    refute_includes selected, File.join(@tmp, "Kbrgen.no.+013+06242")
  end

  # ---- renew-certs.sh -------------------------------------------------------

  def renew(conf)
    env = { "RENEW_CERTS_ACME_CONF" => write("acme-client.conf", conf), "RENEW_CERTS_SSL_DIR" => File.join(@tmp, "ssl"),
            "OPENBSD_APPLY_LOCK_DIR" => File.join(@tmp, "apply.lock") }
    Open3.capture3(env, ENV.fetch("PUB5_ZSH", "zsh"), File.join(BIN, "renew-certs.sh"))
  end

  # CONFIGURED ∩ HELD: a held name acme-client cannot renew is skipped, a
  # configured name with no certificate is never attempted, smtp is smtpd's own.
  def test_renew_certs_renews_only_what_is_both_held_and_configured
    %w[brgen.no amberapp.art ai.brgen.no smtp].each { |name| write("ssl/#{name}.crt", "") }
    out, _, status = renew(%(domain "brgen.no" {\n}\ndomain "amberapp.art" {\n}\ndomain "lapsed.uk" {\n}\n))

    assert status.success?, out
    assert_includes out, "renewing 2 of 3 held certificate(s): amberapp.art brgen.no"
    assert_includes out, "held but not in"
    assert_includes out, "skipping: ai.brgen.no"
    refute_includes out, "lapsed.uk"
    assert_includes out, "nothing renewed, leaving relayd alone"
  end

  def test_renew_certs_refuses_when_nothing_held_is_configured
    write("ssl/ai.brgen.no.crt", "")
    _, err, status = renew(%(domain "brgen.no" {\n}\n))

    assert_equal 1, status.exitstatus
    assert_includes err, "refusing to run"
  end

  # ---- the load-waiting wrappers --------------------------------------------

  # No ruby here, so the load never reads low: every tick waits and the run
  # ends in a skip, exit 0, without reaching an app.
  def test_prune_guests_waits_every_tick_then_skips
    env = { "PUB5_RUBY" => RbConfig.ruby,
            "PRUNE_GUESTS_LOAD_CEILING" => "0", "PRUNE_GUESTS_WAIT_TICKS" => "2", "PRUNE_GUESTS_TICK_SECONDS" => "1" }
    started = Time.now
    out, status = Open3.capture2e(env, "sh", File.join(BIN, "prune-guests.sh"))

    assert status.success?, out
    assert_operator Time.now - started, :>=, 2, "the wait loop did not sleep once per tick"
    assert_match(/skipped: load stayed over 0 for 0 minutes/, out)
    refute_match(/FAILED|removed=/, out)
  end

  def test_drain_jobs_waits_every_tick_then_skips
    env = { "PUB5_RUBY" => RbConfig.ruby,
            "DRAIN_JOBS_LOAD_CEILING" => "0", "DRAIN_JOBS_WAIT_TICKS" => "2", "DRAIN_JOBS_TICK_SECONDS" => "1" }
    started = Time.now
    out, status = Open3.capture2e(env, "sh", File.join(BIN, "drain-jobs.sh"))

    assert status.success?, out
    assert_operator Time.now - started, :>=, 2
    assert_match(/skipped: load stayed over 0/, out)
  end

  def test_declutter_hygiene_waits_every_tick_then_skips
    env = { "PUB5_RUBY" => RbConfig.ruby,
            "DECLUTTER_HYGIENE_LOAD_CEILING" => "0", "DECLUTTER_HYGIENE_WAIT_TICKS" => "2",
            "DECLUTTER_HYGIENE_TICK_SECONDS" => "1" }
    started = Time.now
    out, status = Open3.capture2e(env, "sh", File.join(BIN, "declutter-hygiene.sh"))

    assert status.success?, out
    assert_operator Time.now - started, :>=, 2, "the wait loop did not sleep once per tick"
    assert_match(/skipped: load stayed over 0 for 0 minutes/, out)
    refute_match(/FAILED|expired_challenges=/, out)
  end

  def test_ports_import_waits_every_tick_then_skips
    env = { "PUB5_RUBY" => RbConfig.ruby, "PORTS_IMPORT_LOAD_CEILING" => "0", "PORTS_IMPORT_WAIT_TICKS" => "2",
            "PORTS_IMPORT_TICK_SECONDS" => "1" }
    started = Time.now
    out, status = Open3.capture2e(env, "sh", File.join(BIN, "ports-import.sh"))

    assert status.success?, out
    assert_operator Time.now - started, :>=, 2, "the wait loop did not sleep once per tick"
    assert_match(/skipped: load stayed over 0 for 0 minutes/, out)
    refute_match(/FAILED|ports_count=/, out)
  end

  # A shed app is left shed: nothing listening is skipped silently, not warmed
  # and not logged as a failure every ten minutes.
  def test_keep_warm_skips_a_target_that_is_not_listening
    ports = [38_182, 61_352]
    skip "an app is listening locally" if ports.any? { |port| (TCPSocket.new("127.0.0.1", port).close || true) rescue false }
    out, status = Open3.capture2e(ENV.fetch("PUB5_KSH", "ksh"), File.join(BIN, "keep-warm.sh"))

    assert status.success?, out
    assert_empty out.strip
  end
end
