# frozen_string_literal: true

require_relative "helper"
require "tmpdir"
require_relative "../tools/ledger_consolidation"

class TestLedgerConsolidation < Minitest::Test
  def test_reports_clean_claims_and_row_counts_without_a_working_set
    io = StringIO.new
    set = run_with(master_rows: two_rows, rails_rows: [one_row], threshold: 10, io: io)
    assert_includes io.string, "claims: none"
    assert_includes io.string, "MASTER: 2 ledger rows"
    assert_includes io.string, "RAILS: 1 ledger rows"
    assert_includes io.string, "consolidation not due: 3 rows across 2 indexes, threshold 10"
    assert_empty set
  end

  def test_an_active_claim_is_reported_as_a_hazard
    io = StringIO.new
    run_with(master_rows: two_rows, rails_rows: [], threshold: 10, io: io,
             claims: ["MASTER at `abc` by `other_session`"])
    assert_includes io.string, "MASTER: claims: MASTER at `abc` by `other_session`"
  end

  def test_threshold_crossing_prints_the_working_set
    io = StringIO.new
    set = run_with(master_rows: two_rows, rails_rows: [one_row], threshold: 2, io: io)
    assert_includes io.string, "consolidation due: 3 rows across 2 indexes, threshold 2"
    assert_includes io.string, "working set follows"
    assert_includes io.string, "MASTER one.md: the first ledger"
    assert_equal [["one.md", "the first ledger"], ["two.md", "the second ledger"]], set["MASTER"]
    assert_equal [["three.md", "the third ledger"]], set["RAILS"]
  end

  def test_header_and_separator_rows_never_enter_the_working_set
    io = StringIO.new
    set = run_with(master_rows: two_rows, rails_rows: [], threshold: 2, io: io)
    refute set["MASTER"].any? { |log, _subject| log == "log" }
    assert_equal 2, set["MASTER"].size
  end

  private

  def one_row
    ["three.md", "3", "the third ledger"]
  end

  def two_rows
    [["one.md", "1", "the first ledger"], ["two.md", "2", "the second ledger"]]
  end

  def run_with(master_rows:, rails_rows:, threshold:, io:, claims: [])
    index = lambda do |rows, claim_lines|
      body = +"# Council log index\n\n"
      body << "| log | kind | head / run | subject |\n| --- | --- | --- | --- |\n"
      rows.each { |log, head, subject| body << "| `#{log}` | ledger | `#{head}` | #{subject} |\n" }
      claim_lines.each { |claim| body << "\nclaims: #{claim}\n" }
      body
    end

    Dir.mktmpdir do |dir|
      master = File.join(dir, "master_index.md")
      rails = File.join(dir, "rails_index.md")
      File.write(master, index.call(master_rows, claims))
      File.write(rails, index.call(rails_rows, []))
      Master::LedgerConsolidation.run(
        threshold: threshold,
        indexes: { "MASTER" => master, "RAILS" => rails },
        io: io
      )
    end
  end
end
