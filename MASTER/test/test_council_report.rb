# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/council_report"

class TestCouncilReport < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    @session = Master::Ledger.new
    @io = StringIO.new
    @report = Master::CouncilReport.new(base: File.join(@root, "absent"), root: @root,
                                        session: @session, env: {}, io: @io)
  end

  def teardown = FileUtils.remove_entry(@root)

  def run_report(*args)
    @io.truncate(0)
    @io.rewind
    code = @report.run(args)
    [code, JSON.parse(@io.string)]
  end

  def test_full_roster_replays_recorded_names_models_and_peer_reply
    @session.record(tool: "council_patch", target: "RAILS", ok: true,
      output: JSON.generate(roster: {
        specialists: { "Typographer" => "local:a", "J Dilla Theorist" => "local:b" },
        proposals: { "Typographer" => ["Widen the measure"] },
        critiques: [{ "J Dilla Theorist" => { "Typographer" => "Give the composition some swing" } }]
      }))
    code, result = run_report("last", "dialogue", "--session")
    assert_equal 0, code
    events = result.fetch("reviews").first.dig("judgment", "events")
    assert_equal ["Typographer", "J Dilla Theorist"], events.map { |event| event.fetch("specialist") }
    assert_equal ["local:a", "local:b"], events.map { |event| event.fetch("model") }
    assert_equal "Typographer", events.last.fetch("subject")
    assert_equal "Give the composition some swing", events.last.fetch("content")
  end

  def test_interrupted_roster_stages_remain_replayable_after_closing_receipt
    started = Master::Council.record_stage(@session, target: "lead", stage: "proposals requested")
    proposal = Master::Council.record_stage(@session, target: "local:a", stage: "persona proposal",
      run: started.id, specialists: { "Typographer" => "local:a" }, proposals: { "Typographer" => ["Widen the measure"] })
    final = @session.record(tool: "council", target: "lead", ok: false,
      output: JSON.generate(review_run: started.id, status: "INCONCLUSIVE", reason: "operator interrupted"))
    %w[all last].each do |selector|
      _, result = run_report(selector, "dialogue", "--session")
      rows = result.fetch("reviews")
      assert_equal [proposal.id, final.id], rows.map { |row| row.fetch("receipt") }
      assert_equal "Widen the measure", rows.first.dig("judgment", "events", 0, "content")
      assert_equal "INCONCLUSIVE", rows.last.dig("judgment", "status")
    end
    _, selected = run_report(proposal.id, "dialogue", "--session")
    assert_equal "Widen the measure", selected.fetch("reviews").last.dig("judgment", "events", 0, "content")
  end

  def test_no_records_is_inconclusive_without_creating_state
    code, result = run_report("--session")
    assert_equal 2, code
    assert_equal "INCONCLUSIVE", result.fetch("status")
    refute File.exist?(File.join(@root, "absent"))
  end

  def test_linked_synthesis_preserves_dissent_and_original_proposal
    first = @session.record(tool: "council", target: "lead", ok: true,
      output: JSON.generate(proposals: { design: ["Remove the panel"] }, distinct_models: 1))
    second = @session.record(tool: "council", target: "lead", ok: true,
      output: JSON.generate(basis: first.id, synthesis: { proposal: "Keep one control" },
                            votes: { safety: { decision: "REJECT", reason: "Recovery missing" } }, qualified: []))
    @session.record(tool: "read", target: "unrelated", ok: true, output: "private source")
    code, index = run_report("--session")
    assert_equal 0, code
    assert_equal [first.id, second.id], index.fetch("reviews").map { |r| r.fetch("receipt") }
    code, result = run_report("last", "--session")
    assert_equal 0, code
    rows = result.fetch("reviews")
    assert_equal [first.id, second.id], rows.map { |r| r.fetch("receipt") }
    assert_equal 1, rows.first.dig("judgment", "distinct_models")
    assert_equal "REJECT", rows.last.dig("judgment", "votes", "safety", "decision")
    refute_includes @io.string, "private source"
    _, critique = run_report("last", "critiques", "--session")
    assert_equal "critiques", critique.fetch("reviews").first.fetch("missing_section")
    assert_equal "Recovery missing", critique.fetch("reviews").last.dig("judgment", "votes", "safety", "reason")
  end

  def test_chats_section_publishes_the_recorded_exchange
    @session.record(tool: "council_patch", target: "a.rb", ok: false,
      output: JSON.generate(models: { "Architect" => "local:a" },
                            votes: { "Architect" => { "decision" => "REJECT", "reason" => "fixture" } },
                            chats: { "Architect" => { "role" => "Architect", "model" => "local:a",
                                                      "system" => "be honest", "prompt" => "review this diff",
                                                      "reply" => "{\"decision\":\"REJECT\",\"reason\":\"fixture\"}" } }))
    @session.record(tool: "council_stage", target: "local:b", ok: false,
      output: JSON.generate(stage: "persona proposal", chat: { "role" => "Typographer", "model" => "local:b",
                                                               "system" => "be candid", "prompt" => "review layout",
                                                               "reply" => "{\"observation\":\"tighten\"}" }))
    code, result = run_report("all", "chats", "--session")
    assert_equal 0, code
    rows = result.fetch("reviews")
    chat = rows.first.dig("judgment", "chats", "Architect")
    assert_equal "local:a", chat.fetch("model")
    assert_equal "be honest", chat.fetch("system")
    assert_equal "review this diff", chat.fetch("prompt")
    assert_includes chat.fetch("reply"), "REJECT"
    stage_chat = rows.last.dig("judgment", "chat")
    assert_equal "Typographer", stage_chat.fetch("role")
    assert_equal "tighten", JSON.parse(stage_chat.fetch("reply")).fetch("observation")
  end

  def test_unclosed_stages_are_inspectable_without_claiming_completion
    started = Master::Council.record_stage(@session, target: "lead", stage: "proposals requested")
    proposed = Master::Council.record_stage(@session, target: "lead", stage: "proposals", run: started.id,
      candidates: { c1: { role: "design", proposal: "Keep one control" } })
    _, report = run_report("last", "dialogue", "--session")
    assert_equal [started.id, proposed.id], report.fetch("reviews").map { |r| r.fetch("receipt") }
    assert_equal "Keep one control", report.fetch("reviews").last.dig("judgment", "events", 0, "content")
    assert report.fetch("reviews").none? { |r| r.fetch("recorded_ok") }
    final = @session.record(tool: "council", target: "lead", ok: false,
      output: JSON.generate(review_run: started.id, status: "INCONCLUSIVE"))
    _, index = run_report("--session")
    assert_equal [final.id], index.fetch("reviews").map { |r| r.fetch("receipt") }
  end

  def test_dialogue_keeps_real_speakers_and_round_order
    @session.record(tool: "council", target: "lead", ok: true,
      output: JSON.generate(specialists: { design: "local:a", safety: "local:b" },
        candidates: { c1: { role: "design", proposal: "Keep one control" } },
        critiques: [{ safety: { c1: "Recovery is missing" } }, { safety: { c1: { decision: "REJECT", reason: "Recovery is missing" } } }], qualified: []))
    code, result = run_report("last", "dialogue", "--session")
    assert_equal 0, code
    events = result.fetch("reviews").first.dig("judgment", "events")
    assert_equal ["proposal", "peer critique", "ballot"], events.map { |event| event.fetch("stage") }
    assert_equal %w[local:a local:b local:b], events.map { |event| event.fetch("model") }
    assert_equal "Keep one control", events.first.fetch("content")
    assert_equal "REJECT", events.last.dig("content", "decision")
  end

  def test_legacy_proposals_and_synthesis_replay_with_recorded_speakers
    first = @session.record(tool: "council", target: "local:lead", ok: true,
      output: JSON.generate(specialists: { design: "local:a" },
        proposals: { design: ["Remove a panel", "Reuse one control"] }))
    @session.record(tool: "council", target: "local:lead", ok: true,
      output: JSON.generate(basis: first.id, synthesis: { proposal: "Reuse the remaining control" }))
    code, result = run_report("last", "dialogue", "--session")
    assert_equal 0, code
    proposals, synthesis = result.fetch("reviews").map { |row| row.dig("judgment", "events") }
    assert_equal ["Remove a panel", "Reuse one control"], proposals.map { |event| event.fetch("content") }
    assert_equal ["local:a", "local:a"], proposals.map { |event| event.fetch("model") }
    assert_equal "local:lead", synthesis.first.fetch("model")
    assert_equal first.id, synthesis.first.fetch("subject")
  end

  def test_dialogue_does_not_duplicate_indexed_proposals
    @session.record(tool: "council", target: "lead", ok: true,
      output: JSON.generate(proposals: { design: ["Keep one control"] },
        candidates: { c1: { role: "design", proposal: "Keep one control" } }))
    _, result = run_report("last", "dialogue", "--session")
    events = result.fetch("reviews").first.dig("judgment", "events")
    assert_equal 1, events.size
    assert_equal "c1", events.first.fetch("subject")
  end

  def test_text_dialogue_preserves_recorded_content_and_escapes_controls
    proposal = "Keep one control\n\e[31m"
    @session.record(tool: "council", target: "lead", ok: false,
      output: JSON.generate(specialists: { design: "local:a" },
        candidates: { c1: { role: "design", proposal: proposal } }))
    assert_equal 0, @report.run(%w[last dialogue --session --text])
    lines = @io.string.lines
    assert lines.all? { |line| line.start_with?("council0: ") }
    refute_includes @io.string, "\e"
    event = lines.filter_map do |line|
      JSON.parse(line.delete_prefix("council0: "))
    rescue JSON::ParserError
      nil
    end.find { |row| row["stage"] == "proposal" }
    assert_equal proposal, event.fetch("content")
    assert_equal "local:a", event.fetch("model")
    assert_equal @session.receipts.last.id, event.fetch("receipt")
  end

  def test_all_replays_each_review_once_and_retains_incomplete_verdicts
    first = @session.record(tool: "council", target: "lead", ok: true,
      output: JSON.generate(candidates: { c1: { role: "design", proposal: "Keep one control" } }))
    @session.record(tool: "read", target: "unrelated", ok: true, output: "private source")
    second = @session.record(tool: "council", target: "lead", ok: false,
      output: JSON.generate(basis: first.id, status: "INCONCLUSIVE", reason: "Reviewer unavailable"))
    third = @session.record(tool: "council_patch", target: "face", ok: false,
      output: "Patch changed during review")
    code, result = run_report("all", "dialogue", "--session")
    assert_equal 0, code
    rows = result.fetch("reviews")
    assert_equal [first.id, second.id, third.id], rows.map { |row| row.fetch("receipt") }
    assert_equal "Reviewer unavailable", rows[1].dig("judgment", "reason")
    assert_equal "INCONCLUSIVE", rows[1].dig("judgment", "status")
    assert_equal "no structured review recorded", rows[2].dig("judgment", "reason")
    assert_equal "Patch changed during review", rows[2].dig("judgment", "recorded_output")
    refute_includes @io.string, "private source"
  end

  def test_photographic_dialogue_preserves_observations_and_editorial_dissent
    rounds = { models: { photographer: "local:a" },
               first: { photographer: { decision: "KEEP", reason: "Strong gesture" } },
               final: { photographer: { decision: "REJECT", reason: "Clipped highlights" } } }
    @session.record(tool: "perceptual_review", target: "portrait.png", ok: false,
      output: JSON.generate(status: "INCONCLUSIVE", model: "local:editor",
        photographic_observation: { viewport: [1200, 800], observations: ["Direct gaze"] },
        editorial_council: rounds))
    @session.record(tool: "photographic_selection", target: "collection", ok: false,
      output: JSON.generate(rounds.merge(status: "INCONCLUSIVE", editorial_status: "NO_SELECTION", shortlist: [])))
    code, result = run_report("all", "dialogue", "--session")
    assert_equal 0, code
    observations, selection = result.fetch("reviews").map { |row| row.dig("judgment", "events") }
    assert_equal ["photographic observation", "photographic first", "photographic final"], observations.map { |row| row.fetch("stage") }
    assert_equal ["photographic first", "photographic final"], selection.map { |row| row.fetch("stage") }
    assert_equal "Clipped highlights", selection.last.dig("content", "reason")
    assert_equal "local:a", selection.last.fetch("model")
    assert_equal "REJECT", observations.last.dig("content", "decision")
  end

  def test_visual_record_excludes_source_replacements
    @session.record(tool: "visual_candidates", target: "face", ok: false,
      output: JSON.generate(selected_edits: { "face" => "source" }, selected: { selected: "c1" }))
    _, result = run_report("last", "--session")
    assert_equal "c1", result.fetch("reviews").first.dig("judgment", "selected", "selected")
    refute_includes @io.string, "selected_edits"
    assert_equal false, result.fetch("reviews").first.fetch("recorded_ok")
  end

  def test_incomplete_exchange_is_not_reported_as_completed_review
    @session.record(tool: "council", target: "lead", ok: false,
      output: JSON.generate(status: "INCONCLUSIVE", proposals: { design: ["Preserve original"] }, reason: "ballot unavailable"))
    _, result = run_report("last", "--session")
    row = result.fetch("reviews").first
    assert_equal false, row.fetch("recorded_ok")
    assert_equal "INCONCLUSIVE", row.dig("judgment", "status")
    assert_equal ["Preserve original"], row.dig("judgment", "proposals", "design")
    refute row.fetch("judgment").key?("qualified")
  end

  def test_explicit_mission_is_read_only_and_rejects_symlink
    base = File.join(@root, "absent")
    id = "a" * 32
    dir = File.join(base, "repair", id)
    FileUtils.mkdir_p(dir, mode: 0o700)
    File.chmod(0o700, File.dirname(dir))
    state = { root: File.realpath(@root), head: "fixture", args: ["MASTER"], phase: "finished", updated: Time.now.utc.iso8601, status: "FAIL" }
    File.open(File.join(dir, "mission.json"), File::WRONLY | File::CREAT | File::EXCL, 0o600) { |f| f.write(JSON.generate(state)) }
    ledger = Master::Ledger.new(dir: dir)
    ledger.record(tool: "council_patch", target: "face", ok: false, output: JSON.generate(votes: { design: { decision: "REJECT", reason: "Clipping" } }))
    path = File.join(dir, "receipts.jsonl")
    original = File.binread(path)
    code, result = run_report("last", "dialogue", "--mission", id)
    assert_equal 0, code
    assert_equal "FAIL", result.fetch("mission_status")
    assert_equal "REJECT", result.fetch("reviews").first.dig("judgment", "events", 0, "content", "decision")
    assert_equal original, File.binread(path)
    File.symlink(dir, File.join(base, "repair", "b" * 32))
    assert_equal 2, run_report("last", "--mission", "b" * 32).first
  end

  def test_private_journal_reader_cannot_append
    Dir.mktmpdir do |dir|
      writer = Master::Ledger.new(dir: dir)
      writer.record(tool: "council", target: "lead", ok: false)
      path = File.join(dir, "receipts.jsonl")
      before = File.binread(path)
      reader = Master::Ledger.new(dir: dir, read_only: true)
      assert_equal 1, reader.receipts.size
      assert_raises(ArgumentError) { reader.record(tool: "council", target: "lead", ok: true) }
      assert_equal before, File.binread(path)
    end
  end
end
