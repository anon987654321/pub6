# frozen_string_literal: true

require_relative "helper"

class TestConcurrency < Minitest::Test
  Control = Struct.new(:stop) do
    def cancelled? = stop
  end

  def test_results_keep_input_order_regardless_of_completion_order
    items = [%w[a 0.02], %w[b 0.001], %w[c 0.01]]
    results = Master::Concurrency.map(items, limit: 3) do |name, seconds|
      sleep(seconds.to_f)
      name.upcase
    end
    assert_equal %w[A B C], results
  end

  def test_worker_limit_bounds_concurrent_workers
    lock = Mutex.new
    running = 0
    peak = 0
    results = Master::Concurrency.map(Array.new(8) { |i| i }, limit: 2) do |_item|
      lock.synchronize do
        running += 1
        peak = [peak, running].max
      end
      sleep 0.005
      lock.synchronize { running -= 1 }
      :ok
    end
    assert_operator peak, :<=, 2
    assert_equal Array.new(8, :ok), results
  end

  def test_worker_limit_reads_the_environment
    assert_equal 3, Master::Concurrency.worker_limit(nil, { "MASTER_CONCURRENCY" => "3" })
    assert_equal [Etc.nprocessors, Master::Concurrency::DEFAULT_LIMIT].min,
                 Master::Concurrency.worker_limit(nil, { "MASTER_CONCURRENCY" => "0" })
    assert_equal 5, Master::Concurrency.worker_limit(5, {})
  end

  def test_a_worker_error_surfaces_after_every_worker_joins
    failure = StandardError.new("boom")
    raised = assert_raises(StandardError) do
      Master::Concurrency.map([1, 2, 3], limit: 3) do |item|
        sleep(0.005 * (4 - item))
        raise failure if item == 1

        item
      end
    end
    assert_same failure, raised
  end

  def test_cooperative_cancellation_stops_pending_items
    control = Control.new(false)
    processed = Queue.new
    items = Array.new(12) { |i| i }
    error = assert_raises(Master::Concurrency::Canceled) do
      Master::Concurrency.map(items, limit: 2, control: control) do |item|
        processed << item
        control.stop = true if processed.size >= 2
        sleep 0.001
        item
      end
    end
    assert_match(/not run/, error.message)
    assert_operator processed.size, :<, items.size
  end

  def test_a_monotonic_deadline_stops_new_items
    past = Process.clock_gettime(Process::CLOCK_MONOTONIC) - 0.01
    error = assert_raises(Master::Concurrency::Expired) do
      Master::Concurrency.map([1, 2, 3], deadline: past) { |item| item }
    end
    assert_match(/deadline/, error.message)
  end

  def test_no_worker_threads_outlive_the_run
    alive = -> { Thread.list.count(&:alive?) }
    before = alive.call
    Master::Concurrency.map([1, 2], limit: 2) { |item| item }
    assert_equal before, alive.call
  end

  # The measurement the concurrency row asks for: the same workload serial
  # and bounded-parallel, wall clock on one host.
  def test_bounded_parallel_beats_serial_wall_clock
    items = Array.new(4) { |i| i }
    serial = measure { items.each { sleep 0.02 } }
    parallel = measure { Master::Concurrency.map(items, limit: 4) { sleep 0.02 } }
    assert_operator parallel, :<, serial
  end

  def measure
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end
end
