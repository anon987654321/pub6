# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/receipts"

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
    assert_match(/\A\d{4}-\d{2}-\d{2}T[0-9:]+Z r1 read MASTER\/README\.md ok\n\z/, lines[0])
    assert_match(/\A\d{4}-\d{2}-\d{2}T[0-9:]+Z r2 run MASTER\/test fail exit=1 test_suite\n\z/, lines[1])
    assert_equal "master0: PASS 2 events\n", error
    refute_includes @io.string, "\e["
  end

  def test_dmesg_empty_ledger_is_a_zero_event_verdict
    status, error = dispatch("dmesg")
    assert_equal 0, status
    assert_empty @io.string
    assert_equal "master0: PASS 0 events\n", error
  end

  def test_dmesg_takes_no_arguments
    status, error = dispatch("dmesg", "extra")
    assert_equal Master::EXIT_CODES.fetch("REFUSED"), status
    assert_includes error, "usage: master dmesg"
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
