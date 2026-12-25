# frozen_string_literal: true

require_relative "helper"

# A deadline measured on the wall clock breaks when the clock steps. Elapsed
# time inside one process is the monotonic clock's job.
class TestMonotonicDeadlines < Minitest::Test
  OWNERS = %w[browser.rb council.rb local_runtime.rb model_router.rb process_runner.rb
              provider.rb].freeze
  WALL_CLOCK_DEADLINE = /Time\.now(?:\.utc)?\s*\+\s*[\d.]+/

  def runtime_files
    Dir[File.join(Master::ROOT, "lib", "**", "*.rb")]
  end

  def test_deadline_owners_measure_elapsed_time_on_the_monotonic_clock
    OWNERS.each do |name|
      source = File.read(File.join(Master::ROOT, "lib", "master", name))

      assert_includes source, "CLOCK_MONOTONIC", "#{name} must time its waits on the monotonic clock"
    end
  end

  def test_no_deadline_is_built_by_adding_to_the_wall_clock
    offenders = runtime_files.select { |path| File.read(path).match?(WALL_CLOCK_DEADLINE) }

    assert_empty offenders.map { |path| path.delete_prefix("#{Master::ROOT}/") }
  end

  def test_the_rule_catches_a_wall_clock_deadline
    assert_match WALL_CLOCK_DEADLINE, "deadline = Time.now + 30"
    assert_match WALL_CLOCK_DEADLINE, "deadline = Time.now.utc + 1.5"
    refute_match WALL_CLOCK_DEADLINE, "age = Time.now.utc - Time.parse(stamp)"
  end

  def test_a_stored_timestamp_may_still_be_compared_with_the_wall_clock
    probe = File.read(File.join(Master::ROOT, "lib", "master", "model_probe.rb"))

    assert_includes probe, "Time.now.utc - Time.parse",
                    "an admission cache outlives the process, so its age needs the wall clock"
  end
end
