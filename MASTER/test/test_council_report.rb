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
