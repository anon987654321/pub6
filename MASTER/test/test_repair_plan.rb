# frozen_string_literal: true

require_relative "helper"

class TestRepairPlan < Minitest::Test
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
end
