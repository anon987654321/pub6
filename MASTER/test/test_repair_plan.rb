# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/repair_batch"

class TestRepairPlan < Minitest::Test
  include TestHelpers

  SOURCE = <<~RUBY
    # frozen_string_literal: true

    def run_mission(args)
      lease = journal.lease
      tools = build_tools
      model = pick_model

      context = mission_context(model)
      perception = run_perception
      council = seat_council

      verify(lease)
      verify(tools)
      verify(model)
    end

    def unrelated
      compute
    end
  RUBY

  def test_blocks_propose_blank_line_separated_chunks
    blocks = Master::RepairPlan.blocks(SOURCE.lines, 3)
    assert_equal [["lease", 4, 3], ["context", 8, 3], ["verify", 12, 3]],
                 blocks.map { |block| [block[:name], block[:first_line], block[:body_lines]] }
  end

  def test_short_chunks_are_not_proposed
    source = "def run(args)\n  lease = journal.lease\n  tools = build_tools\n\n  verify(tools)\n  verify(lease)\n  verify(model)\nend\n"
    blocks = Master::RepairPlan.blocks(source.lines, 1)
    assert_equal 1, blocks.size
    assert_equal "verify", blocks.first[:name]
  end

  def test_non_def_line_yields_no_blocks
    assert_empty Master::RepairPlan.blocks(SOURCE.lines, 1)
    assert_empty Master::RepairPlan.blocks(SOURCE.lines, 17)
  end

  def test_missing_method_line_yields_no_blocks
    assert_empty Master::RepairPlan.blocks(SOURCE.lines, 99)
  end

  def test_plan_reports_unmeasured_sources_without_claiming_pass
    Dir.mktmpdir do |root|
      git_repo(root)
      File.binwrite(File.join(root, "image.png"), "\0")
      output = StringIO.new
      cli = Master::CLI.new(root:, io: output, provider: nil, voice: nil)
      result = cli.plan(%w[image.png missing.rb])
      assert_equal "INCONCLUSIVE", result.status
      assert_includes result.reason, "1 measured (1 at binary level), 1 unmeasured"
      refute_includes output.string, "image.png"
      assert_includes output.string, "not scanned missing.rb: missing or not a regular file"
    end
  end

  def test_capture_refuses_bad_arguments_before_starting_rails
    cli = Master::CLI.new(provider: nil, voice: nil)
    [[], %w[--limit 2], %w[RAILS/brgen --limit], %w[RAILS/brgen --limit no],
     %w[RAILS/brgen --limit 0], %w[RAILS/brgen --unknown], %w[RAILS/brgen --limit 2 extra]].each do |args|
      result = cli.capture(args)
      assert_equal "REFUSED", result.status, args.inspect
      assert_match(/usage: master capture/, result.reason)
    end
  end
end

# RepairBatch has no test file of its own in the admitted write scope; move
# this class to test_repair_batch.rb when that file is admitted.
class TestRepairBatch < Minitest::Test
  def test_an_unreadable_task_is_named_and_does_not_hide_the_pending_ones
    Dir.mktmpdir do |dir|
      io = StringIO.new
      batch = Master::RepairBatch.new(dir: dir, io: io)
      File.write(File.join(dir, "00000000.json"), "{not json")
      id = batch.enqueue(args: ["MASTER"], env: {})
      seen = []
      assert_equal 1, batch.process { |task| seen << task["id"] }
      assert_equal [id], seen
      assert_includes io.string, "task 00000000.json unreadable, skipped"
    end
  end
end
