# frozen_string_literal: true

require_relative "helper"

class TestClashRulings < Minitest::Test
  def test_current_clashes_are_bound_to_distinct_laws
    constitution = Master::Constitution.load
    rulings = constitution.data.fetch("clashes").fetch("rulings")
    assert_equal 6, rulings.size
    rulings.each_value do |ruling|
      assert_empty ruling.fetch("between") - constitution.law_ids
      assert_equal ruling.fetch("between").uniq, ruling.fetch("between")
      refute_empty ruling.fetch("ruling")
    end
  end

  def test_invalid_clashes_refuse_to_load
    source = Master::Constitution.load.text
    broken = source.sub("between: [REACH, OPERATOR_RENDERED]", "between: [REACH, UNKNOWN_LAW]")
    assert_raises(ArgumentError) { Master::Constitution.new(broken) }
    broken = source.sub("between: [REACH, OPERATOR_RENDERED]", "between: [REACH, REACH]")
    assert_raises(ArgumentError) { Master::Constitution.new(broken) }
    broken = source.sub("reach_over_operator_rendered:", "42:")
    assert_raises(ArgumentError) { Master::Constitution.new(broken) }
  end
end
