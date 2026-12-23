# frozen_string_literal: true

require_relative "helper"

class TestTestDelta < Minitest::Test
  PARENT = <<~OUT
    Run options: --seed 1

    # Running:

    F..E

    Finished in 0.01s, 300.0000 runs/s
      3 runs, 5 assertions, 1 failures, 1 errors, 0 skips

      1) Failure:
    TestLedger#test_rotation [test/test_ledger.rb:12]:
    Expected: 2
      Actual: 3

      2) Error:
    TestTodo#test_audit [test/test_todo.rb:44]:
    NoMethodError: undefined method 'gate'
  OUT

  CHILD = <<~OUT
    # Running:

    .F.

    Finished in 0.01s, 300.0000 runs/s
      3 runs, 5 assertions, 1 failures, 0 errors, 0 skips

      1) Failure:
    TestLedger#test_rotation [test/test_ledger.rb:12]:
    Expected: 2
      Actual: 3
  OUT

  def test_a_failure_block_names_its_case
    assert_equal %w[TestLedger#test_rotation TestTodo#test_audit],
                 Master::TestDelta.failing_cases(PARENT)
  end

  def test_the_comparison_separates_inherited_new_and_fixed
    delta = Master::TestDelta.compare(PARENT, CHILD)

    assert_equal ["TestLedger#test_rotation"], delta[:inherited]
    assert_equal ["TestTodo#test_audit"], delta[:fixed]
    assert_empty delta[:introduced]
  end

  def test_a_new_failure_is_named_in_the_line
    delta = Master::TestDelta.compare(CHILD, PARENT)
    line = Master::TestDelta.line(delta)

    assert_includes line, "1 inherited"
    assert_includes line, "1 new"
    assert_includes line, "TestTodo#test_audit"
  end

  def test_a_first_run_is_not_a_delta
    assert_nil Master::TestDelta.compare(nil, nil)
  end

  def test_a_clean_run_says_nothing_changed
    delta = Master::TestDelta.compare(CHILD, CHILD)

    assert_equal "1 inherited, 0 new, 0 fixed", Master::TestDelta.line(delta)
  end
end
