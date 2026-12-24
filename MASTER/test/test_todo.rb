# frozen_string_literal: true

require "open3"
require "rbconfig"
require_relative "helper"

# TODO.md at the repository root is a ledger: every open row resolves to the
# environment it waits for, and only the ungated rows are work a development
# host can start.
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

  def test_the_command_reads_the_utf8_ledger_without_a_locale
    root = File.expand_path("../..", __dir__)
    output, status = Open3.capture2e({ "LC_ALL" => "C", "RUBYOPT" => nil }, RbConfig.ruby,
                                     File.join(root, "MASTER", "bin", "master"), "todo", chdir: root)
    assert status.success?, output
    assert_match(/^master0: PASS /, output)
  end

  def test_a_gate_on_a_continuation_line_binds_the_whole_row
    wrapped = <<~MD
      # Ledger

      ## Work

      - [ ] A row that wraps onto a second line
        and names its environment there. — device
    MD

    rows = ledger(todo: wrapped).rows
    assert_equal 1, rows.size
    assert_equal "device", rows.first.gate, "the gate on the continuation line governs the row"
    assert_includes rows.first.title, "names its environment there."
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

  def test_a_ledger_falls_back_to_its_default_gate
    ledger = self.ledger(todo: "- [ ] Nobody named me.\n", gates: "vocabulary:\n  operator: decide\ndefault: operator\n")

    assert_equal "operator", ledger.open_rows.first.gate
    assert_empty ledger.audit
  end

  def test_a_ledger_with_an_ungated_row_fails_the_repository_count
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(@todo, "## Work\n\n- [ ] Nobody gated me.\n")
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), "vocabulary:\n  none: here\n")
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
    assert_includes problems, "unknown gate in todo_gates.yml: moonlight"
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

  def test_the_command_counts_every_todo_file_under_the_root
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    FileUtils.mkdir_p(File.join(@dir, "RAILS"))
    File.write(@todo, TODO)
    File.write(File.join(@dir, "RAILS", "TODO.md"), TODO)
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --all]) }

    assert_equal 0, status
    assert_includes err, "PASS 6 open across 2 TODO files; 2 ready on this host"
    assert_includes io.string, "RAILS/TODO.md: 3 open, 0 ungated, 1 ready"
    assert_includes io.string, "none: 2 open, 2 done"
    assert_includes io.string, "operator: 2 open, 0 done"
  end

  def test_an_ungated_row_in_a_tree_ledger_fails_the_repository_count
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    FileUtils.mkdir_p(File.join(@dir, "RAILS"))
    File.write(@todo, TODO)
    File.write(File.join(@dir, "RAILS", "TODO.md"), "## Unmapped\n\n- [ ] Nobody gated me.\n")
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --all]) }

    assert_equal 1, status
    assert_includes err, "FAIL 4 open across 2 TODO files; 1 ready on this host; 1 ungated"
    assert_includes io.string, "RAILS/TODO.md: 1 open, 1 ungated, 0 ready"
  end

  def test_section_counts_separate_open_and_done_rows
    body = <<~MD
      # Ledger

      ## Work
      - [ ] One open row here.
      - [x] One done row here.

      ### Narrow
      - [ ] Another open row here.
    MD

    counts = ledger(todo: body).section_counts
    assert_equal({ open: 1, done: 1 }, counts["Work"])
    assert_equal({ open: 1, done: 0 }, counts["Narrow"])
  end

  def test_duplicates_finds_rows_that_restate_the_same_work
    body = <<~MD
      # Ledger

      ## Work
      - [ ] Verify native startup and restore the retained release.
      - [ ] Restore the retained release and verify native startup.

      ## Council
      - [ ] Verify native startup and restore the retained release.
    MD

    pairs = ledger(todo: body).duplicates(threshold: 0.99)
    assert_equal 3, pairs.size, "the same three rows make three pairs"
    assert(pairs.all? { |score, _, _| score == 1.0 })
  end

  def test_duplicates_ignores_distinct_work
    body = <<~MD
      # Ledger

      - [ ] Replace the fixed pass time with evidence-driven convergence.
      - [ ] Persist a run-scoped receipt before every blocking operation.
    MD

    assert_empty ledger(todo: body).duplicates(threshold: 0.8)
  end

  def test_duplicates_skips_titles_too_short_to_judge
    body = <<~MD
      # Ledger

      - [ ] Fix it now.
      - [ ] Fix it now.
    MD

    assert_empty ledger(todo: body).duplicates(threshold: 0.99), "a short title matches everything"
  end

  def test_kind_counts_read_the_chapter_not_the_tree_named_subheading
    body = <<~MD
      # Ledger

      ## Cross-tree council
      ### MASTER — 50 rounds
      - [ ] One review row.
      - [ ] Another review row.

      ## MASTER
      ### Current priorities
      - [ ] One product row.
    MD

    counts = ledger(todo: body).kind_counts
    assert_equal 2, counts["review"]
    assert_equal 1, counts["work"]
  end

  def test_audit_flags_a_row_that_repeats_another
    body = <<~MD
      # Ledger

      ## Work
      - [ ] Verify native startup and restore the retained release.
      - [ ] Restore the retained release and verify native startup.
    MD

    problems = ledger(todo: body).audit
    assert(problems.any? { |problem| problem.include?("repeats line") }, problems.inspect)
  end

  def test_the_repository_has_one_ledger_at_the_root
    root = File.expand_path("../..", __dir__)
    tracked, status = Open3.capture2("git", "-C", root, "ls-files", "-z")
    assert status.success?, "git ls-files failed"

    ledgers = tracked.split("\0").select { |path| path.match?(%r{\A(?:.*/)?TODO\.md\z}) }
    assert_equal ["TODO.md"], ledgers, "the backlog is one file at the repository root"
  end

  def test_close_removes_the_ledger_only_when_every_row_is_done
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), GATES)
    path = File.join(@dir, "TODO.md")
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    File.write(path, "## Work\n\n- [ ] Still open and gated.\n")
    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --close]) }
    assert_equal 3, status
    assert_includes err, "refused: 1 open row"
    assert File.exist?(path), "an open row keeps the ledger"

    File.write(path, "## Work\n\n- [x] Finished row here.\n")
    io.truncate(0)
    io.rewind
    _, err = capture_io { status = cli.dispatch(%w[todo --close]) }
    assert_equal 0, status
    assert_includes err, "removed TODO.md"
    refute File.exist?(path), "a complete ledger is removed"
  end

  def test_the_command_reports_sections_and_duplicates_without_merging
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), GATES)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --sections]) }
    assert_equal 0, status
    assert_includes io.string, "Work: 2 open, 1 done"
    assert_includes io.string, "work: 3 open"
    assert_includes err, "PASS 2 sections; 3 open rows"

    io.truncate(0)
    io.rewind
    _, err = capture_io { status = cli.dispatch(%w[todo --duplicates 0.9]) }
    assert_equal 0, status
    assert_includes err, "reported, not merged"
  end
  # A review campaign writes one row per topic and repeats the acceptance
  # sentence. The merge keeps every topic and quotes the acceptance once.
  FAMILY_ACCEPTANCE = "define a falsifiable acceptance criterion, exercise positive and negative " \
                      "fixtures, record baseline and revision-bound result; consolidate overlapping cases."
  # GATES names an override for a row these fixtures do not have, so the
  # flatten fixtures carry their own map.
  FLATTEN_GATES = <<~YAML
    vocabulary:
      none: actionable here
      device: needs a device
    sections:
      Work: none
  YAML

  def family_ledger(topics, acceptance: FAMILY_ACCEPTANCE, family: "AE-BIZ", prefix: "## Work")
    rows = topics.each_with_index.map { |topic, index| "- [ ] #{family}-#{format('%02d', index + 1)} — #{topic}: #{acceptance}" }
    "# Ledger\n\n#{prefix}\n\n#{rows.join("\n")}\n"
  end

  def ledger_cli(body)
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), FLATTEN_GATES)
    File.write(File.join(@dir, "TODO.md"), body)
    Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: @dir, env: {})
  end

  def test_flatten_merges_a_template_family_and_keeps_every_topic
    topics = %w[comprehension pricing activation retention]
    body = family_ledger(topics)
    current = ledger(todo: body, gates: FLATTEN_GATES)
    groups = current.flatten_candidates

    assert_equal 1, groups.size
    assert_equal 4, groups.first.size
    merged = current.flattened_text(groups)

    topics.each { |topic| assert_includes merged, topic, "topic #{topic} survives the merge" }
    assert_includes merged, "acceptance for every topic: #{FAMILY_ACCEPTANCE}"
    assert_equal 1, merged.scan(/^- \[ \]/).size, "four rows become one"

    File.write(@todo, merged)
    after = Master::Todo.new(todo_path: @todo, gates_path: @gates)
    assert_empty after.audit
    assert_equal 1, after.open_rows.size
    assert_equal "none", after.open_rows.first.gate, "the merged row keeps the section gate"
  end

  def test_flatten_leaves_rows_whose_acceptance_differs
    body = <<~MD
      # Ledger

      ## Work

      - [ ] AE-BIZ-01 — comprehension: measure recall with five operators.
      - [ ] AE-BIZ-02 — pricing: measure margin with five operators.
      - [ ] AE-BIZ-03 — activation: measure signup with five operators.
      - [ ] AE-BIZ-04 — retention: measure return with five operators.
    MD

    assert_empty ledger(todo: body).flatten_candidates, "a differing tail is not a template"
  end

  def test_flatten_refuses_a_family_that_declares_its_own_gate
    body = family_ledger(%w[a b c d]).sub("- [ ] AE-BIZ-02 — b: #{FAMILY_ACCEPTANCE}", "- [ ] AE-BIZ-02 — b: #{FAMILY_ACCEPTANCE} — device")

    assert_empty ledger(todo: body).flatten_candidates, "an inline gate outranks the section and blocks the merge"
  end

  def test_flatten_refuses_a_family_below_its_minimum_and_a_wrapped_member
    assert_empty ledger(todo: family_ledger(%w[a b c])).flatten_candidates, "three rows are not a campaign"

    wrapped = family_ledger(%w[a b c d]).sub("- [ ] AE-BIZ-02 — b: #{FAMILY_ACCEPTANCE}", "- [ ] AE-BIZ-02 — b: #{FAMILY_ACCEPTANCE}\n  continued here")
    assert_empty ledger(todo: wrapped).flatten_candidates, "a wrapped member would leave its second line behind"
  end

  def test_the_command_reports_a_flatten_plan_and_writes_only_when_asked
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), FLATTEN_GATES)
    path = File.join(@dir, "TODO.md")
    body = family_ledger(%w[comprehension pricing activation retention])
    File.write(path, body)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --flatten]) }
    assert_equal 0, status
    assert_includes err, "merging saves 3 rows; nothing written"
    assert_equal body, File.read(path), "a plan writes nothing"

    io.truncate(0)
    io.rewind
    _, err = capture_io { status = cli.dispatch(%w[todo --flatten --write]) }
    assert_equal 0, status
    assert_includes err, "4 open rows became 1"
    assert_equal 1, File.read(path).scan(/^- \[ \]/).size
  end

  def test_flatten_restores_the_ledger_when_the_row_count_does_not_fall
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), GATES)
    path = File.join(@dir, "TODO.md")
    body = family_ledger(%w[comprehension pricing activation retention])
    File.write(path, body)
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: @dir, env: {})

    # A group whose member lines do not hold the rows cannot remove them, so the
    # count does not fall and the command must put the file back.
    phantom = Master::Todo::Group.new(family: "AE-BIZ", section: "Work",
                                      rows: Array.new(4) { |index| Master::Todo::Row.new(id: "x", title: "AE-BIZ-0#{index + 1} — t: #{FAMILY_ACCEPTANCE}", state: " ", line: index + 1) },
                                      topics: %w[a b c d], acceptance: FAMILY_ACCEPTANCE)
    original = Master::Todo.instance_method(:flatten_candidates)
    Master::Todo.define_method(:flatten_candidates) { [phantom] }
    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --flatten --write]) }
    assert_equal 3, status
    assert_includes err, "flatten refused"
    assert_equal body, File.read(path), "a refused flatten restores the ledger"
  ensure
    Master::Todo.define_method(:flatten_candidates, original) if original
  end
  ARCHIVE_TODO = <<~MD
    # Ledger

    ## Work

    - [ ] Keep the detectors green.
    - [x] Finish the parity check.

    ## Finished campaign

    ### Round one

    - [x] Round one closed.
    - [x] Round one evidence recorded.

    ## Live campaign

    ### Round two

    - [ ] Round two still waits.
    - [x] Round two first step.
  MD

  # The archive fixtures use a default gate so a new section needs no entry.
  ARCHIVE_GATES = <<~YAML
    vocabulary:
      none: actionable here
    default: none
  YAML

  def archive_cli
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), ARCHIVE_GATES)
    File.write(File.join(@dir, "TODO.md"), ARCHIVE_TODO)
    @cli_io = StringIO.new
    Master::CLI.new(io: @cli_io, provider: nil, voice: nil, root: @dir, env: {})
  end

  def test_archive_plan_names_only_sections_without_open_rows
    cli = archive_cli
    _, err = capture_io { cli.dispatch(%w[todo --archive]) }

    assert_includes @cli_io.string, "Finished campaign: 2 done rows"
    refute_includes @cli_io.string, "Live campaign", "a section with an open row stays"
    assert_includes err, "archiving moves 2 done rows; nothing written"
    assert_equal ARCHIVE_TODO, File.read(File.join(@dir, "TODO.md"))
    refute File.exist?(File.join(@dir, "TODO.archive.md"))
  end

  def test_archive_write_moves_the_section_and_keeps_the_live_rows
    cli = archive_cli
    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --archive --write]) }

    assert_equal 0, status
    assert_includes err, "archived 2 done rows in 1 sections"
    live = File.read(File.join(@dir, "TODO.md"))
    archived = File.read(File.join(@dir, "TODO.archive.md"))
    assert_includes archived, "## Finished campaign"
    assert_includes archived, "Round one evidence recorded."
    refute_includes live, "Finished campaign"
    assert_includes live, "## Live campaign", "a live section stays with its open row"
    assert_includes live, "Round two first step.", "a done row beside an open row stays"
    assert_equal 2, archived.scan(/^- \[x\]/).size
  end

  def test_archive_and_flatten_leave_the_same_topic_set
    cli = archive_cli
    before = File.read(File.join(@dir, "TODO.md")).scan(/^- \[( |x)\] (.+)$/).map(&:last).sort
    capture_io { cli.dispatch(%w[todo --archive --write]) }
    after = [File.read(File.join(@dir, "TODO.md")), File.read(File.join(@dir, "TODO.archive.md"))]
           .flat_map { |text| text.scan(/^- \[( |x)\] (.+)$/).map(&:last) }.sort

    assert_equal before, after, "archive moves rows, it does not edit them"
  end

  def test_archive_refuses_when_the_archive_does_not_gain_the_rows
    cli = archive_cli
    path = File.join(@dir, "TODO.archive.md")
    original = Master::TodoCommands.instance_method(:archive_appended)
    Master::TodoCommands.define_method(:archive_appended) { |text, _blocks, _moved| "#{text}\nno rows here\n" }
    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --archive --write]) }

    assert_equal 3, status
    assert_includes err, "archive refused"
    assert_equal ARCHIVE_TODO, File.read(File.join(@dir, "TODO.md"))
    refute File.exist?(path), "a refused archive leaves no file behind"
  ensure
    Master::TodoCommands.define_method(:archive_appended, original) if original
  end
  def test_archive_takes_a_finished_round_out_of_a_live_campaign
    body = <<~MD
      # Ledger

      ## Live campaign

      - [ ] Campaign still waits.

      ### Finished round

      - [x] Round one closed.

      ### Live round

      - [ ] Round two still waits.
    MD
    FileUtils.mkdir_p(File.join(@dir, "MASTER", "data"))
    File.write(File.join(@dir, "MASTER", "data", "todo_gates_root.yml"), ARCHIVE_GATES)
    File.write(File.join(@dir, "TODO.md"), body)
    cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: @dir, env: {})

    status = nil
    _, err = capture_io { status = cli.dispatch(%w[todo --archive --write]) }

    assert_equal 0, status
    assert_includes err, "archived 1 done rows"
    live = File.read(File.join(@dir, "TODO.md"))
    archived = File.read(File.join(@dir, "TODO.archive.md"))
    assert_includes archived, "### Finished round"
    refute_includes live, "### Finished round"
    assert_includes live, "## Live campaign"
    assert_includes live, "### Live round"
  end
  # A campaign can number its rows after a code rather than a tree, so the
  # family prefix may carry digits.
  def test_flatten_merges_a_family_whose_prefix_carries_digits
    cli = ledger_cli(<<~MD)
      # Ledger

      ## Work

      - [ ] HM100-63 — chord resampling: verify rights-cleared inputs, click-free boundaries and deterministic export; compare baseline and candidate.
      - [ ] HM100-64 — pitch-stable stretch: verify rights-cleared inputs, click-free boundaries and deterministic export; compare baseline and candidate.
      - [ ] HM100-65 — gated width: verify rights-cleared inputs, click-free boundaries and deterministic export; compare baseline and candidate.
      - [ ] HM100-66 — transient shaping: verify rights-cleared inputs, click-free boundaries and deterministic export; compare baseline and candidate.
    MD

    _, err = capture_io { cli.dispatch(%w[todo --flatten --write]) }

    assert_includes err, "merged 4 rows into 1 families"
    merged = File.read(File.join(@dir, "TODO.md"))
    assert_equal 1, merged.scan(/^- \[ \]/).size
    assert_includes merged, "HM100-63..66", "the merged row keeps the id range"
    %w[chord\ resampling pitch-stable\ stretch gated\ width transient\ shaping].each do |topic|
      assert_includes merged, topic.tr("\\", "")
    end
  end
end
