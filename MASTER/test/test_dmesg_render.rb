# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/receipts"
require_relative "../lib/master/inspection_commands"

class TestDmesgRender < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @io = StringIO.new
    @cli = Master::CLI.new(io: @io, provider: nil, voice: nil, state_dir: @dir)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def dispatch(*args)
    status = nil
    _output, error = capture_io { status = @cli.dispatch(args) }
    [status, error]
  end

  def test_dmesg_prints_one_plain_event_line_per_receipt
    ledger = Master::Ledger.new(dir: @dir)
    ledger.record(tool: "read", target: "MASTER/README.md", ok: true)
    ledger.record(tool: "run", target: "MASTER/test", ok: false, exit: 1, verification: "test_suite")

    status, error = dispatch("dmesg")
    assert_equal 0, status
    lines = @io.string.lines
    assert_equal 2, lines.size, "one line per event, nothing else"
    assert_match(/\Aread: \d{4}-\d{2}-\d{2}T[0-9:]+Z r1 PASS target=MASTER\/README\.md action=observed\n\z/, lines[0])
    assert_match(/\Arun: \d{4}-\d{2}-\d{2}T[\d:]+Z r2 FAIL target=MASTER\/test action=ran exit=1 verification=test_suite verified=no\n\z/, lines[1])
    assert_equal "master0: PASS 2 events\n", error
    refute_includes @io.string, "\e["
  end

  def test_dmesg_filters_failed_events_and_bounds_history
    ledger = Master::Ledger.new(dir: @dir)
    ledger.record(tool: "read", target: "a", ok: true)
    ledger.record(tool: "run", target: "b", ok: false, output: JSON.generate(status: "INCONCLUSIVE"))
    ledger.record(tool: "run", target: "c", ok: false, status: "REFUSED")

    status, = dispatch("dmesg", "--failed")
    assert_equal 0, status
    assert_equal 2, @io.string.lines.size
    assert_includes @io.string, "target=b action=ran"
    assert_includes @io.string, "INCONCLUSIVE"
    assert_includes @io.string, "REFUSED"

    @io.truncate(0)
    @io.rewind
    status, = dispatch("dmesg", "--last", "1")
    assert_equal 0, status
    assert_equal 1, @io.string.lines.size
    assert_includes @io.string, "target=c"
  end

  def test_dmesg_json_is_machine_readable_and_redacted
    ledger = Master::Ledger.new(dir: @dir)
    ledger.record(tool: "read", target: "secret/token", ok: true)

    status, = dispatch("dmesg", "--json")
    assert_equal 0, status
    event = JSON.parse(@io.string)
    assert_equal "read", event.fetch("source")
    assert_equal "PASS", event.fetch("status")
    assert_equal "[redacted]", event.fetch("target")
    assert_equal "observed", event.fetch("action")
    refute_includes @io.string, "\e["
  end

  def test_dmesg_escapes_control_sequences_and_embedded_newlines
    ledger = Master::Ledger.new(dir: @dir)
    ledger.record(tool: "read", target: "a\nb\e[31m", ok: true)

    status, = dispatch("dmesg")
    assert_equal 0, status
    assert_includes @io.string, "target=a\\nb"
    refute_includes @io.string, "\e["
    assert_equal 1, @io.string.lines.size
  end

  def test_dmesg_escapes_legacy_exit_metadata_in_plain_text
    ledger = Master::Ledger.new(dir: @dir)
    receipt = ledger.record(tool: "run", target: "suite", ok: false, exit: "1\n\e[31m")

    status, = dispatch("dmesg")
    assert_equal 0, status
    assert_equal 1, @io.string.lines.size
    assert_includes @io.string, 'exit=1\n'
    refute_includes @io.string, "\e["

    @io.truncate(0)
    @io.rewind
    status, = dispatch("dmesg", "--json")
    assert_equal 0, status
    assert_equal receipt.exit, JSON.parse(@io.string).fetch("exit")
  end

  def test_dmesg_reads_one_mission_directory
    id = "a" * 32
    mission = File.join(@dir, "repair", id)
    FileUtils.mkdir_p(mission, mode: 0o700)
    Master::Ledger.new(dir: mission).record(tool: "read", target: "mission.rb", ok: true)

    status, = dispatch("dmesg", "--mission", id)
    assert_equal 0, status
    assert_includes @io.string, "target=mission.rb"

    @io.truncate(0)
    @io.rewind
    status, error = dispatch("dmesg", "--mission", "b" * 32)
    assert_equal Master::EXIT_CODES.fetch("REFUSED"), status
    assert_includes error, "mission not found"
    refute_includes @io.string, "mission.rb"
  end

  def test_dmesg_reports_rotated_and_interrupted_journals_without_hiding_events
    path = File.join(@dir, "receipts.jsonl")
    File.write("#{path}.1", JSON.generate(id: "r1", tool: "read", target: "old", ok: true,
                                         at: "2026-12-20T00:00:00Z") + "\n", perm: 0o600)
    File.write(path, JSON.generate(id: "r2", tool: "read", target: "new", ok: true,
                                   at: "2026-12-20T00:01:00Z") + "\n{\"id\":", perm: 0o600)

    status, error = dispatch("dmesg")
    assert_equal Master::EXIT_CODES.fetch("INCONCLUSIVE"), status
    assert_includes @io.string, "target=old"
    assert_includes @io.string, "target=new"
    assert_includes error, "interrupted receipt tail"
  end

  def test_dmesg_follow_emits_appends
    stop = false
    io = StringIO.new
    dmesg = Master::Dmesg.new(base: @dir, io: io, sleeper: ->(_seconds) { sleep 0.01 })
    thread = Thread.new { dmesg.run(["--follow"], stop: -> { stop }) }
    sleep 0.05
    Master::Ledger.new(dir: @dir).record(tool: "read", target: "followed", ok: true)
    sleep 0.1
    stop = true
    thread.join(2)

    assert_includes io.string, "target=followed"
  end

  def test_dmesg_usage_and_empty_ledger
    status, error = dispatch("dmesg", "--invented")
    assert_equal Master::EXIT_CODES.fetch("REFUSED"), status
    assert_includes error, "usage: master dmesg"

    @io.truncate(0)
    @io.rewind
    status, error = dispatch("dmesg")
    assert_equal 0, status
    assert_empty @io.string
    assert_equal "master0: PASS 0 events\n", error
  end

  def test_render_toolkit_reads_the_report_surface
    status, error = dispatch("render", "--toolkit")
    assert_equal 0, status
    assert_equal "render0: surface=dmesg canvas=#FFFFFF ink=#000000 rule=#D9D9D9 dim=#6B6B6B " \
                 "font=mono max_colors=2 decoration=none variants=1\n", @io.string
    assert_equal "master0: PASS toolkit manifest\n", error
    refute_includes @io.string, "\e["
  end

  def test_render_requires_the_toolkit_flag
    status, error = dispatch("render")
    assert_equal Master::EXIT_CODES.fetch("REFUSED"), status
    assert_includes error, "usage: master render --toolkit"
  end
end
