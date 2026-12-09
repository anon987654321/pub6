# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require_relative "../lib/master"

# The clashes section pre-decides recurring ties. Every ruling binds current
# laws only, keeps the ruling-key namespace lower_snake, and refuses to load
# when a rename orphans it - the same load-time refusals the rest of the
# constitution gets.
class TestClashRulings < Minitest::Test
  def constitution
    Master::Constitution.load
  end

  def test_rulings_bind_current_laws_with_a_real_ruling
    constitution.data.fetch("clashes").fetch("rulings").each do |name, ruling|
      assert_match(/\A[a-z][a-z0-9_]*\z/, name, "ruling key #{name} shadows the law-id namespace")
      between = ruling.fetch("between")
      assert_operator between.size, :>=, 2
      between.each { |id| assert_includes constitution.law_ids, id, "#{name} binds unknown law #{id}" }
      refute_empty ruling.fetch("ruling").strip, "#{name} has no ruling"
    end
  end

  def test_recurring_ties_are_predecided
    rulings = constitution.data.fetch("clashes").fetch("rulings").keys
    %w[preserve_first_over_do_the_work_now
       reach_over_operator_rendered
       one_owner_over_kiss_and_dry
       preserve_first_over_structural_elegance].each do |name|
      assert_includes rulings, name
    end
  end

  def test_an_orphaned_ruling_refuses_to_load
    broken = constitution.text.sub("between: [REACH, OPERATOR_RENDERED]", "between: [REACH, OPERATOR_RENDEEERD]")
    error = assert_raises(ArgumentError) { Master::Constitution.new(broken) }
    assert_match(/names unknown laws: .*OPERATOR_RENDEEERD/, error.message)
  end

  def test_a_ruling_without_a_ruling_refuses_to_load
    broken = constitution.text.sub("between: [REACH, ONE_PRIMARY_ACTION]", "between: [REACH, ONE_PRIMARY_ACTION]\n      ruling: ~")
    assert_raises(ArgumentError) { Master::Constitution.new(broken) }
  end
end
