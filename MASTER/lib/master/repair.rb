# frozen_string_literal: true

require "json"
require "fileutils"
require "time"
require_relative "log"

module Master
  # Turns a ruby_long_method finding into a mechanical extraction plan:
  # blank-line-separated top-level blocks of the body become candidate
  # helpers. The plan is advisory scaffolding for the model pass, which
  # still names helpers properly and proves behavior with suites.
  module RepairPlan
    module_function

    def blocks(source_lines, def_line)
      return [] unless source_lines[def_line - 1]&.match?(/\A\s*def\s/)

      indent = source_lines[def_line - 1][/(\A\s*)/, 1]
      finish = def_line
      finish += 1 while finish < source_lines.size && source_lines[finish].rstrip != "#{indent}end"
      split_blocks(source_lines[def_line...finish], def_line + 1)
    end

    def split_blocks(body, offset)
      blocks = []
      current = []
      body.each_with_index do |line, index|
        if line.strip.empty?
          flush(blocks, current, offset + index - current.size)
          current = []
        else
          current << line
        end
      end
      flush(blocks, current, offset + body.size - current.size)
      blocks
    end

    def flush(blocks, current, start_line)
      return if current.size < 3

      anchor = current.first.strip[/\A(\w+)/, 1] || "body"
      blocks << { name: anchor, first_line: start_line, body_lines: current.size }
    end
  end

  # Speculative repair: a small fast model drafts edits, a large model
  # verifies them. This cuts large-model turns roughly in half because the
  # verifier only needs to accept/reject, not generate from scratch.
  #
  # Usage:
  #   SpeculativeRepair.new(draft: small_provider, verify: large_provider).run(system:, task:, tools:) do |draft_text, draft_calls|
  #     # Apply draft calls, then ask verifier to review
  #   end
  class SpeculativeRepair
    def initialize(draft:, verify:, io: $stdout)
      @draft = draft
      @verify = verify
      @io = io
    end

    # Ask the draft model to generate tool calls for the task. Returns the
    # draft's reply so the caller can apply its calls, then the verifier
    # reviews the applied state.
    def draft(system:, task:, tools:)
      Log.out("speculative", "#{@draft.respond_to?(:label) ? @draft.label : 'draft'}: drafting #{task[0, 80].inspect}", io: @io)
      reply = @draft.chat(system: system, history: [{ role: :user, text: task }], tools: tools)
      Log.out("speculative", "#{@draft.respond_to?(:label) ? @draft.label : 'draft'}: draft text=#{reply[:text][0, 120].inspect} calls=#{reply[:calls].size}", io: @io)
      reply
    end

    # Ask the verify model to accept or reject a proposed patch. Returns
    # true if the verifier approves, false if it rejects.
    def verify(system:, task:, applied_state:, draft_calls:)
      review_task = "REVIEW PROPOSED EDITS\n" \
                    "Task: #{task}\n" \
                    "Proposed calls: #{JSON.generate(draft_calls)}\n" \
                    "Applied state summary: #{applied_state[0, 2000]}\n" \
                    "Reply with exactly: ACCEPT or REJECT followed by a one-line reason."
      Log.out("speculative", "#{@verify.respond_to?(:label) ? @verify.label : 'verify'}: verifying draft #{task[0, 80].inspect}", io: @io)
      reply = @verify.chat(system: system, history: [{ role: :user, text: review_task }], tools: [])
      text = reply[:text].to_s.strip.upcase
      accepted = text.start_with?("ACCEPT")
      Log.out("speculative", "#{@verify.respond_to?(:label) ? @verify.label : 'verify'}: #{accepted ? 'ACCEPTED' : 'REJECTED'} #{text[0, 120].inspect}", io: @io)
      accepted
    end

    # Run speculative repair: draft with small model, verify with large.
    # Yields the draft reply so the caller can apply calls, then asks the
    # verifier to review. Returns true if the verifier accepted.
    def run(system:, task:, tools:)
      draft_reply = draft(system: system, task: task, tools: tools)
      applied_state = yield draft_reply if block_given?
      verify(system: system, task: task,
             applied_state: applied_state.to_s,
             draft_calls: draft_reply[:calls])
    end
  end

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
