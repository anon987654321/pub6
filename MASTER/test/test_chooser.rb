# frozen_string_literal: true

require_relative "helper"

class TestChooser < Minitest::Test
  include TestHelpers

  def rows
    [Master::Chooser::Row.new(label: "MASTER", detail: "12 files", value: "MASTER"),
     Master::Chooser::Row.new(label: "RAILS", detail: "3901 files", value: "RAILS")]
  end

  def chooser(keys, env: { "TERM" => "xterm-256color" }, tty: true)
    terminal = FakeTerminal.new(keys, tty: tty)
    [Master::Chooser.new(title: "repair", rows: rows, input: terminal, output: terminal, env: env), terminal]
  end

  def test_enter_takes_the_first_row
    picker, terminal = chooser(["\r"])

    assert_equal "MASTER", picker.choose
    assert_includes terminal.written, "repair"
    assert_includes terminal.written, "12 files"
  end

  def test_j_moves_down_and_enter_takes_the_second_row
    picker, = chooser(["j", "\r"])

    assert_equal "RAILS", picker.choose
  end

  def test_arrows_move_and_wrap_in_both_directions
    picker, = chooser(["\e", "[", "B", "j", "k", "k", "\r"])

    assert_equal "MASTER", picker.choose
  end

  def test_a_digit_jumps_to_that_row
    picker, = chooser(["2", "\r"])

    assert_equal "RAILS", picker.choose
  end

  def test_q_quits_without_a_value
    picker, terminal = chooser(["q"])

    assert_nil picker.choose
    assert terminal.written.end_with?("\n")
  end

  def test_no_rows_returns_nil_without_reading
    terminal = FakeTerminal.new(["\r"])
    picker = Master::Chooser.new(title: "repair", rows: [], input: terminal, output: terminal, env: {})

    assert_nil picker.choose
    assert_empty terminal.written
  end

  def test_a_dumb_terminal_gets_numbered_rows
    picker, terminal = chooser(["2"], env: { "TERM" => "dumb" })

    assert_equal "RAILS", picker.choose
    assert_includes terminal.written, "1. MASTER  12 files"
    assert_includes terminal.written, "2. RAILS  3901 files"
    refute_includes terminal.written, "\e["
  end

  def test_non_tty_output_gets_plain_numbered_rows
    picker, terminal = chooser(["2"], tty: false)

    assert_equal "RAILS", picker.choose
    assert_includes terminal.written, "1. MASTER  12 files"
    assert_includes terminal.written, "2. RAILS  3901 files"
    refute_includes terminal.written, "\e["
  end

  def test_numbered_rows_default_to_the_first_and_quit_on_q
    picker, = chooser([""], env: { "TERM" => "dumb" })
    assert_equal "MASTER", picker.choose

    quitting, = chooser(["q"], env: { "TERM" => "dumb" })
    assert_nil quitting.choose
  end

  def test_no_colour_when_the_caller_asks_for_none
    picker, terminal = chooser(["\r"], env: { "TERM" => "xterm-256color", "NO_COLOR" => "1" })

    picker.choose
    refute_includes terminal.written, "\e[7m"
    refute_includes terminal.written, "\e[1m"
  end

  def test_the_selected_row_is_painted_and_redrawn_in_place
    picker, terminal = chooser(["j", "\r"])

    picker.choose
    assert_includes terminal.written, "\e[7m"
    assert_includes terminal.written, "\e[5A"
  end
end
