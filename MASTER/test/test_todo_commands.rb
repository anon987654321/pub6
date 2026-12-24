# frozen_string_literal: true

require "fileutils"
require "json"
require "stringio"
require "tmpdir"
require_relative "helper"

# `master todo` answers the ledger by gate. It is read-only and it refuses an
# argument it does not know instead of guessing what the operator meant.
class TestTodoCommands < Minitest::Test
  GATES = <<~YAML
    vocabulary:
      none: actionable here
      device: needs a device
    sections:
      Work: none
  YAML

  LEDGER = <<~MD
    # Ledger

    ## Work

    - [ ] Ready row.
    - [ ] `gated_row` — device
    - [x] Done row.
  MD

  def setup
    @root = Dir.mktmpdir("master-todo-commands-")
    @io = StringIO.new
    FileUtils.mkdir_p(File.join(@root, "MASTER", "data"))
    File.write(File.join(@root, "MASTER", "data", "todo_gates_root.yml"), GATES)
    write_ledger(LEDGER)
  end

  def teardown = FileUtils.rm_r(@root)

  def write_ledger(body, path: File.join(@root, "TODO.md")) = File.write(path, body)

  def cli = Master::CLI.new(root: @root, env: {}, io: @io, provider: nil, voice: nil)

  def test_the_summary_counts_open_done_and_ready_rows
    result = cli.todo([])

    assert_equal "PASS", result.status
    assert_includes @io.string, "2 open, 1 done; 1 ready on this host"
    assert_includes @io.string, "none: 1 open, 1 done"
  end

  def test_an_unknown_argument_is_refused_with_the_usage_line
    result = cli.todo(["--everything"])

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "usage: master todo"
  end

  def test_an_unknown_gate_names_the_gates_it_knows
    result = cli.todo(["--gate", "moon"])

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "unknown gate: moon"
    assert_includes result.reason, "device"
  end

  def test_json_prints_one_schema_version_and_every_row_without_a_log_prefix
    cli.todo(["--json"])

    document = JSON.parse(@io.string)
    assert_equal 1, document.fetch("schema")
    assert_equal %w[ready-row gated_row done-row], document.fetch("rows").map { |row| row.fetch("id") }
    assert_equal ["none", "device", "none"], document.fetch("rows").map { |row| row.fetch("gate") }
  end

  def test_a_nested_ledger_is_counted_and_an_ungated_row_fails_the_total
    nested = File.join(@root, "RAILS", "TODO.md")
    FileUtils.mkdir_p(File.dirname(nested))
    write_ledger("## Work\n\n- [ ] `nested_row` — device\n", path: nested)

    assert_equal "PASS", cli.todo(["--all"]).status
    write_ledger("# Ledger\n\n## Unmapped\n\n- [ ] A row with no gate.\n", path: nested)

    result = cli.todo(["--all"])
    assert_equal "FAIL", result.status
    assert_includes result.reason, "1 ungated"
  end
end
