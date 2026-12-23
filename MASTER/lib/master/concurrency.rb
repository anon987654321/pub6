# frozen_string_literal: true

require "etc"

module Master
  # One bounded owner for parallel model work: monotonic deadlines,
  # cooperative cancellation and a synchronized completion queue. Workers
  # are partitioned by item index, so one worker owns its items end to end
  # and never touches another's state. Results keep input order. The caller
  # owns receipts, writes and error policy.
  module Concurrency
    Canceled = Class.new(StandardError)
    Expired = Class.new(StandardError)
    DEFAULT_LIMIT = 4
    LIMIT_ENV = "MASTER_CONCURRENCY"

    module_function

    # The operator caps worker and provider concurrency here. The default
    # stays small because local inference saturates a small machine before
    # it saturates the CPU count.
    def worker_limit(explicit = nil, env = ENV)
      return explicit if explicit.is_a?(Integer) && explicit.positive?

      raw = env[LIMIT_ENV].to_s.strip
      return raw.to_i if raw.match?(/\A[1-9][0-9]*\z/)

      [Etc.nprocessors, DEFAULT_LIMIT].min
    end

    # Runs every item through at most `limit` workers. A worker error
    # cancels nothing; the first error in input order surfaces after every
    # worker has joined. Cancelled or expired runs never return partial
    # results.
    def map(items, limit: nil, deadline: nil, control: nil, env: ENV, &block)
      raise ArgumentError, "a block is required" unless block

      limit = worker_limit(limit, env)
      completions = Queue.new
      workers = Array.new([limit, items.size].min) do |worker|
        Thread.new { drain(items, worker, limit, completions, deadline, control, &block) }
      end
      workers.each(&:join)
      results, errors, ran = collect(completions, items.size)
      raise errors.compact.first if errors.any?

      raise Canceled, "canceled with #{items.size - ran} items not run" if ran < items.size && control&.cancelled?
      raise Expired, "deadline stopped with #{items.size - ran} items not run" if ran < items.size

      results
    ensure
      workers&.each(&:join)
    end

    def drain(items, worker, limit, completions, deadline, control)
      (worker...items.size).step(limit) do |index|
        return if control&.cancelled?
        return if expired?(deadline)

        begin
          completions << [index, yield(items[index]), nil]
        rescue StandardError => error
          completions << [index, nil, error]
        end
      end
    end

    def collect(completions, size)
      results = Array.new(size)
      errors = Array.new(size)
      ran = 0
      until completions.empty?
        index, value, error = completions.pop(true)
        ran += 1
        error ? errors[index] = error : results[index] = value
      end
      [results, errors, ran]
    end

    def expired?(deadline)
      deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
    end
  end
end
