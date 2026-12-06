# frozen_string_literal: true

require "json"
require "time"
require "fileutils"

module Master
  # Evidence the runtime observes itself. The model never writes a receipt.
  Receipt = Struct.new(:id, :tool, :target, :ok, :exit, :output, :before, :after, :at, keyword_init: true) do
    def write? = %w[write edit].include?(tool) && ok && before != after
    def run? = tool == "run"
    def passed_run? = run? && self.exit == 0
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
    def written_paths = writes.map(&:target).uniq

    # A test or check that passed after the last change, or nil.
    def verification
      last_write = receipts.rindex(&:write?) || -1
      receipts[(last_write + 1)..].reverse.find(&:passed_run?)
    end
  end
end
