# frozen_string_literal: true

require "json"
require "time"
require "fileutils"

module Master
  # Evidence the runtime observes itself. The model never writes a receipt.
  Receipt = Struct.new(:id, :tool, :target, :ok, :exit, :output, :before, :after, :at, keyword_init: true) do
    def write? = %w[write edit].include?(tool) && ok && before != after
    def run? = tool == "run"
    def passed_run? = run? && ok && self.exit == 0
    def observation? = ok && %w[read list search run].include?(tool)
  end

  class Ledger
    attr_reader :receipts

    def initialize(dir: nil)
      @receipts = []
      @path = dir && File.join(dir, "receipts.jsonl")
      FileUtils.mkdir_p(dir) if dir
    end

    def record(**fields)
      receipt = Receipt.new(id: "r#{@receipts.size + 1}", at: Time.now.utc.iso8601, **fields)
      @receipts << receipt
      File.open(@path, "a") { |f| f.puts(JSON.generate(receipt.to_h)) } if @path
      receipt
    end

    # Verdicts must not reuse another task's successful observations.
    def since(index)
      view = self.class.new
      view.receipts.concat(receipts.drop(index))
      view
    end

    def writes = receipts.select(&:write?)
    def written_paths = latest_writes.map(&:target)

    def read_content?(path, digest, events: receipts)
      events.any? { |r| r.tool == "read" && r.ok && r.target == path && r.before == digest }
    end

    def latest_writes = writes.reverse.uniq(&:target).reverse

    def unreviewed_changes
      latest_writes.reject do |write|
        receipts.drop_while { |r| r.id != write.id }.any? do |r|
          r.tool == "integration_review" && r.ok && r.target == write.target &&
            r.after == write.after && !r.output.to_s.strip.empty?
        end
      end
    end

    def record_integration_review(changes, reply)
      review = reply.to_s[/^integration:[ \t]*(\S[^\n]*)/i, 1]
      return unless review

      pending = unreviewed_changes & changes
      pending.each do |write|
        next unless read_content?(write.target, write.after, events: receipts.drop_while { |r| r.id != write.id })

        record(tool: "integration_review", target: write.target, after: write.after, ok: true, output: review)
      end
    end

    def integration_gap
      unread = unread_changes
      return "missing original or final read: #{unread.join(', ')}" if unread.any?

      pending = unreviewed_changes.map(&:target)
      "contextual review missing: #{pending.join(', ')}" if pending.any?
    end

    # A changed artifact needs observed context, not merely a passing command.
    def unread_changes
      written_paths.reject do |path|
        events = receipts.select { |receipt| receipt.target == path }
        first = events.index(&:write?)
        last = events.rindex(&:write?)
        before = events[first].before
        after = events[last].after
        (before.nil? || read_content?(path, before, events: events.take(first))) &&
          read_content?(path, after, events: events.drop(last + 1))
      end
    end

    # A test or check that passed after the last change, or nil.
    def verification
      last_write = receipts.rindex(&:write?) || -1
      receipts[(last_write + 1)..].reverse.find { |r| r.passed_run? && verification_command?(r.target) }
    end

    # A successful listing or arbitrary exit-zero command is not a test.
    def verification_command?(command)
      command.to_s.match?(%r{\A(?:[^\n]+: )?(?:ruby -c |(?:bundle exec )?rake test(?:\s|\z)|bin/rails test(?:\s|\z)|(?:bundle exec )?rspec(?:\s|\z))})
    end
  end
end
