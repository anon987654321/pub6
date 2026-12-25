# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/fix_targets"

class TestRender < Minitest::Test
  class FakeTTY
    def tty? = true
    def write(*) = nil
  end

  def plain_output = StringIO.new

  def test_paint_needs_a_tty
    out = plain_output
    assert_equal "status", Master::Render.paint("status", "1", output: out, env: { "TERM" => "xterm" })
    refute out.string.include?("\e")
  end

  def test_paint_honours_no_color
    out = FakeTTY.new
    assert_equal "status", Master::Render.paint("status", "1", output: out, env: { "TERM" => "xterm", "NO_COLOR" => "1" })
  end

  def test_paint_honours_dumb_and_empty_terminals
    out = FakeTTY.new
    assert_equal "status", Master::Render.paint("status", "1", output: out, env: { "TERM" => "dumb" })
    assert_equal "status", Master::Render.paint("status", "1", output: out, env: {})
  end

  def test_paint_emits_one_closed_sgr_sequence
    out = FakeTTY.new
    assert_equal "\e[1mstatus\e[0m",
                 Master::Render.paint("status", "1", output: out, env: { "TERM" => "xterm-256color" })
  end

  def test_the_toolkit_still_reports_the_report_surface
    report = Master::Render.toolkit
    assert_includes report, "surface=dmesg"
    assert_includes report, "decoration=none"
  end
end
