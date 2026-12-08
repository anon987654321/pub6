# frozen_string_literal: true

require "minitest/autorun"

# `parallelize` sets Minitest.parallel_executor, one global for the whole run:
# a single test class asking for one worker made every brgen run serial, 34
# minutes on one core of eight, from the port on 2026-12-04 until 2026-12-08.
# Rails has no per-class worker count. Each worker has its own database and
# every test its own transaction, so a class needs no opt-out; only an app's
# test_helper, or the system-test base class loaded alone, may set workers.
class TestParallelismContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  ALLOWED = %w[test_helper.rb application_system_test_case.rb].freeze

  def test_no_test_class_sets_the_run_wide_worker_count
    offenders = Dir[File.join(ROOT, "*", "{test,engines/**/test}", "**", "*.rb")].reject { |path| ALLOWED.include?(File.basename(path)) }
                                                                              .select { |path| File.read(path).match?(/^\s*parallelize\(/) }
    assert_empty offenders.map { |path| path.delete_prefix("#{ROOT}/") }
  end
end
