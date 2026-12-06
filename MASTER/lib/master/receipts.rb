# frozen_string_literal: true

require "json"
require "time"
require "fileutils"

module Master
  SECRET_PATTERN = Regexp.union(
    /-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----/,
    /\bAKIA[0-9A-Z]{16}\b/,
    /\b(sk-ant-[\w-]{20,}|sk-(proj-)?[A-Za-z0-9]{32,}|ghp_[A-Za-z0-9]{36}|github_pat_\w{40,}|xox[abp]-[\w-]{10,})/,
    /\b(password|passwd|secret|api_key|apikey|token)\b\s*[:=]\s*["'][^"'\s$\#{}]{8,}["']/i
  ).freeze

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
      fields[:output] = fields[:output].gsub(SECRET_PATTERN, "[REDACTED]") if fields[:output].is_a?(String)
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
    def written_paths = writes.map(&:target).uniq

    # A changed artifact needs observed context, not merely a passing command.
    def unread_changes
      written_paths.reject do |path|
        events = receipts.select { |receipt| receipt.target == path }
        first = events.index(&:write?)
        last = events.rindex(&:write?)
        before = events[first].before
        after = events[last].after
        (before.nil? || events.take(first).any? { |r| r.tool == "read" && r.ok && r.before == before }) &&
          events.drop(last + 1).any? { |r| r.tool == "read" && r.ok && r.before == after }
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
