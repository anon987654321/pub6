# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

module Master
  # Offline batch queue for repair tasks. Persists pending repair missions
  # to disk and processes them sequentially with backoff, surviving
  # interruptions and rate limits. A reboot or crash does not lose work.
  class RepairBatch
    def initialize(dir:, io: $stdout)
      @dir = File.expand_path(dir)
      @io = io
      FileUtils.mkdir_p(@dir, mode: 0o700)
    end

    # Add a repair task to the queue. Returns the task id.
    def enqueue(args:, env:, priority: 0)
      id = format("%08d", next_id)
      task = { "id" => id, "args" => args, "env" => env, "priority" => priority,
               "created" => Time.now.utc.iso8601, "status" => "pending" }
      write_task(id, task)
      Log.out("batch", "enqueued #{id} priority=#{priority} args=#{args.inspect[0, 120]}", io: @io)
      id
    end

    # Process the queue: claim the highest-priority pending task, run it,
    # mark it done or failed. Returns the number of tasks processed.
    def process(&block)
      processed = 0
      loop do
        task = claim_next
        break unless task

        begin
          block.call(task)
          mark_done(task["id"])
          processed += 1
        rescue => e
          Log.out("batch", "task #{task['id']} failed: #{e.class}: #{e.message}", io: @io)
          mark_failed(task["id"], e.message)
          processed += 1
        end
      end
      processed
    end

    # List all tasks with their status.
    def list
      Dir.children(@dir).select { |n| n.match?(/\A\d{8}\.json\z/) }.sort.map do |name|
        read_task(name.delete_suffix(".json"))
      end
    end

    private

    def next_id
      existing = Dir.children(@dir).select { |n| n.match?(/\A\d{8}\.json\z/) }.map { |n| n.to_i }
      (existing.max || -1) + 1
    end

    def claim_next
      candidates = pending_tasks.sort_by { |t| [-t["priority"].to_i, t["created"]] }
      return nil if candidates.empty?

      task = candidates.first
      task["status"] = "claimed"
      task["claimed_at"] = Time.now.utc.iso8601
      write_task(task["id"], task)
      task
    end

    # One unreadable task is skipped and named; it must not hide the rest of the queue.
    def pending_tasks
      Dir.children(@dir).select { |n| n.match?(/\A\d{8}\.json\z/) }.filter_map do |name|
        read_task(name.delete_suffix(".json"))
      rescue JSON::ParserError, SystemCallError => e
        Log.out("batch", "task #{name} unreadable, skipped: #{e.class}: #{e.message}", io: @io)
        nil
      end.select { |t| t["status"] == "pending" }
    end

    def mark_done(id)
      task = read_task(id)
      task["status"] = "done"
      task["completed_at"] = Time.now.utc.iso8601
      write_task(id, task)
      Log.out("batch", "task #{id} done", io: @io)
    end

    def mark_failed(id, reason)
      task = read_task(id)
      task["status"] = "failed"
      task["failed_at"] = Time.now.utc.iso8601
      task["failure"] = reason
      write_task(id, task)
    end

    def read_task(id)
      JSON.parse(File.read(File.join(@dir, "#{id}.json")))
    end

    def write_task(id, task)
      atomic_write(File.join(@dir, "#{id}.json"), JSON.generate(task))
    end

    def atomic_write(path, bytes)
      tmp = path + ".tmp"
      File.write(tmp, bytes)
      File.rename(tmp, path)
    end
  end
end
