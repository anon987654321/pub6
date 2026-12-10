# frozen_string_literal: true

require_relative "helper"

class TestRepairMemory < Minitest::Test
  def setup
    @root = File.expand_path("..", __dir__)
    @base = File.join(Dir.mktmpdir, "journal-base")
    @journal = Master::RepairJournal.new(root: @root, base: @base)
  end

  def teardown
    FileUtils.rm_rf(@base)
  end

  def test_shape_roundtrip_preserves_extraction_memory
    record = @journal.record_shape(source: "lib/master/fix.rb:355",
                                   helpers: %w[mission_context mission_perception],
                                   suites: %w[test/test_fix.rb], mission: "m-1")
    assert_equal [record], @journal.shapes
    assert_equal %w[mission_context mission_perception], @journal.shapes.first.fetch("helpers")
  end

  def test_shapes_accumulate_across_missions
    @journal.record_shape(source: "a.rb", helpers: %w[one], suites: %w[t1.rb])
    @journal.record_shape(source: "b.rb", helpers: %w[two], suites: %w[t2.rb])
    assert_equal 2, @journal.shapes.size
  end

  def test_corrupt_shape_lines_are_skipped_not_fatal
    @journal.record_shape(source: "a.rb", helpers: %w[one], suites: %w[t1.rb])
    File.open(@journal.shape_path, "a") { |io| io.puts("{corrupt") }
    assert_equal 1, @journal.shapes.size
  end

  def test_receipt_draft_names_repairs_control_and_open
    draft = Master::Fix.receipt_draft(repairs: %w[run_mission execute_mission], inherited: 30, introduced: 0,
                                      open: ["fix.rb:296"], suites: { "test_fix.rb" => "87 runs, 16 failures" })
    assert_match(/repairs0: 2 methods bounded.*run_mission, execute_mission/, draft)
    assert_match(/control0: inherited=30 introduced=0; landing acceptable/, draft)
    assert_match(/suites0: test_fix\.rb 87 runs/, draft)
    assert_match(/open0: fix\.rb:296/, draft)
  end

  def test_receipt_draft_blocks_landing_on_introduced_failures
    draft = Master::Fix.receipt_draft(repairs: [], inherited: 30, introduced: 2)
    assert_match(/introduced=2; introduced failures block the landing/, draft)
    refute_match(/repairs0:/, draft)
    refute_match(/open0:/, draft)
  end
end
