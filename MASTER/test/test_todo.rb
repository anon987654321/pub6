# frozen_string_literal: true

require_relative "helper"

# MASTER/TODO.md is a ledger: every open row resolves to the environment it
# waits for, and only the ungated rows are work a development host can start.
class TestTodo < Minitest::Test
  GATES = <<~YAML
    vocabulary:
      none: actionable here
      device: needs a device
      ears: needs listening
      operator: needs a decision
    sections:
      Work: none
    overrides:
      named_row: operator
  YAML

  TODO = <<~MD
    # Ledger

    ## Work

    - [ ] Keep the detectors green.
    - [ ] `named_row` — device
    - [x] MN-001 — Done thing.

    ### Narrow

    - [ ] `narrow_row` — ears

    ```
    - [ ] fenced rows are examples, not work
    ```
  MD

  def setup
    @dir = Dir.mktmpdir("master-todo-")
    @todo = File.join(@dir, "TODO.md")
    @gates = File.join(@dir, "todo_gates.yml")
    File.write(@todo, TODO)
    File.write(@gates, GATES)
  end

  def teardown = FileUtils.rm_r(@dir)

  def ledger(todo: TODO, gates: GATES)
    File.write(@todo, todo)
    File.write(@gates, gates)
    Master::Todo.new(todo_path: @todo, gates_path: @gates)
  end

  def test_rows_carry_a_stable_id_and_skip_fenced_examples
    rows = ledger.rows
    assert_equal %w[keep-the-detectors-green named_row MN-001 narrow_row], rows.map(&:id)
    assert_equal [5, 6, 7, 11], rows.map(&:line)
  end

  def test_an_override_wins_over_an_inline_gate_and_a_section_supplies_the_rest
    rows = ledger.rows.to_h { |row| [row.id, row] }
    assert_equal %w[operator override], [rows.fetch("named_row").gate, rows.fetch("named_row").origin]
    assert_equal %w[none section], [rows.fetch("keep-the-detectors-green").gate, rows.fetch("keep-the-detectors-green").origin]
    assert_equal %w[ears declared], [rows.fetch("narrow_row").gate, rows.fetch("narrow_row").origin]
  end

  def test_ready_lists_only_open_rows_this_host_can_act_on
    assert_equal %w[keep-the-detectors-green], ledger.ready.map(&:id)
    assert_equal %w[narrow_row], ledger.gate("ears").map(&:id)
    assert_equal({ open: 1, done: 1 }, ledger.summary.fetch("none"))
  end

  def test_the_command_archives_a_repeated_root_row_and_keeps_its_owner
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), TODO)
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), GATES)
    File.write(@todo, <<~MD)
      # Root

      - [ ] Keep the detectors green.
      - [ ] A root-only idea nobody owns.
    MD
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    capture_io { status = cli.dispatch(%w[todo --archive]) }

    assert_equal 0, status
    assert_includes io.string, "archived 1 root rows"
    root = File.read(@todo)
    refute_includes root, "Keep the detectors green"
    assert_includes root, "root-only idea"
    archived = File.read(File.join(@dir, "MASTER", "TODO.archive.md"))
    assert_includes archived, "- [ ] Keep the detectors green. — moved: MASTER/TODO.md (line 5, open there)"
    assert_includes File.read(File.join(@dir, "MASTER", "TODO.md")), "Keep the detectors green"
  end

  def test_a_ledger_falls_back_to_its_default_gate
    ledger = self.ledger(todo: "- [ ] Nobody named me.\n", gates: "vocabulary:\n  operator: decide\ndefault: operator\n")

    assert_equal "operator", ledger.open_rows.first.gate
    assert_empty ledger.audit
  end

  def test_a_ledger_with_an_ungated_row_fails_the_repository_count
    FileUtils.rm_f(@todo)
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), "## Work\n\n- [ ] Nobody gated me.\n")
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), "vocabulary:\n  none: here\n")
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --all]) }

    assert_equal 1, status
    assert_includes err, "FAIL 1 open across 1 TODO files; 0 ready on this host; 1 ungated"
  end

  def test_the_command_reads_the_gates_beside_the_ledger
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), "vocabulary:\n  operator: decide\ndefault: operator\n")
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), "## Work\n\n- [ ] Keep the detectors green.\n")
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    capture_io { status = cli.dispatch(%w[todo --all]) }

    assert_equal 0, status
    assert_includes io.string, "TODO.md: 3 open, 0 ungated, 0 ready"
  end

  def test_audit_passes_when_every_open_row_resolves
    assert_empty ledger.audit
  end

  def test_audit_names_an_ungated_row
    broken = "#{TODO}\n## Unmapped\n\n- [ ] Nothing claims this section.\n"
    problems = ledger(todo: broken).audit
    assert_equal 1, problems.size
    assert_match(/open row has no gate: nothing-claims-this-section/, problems.first)
  end

  def test_audit_names_an_unknown_inline_gate_and_a_stale_override
    broken = TODO.sub("— ears", "— wibble")
    problems = ledger(todo: broken, gates: GATES.sub("named_row: operator", "gone_row: operator")).audit
    assert_includes problems, "line 11: unknown gate \"wibble\" on narrow_row"
    assert_includes problems, "override names a row that no longer exists: gone_row"
  end

  def test_audit_names_an_unknown_gate_in_the_map
    problems = ledger(gates: GATES.sub("Work: none", "Work: moonlight")).audit
    assert_includes problems, "unknown gate in data/todo_gates.yml: moonlight"
  end

  def test_a_wrapped_row_keeps_the_gate_it_names_on_its_last_line
    wrapped = <<~MD
      ## Work

      - [ ] Measure a cost receipt.
        The live half stays behind the gate it names. — device
      - [ ] Keep the detectors green.
    MD
    rows = ledger(todo: wrapped).open_rows

    assert_equal %w[measure-a-cost-receipt keep-the-detectors-green], rows.map(&:id)
    assert_equal "device", rows.first.gate
    assert_equal "declared", rows.first.origin
    assert_empty ledger(todo: wrapped, gates: GATES.sub("overrides:\n  named_row: operator", "overrides: {}")).audit
  end

  def test_a_wrapped_row_that_names_no_gate_still_falls_back_to_its_section
    wrapped = "## Work\n\n- [ ] A long row.\n  Its reason continues here.\n"
    row = ledger(todo: wrapped).open_rows.first

    assert_equal "none", row.gate
    assert_equal "section", row.origin
  end

  def test_the_command_names_a_root_row_its_owner_ledger_already_carries
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), TODO)
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), GATES)
    File.write(@todo, <<~MD)
      # Root

      - [ ] Keep the detectors green.
      - [ ] A root-only idea nobody owns.
    MD
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --duplicates]) }

    assert_equal 0, status
    assert_includes io.string, "line 3: Keep the detectors green. -> MASTER/TODO.md (line 5)"
    refute_includes io.string, "root-only"
    assert_includes err, "PASS 1 root rows repeat a row another ledger owns"
  end

  def test_the_command_counts_every_todo_file_under_the_root
    FileUtils.rm_f(@todo)
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    FileUtils.mkdir_p(File.join(@dir, "RAILS"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), TODO)
    File.write(File.join(@dir, "RAILS", "TODO.md"), TODO)
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --all]) }

    assert_equal 0, status
    assert_includes err, "PASS 6 open across 2 TODO files; 2 ready on this host"
    assert_includes io.string, "none: 2 open, 2 done"
    assert_includes io.string, "operator: 2 open, 0 done"
  end

  def test_the_command_reports_ready_rows_and_passes_the_audit
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "TODO.md"), TODO)
    File.write(File.join(@dir, "MASTER", "data", "todo_gates.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --audit]) }
    assert_equal 0, status
    assert_includes err, "PASS 3 open rows all resolve to a gate"

    io.truncate(0)
    io.rewind
    _, err = capture_io { status = cli.dispatch(%w[todo --ready]) }
    assert_equal 0, status
    assert_includes io.string, "keep-the-detectors-green (line 5)"
    assert_includes err, "PASS 1 row ready on this host"
    refute_includes io.string, "named_row"

    io.truncate(0)
    io.rewind
    _, err = capture_io { status = cli.dispatch(%w[todo --gate moonlight]) }
    assert_equal 3, status
    assert_includes err, "unknown gate: moonlight"
  end
end
