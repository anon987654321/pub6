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

  # The enforcement the bounded-concurrency row asks for: every thread the
  # runtime spawns lives in a declared site with a stated bound. A new raw
  # Thread.new fails here until it routes through Master::Concurrency.map
  # or joins this table with its cap.
  def test_every_raw_thread_lives_in_a_declared_bounded_site
    declared = {
      "master/concurrency.rb" => "the bounded owner: one worker per item slice",
      "master/browser_replay.rb" => "one server lifecycle thread per replay session",
      "master/voice_speech.rb" => "batches of EDGE_PARALLEL joined before the next slice",
    }
    found = thread_sites
    unexpected = found.keys - declared.keys
    assert_empty unexpected,
                 "raw threads outside a declared bounded site: #{unexpected.join(', ')}; " \
                 "route the work through Master::Concurrency.map or declare the site and its bound here"
    missing = declared.keys - found.keys
    assert_empty missing, "declared bounded site no longer spawns its thread: #{missing.join(', ')}; update the contract"
    declared.each_key do |name|
      assert_equal 1, found.fetch(name), "#{name} declares one bounded thread site but carries #{found.fetch(name)}"
    end
  end

  private

  def thread_sites
    lib = File.expand_path("../lib", __dir__)
    Dir.glob(File.join(lib, "**", "*.rb")).sort.filter_map do |path|
      count = File.readlines(path).count { |line| line.match?(/Thread\.(new|start)/) }
      [path.delete_prefix("#{lib}/"), count] if count.positive?
    end.to_h
  end

  def measure
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end

  def test_expired_reads_the_monotonic_clock_and_tolerates_no_deadline
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    assert Master::Concurrency.expired?(now - 1), "a past deadline has expired"
    refute Master::Concurrency.expired?(now + 60), "a future deadline has not expired"
    assert_nil Master::Concurrency.expired?(nil), "no deadline means no expiry"
  end
end
