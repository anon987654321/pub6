# frozen_string_literal: true

require_relative "helper"

class TestLog < Minitest::Test
  def test_dmesg_records_are_unpadded
    io = StringIO.new
    Master::Log.out("TEST", "145 passed", io: io)
    Master::Log.out("assertions", 1629, io: io)
    Master::Log.out("failures", 0, io: io)
    assert_equal "test0: 145 passed\nassertions0: 1629\nfailures0: 0\n", io.string
  end

  def test_fact_contents_are_not_reformatted_or_truncated
    io = StringIO.new
    fact = "source:\n    preserve  spaces\tand tabs\n" + ("x" * 4096)
    Master::Log.out("evidence", fact, io: io)
    assert_equal "evidence0: #{fact}\n", io.string
  end
end
