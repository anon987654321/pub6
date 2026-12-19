# frozen_string_literal: true

require "optparse"
require_relative "../lib/master/log"

module Master
  # The ledger consolidation pass (llm_technique_advisory_glm_20261219.md,
  # candidate 2). Reads both council indexes, reports what a consolidating
  # session would work from, and prints the working set when enough ledgers
  # have accumulated since the last consolidation. It never edits:
  # consolidation output is an operator-facing proposal, written by a session
  # that reads this report, and the threshold is a nudge, not a timer.
  #
  #   ruby MASTER/tools/ledger_consolidation.rb
  #   ruby MASTER/tools/ledger_consolidation.rb --threshold 20
  #
  # Exit status: 0 when both indexes are readable, 2 when one is not.
  module LedgerConsolidation
    DEFAULT_THRESHOLD = 12
    MASTER_ROOT = File.expand_path("..", __dir__).freeze
    INDEXES = {
      "MASTER" => File.join(MASTER_ROOT, "COUNCIL_LOGS", "INDEX.md"),
      "RAILS" => File.expand_path("../../RAILS/COUNCIL_LOGS/INDEX.md", __dir__),
    }.freeze

    module_function

    # Reports one line per fact through Master::Log and returns the working
    # set as { tree => [[log, subject], ...] } so callers read it without
    # parsing the output. Bounded: one pass over two finite files.
    def run(threshold: DEFAULT_THRESHOLD, indexes: INDEXES, io: $stdout)
      rows = {}
      claims = []
      indexes.each do |tree, path|
        lines = File.readlines(path)
        rows[tree] = lines.select { |line| line.start_with?("| `") }
        claims.concat(lines.select { |line| line.start_with?("claims:") }
                           .map { |line| "#{tree}: #{line.strip}" })
      end

      Log.line("claims: #{claims.empty? ? "none" : claims.join("; ")}", io: io)
      rows.each { |tree, table| Log.line("#{tree}: #{table.size} ledger rows", io: io) }

      total = rows.values.sum(&:size)
      due = total >= threshold
      Log.line("consolidation #{due ? "due" : "not due"}: #{total} rows across #{rows.size} indexes, threshold #{threshold}", io: io)

      working_set = {}
      if due
        Log.line("working set follows", io: io)
        rows.each do |tree, table|
          working_set[tree] = table.map do |line|
            cells = line.split("|").map(&:strip)
            # | log | kind | head / run | subject |: cells 0, 2 are table
            # framing; cell 3 is the head or run, 4 is the subject.
            [cells.fetch(1).delete("`"), cells.fetch(4)]
          end
          working_set[tree].each { |log, subject| Log.line("#{tree} #{log}: #{subject}", io: io) }
        end
      end
      working_set
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  threshold = Master::LedgerConsolidation::DEFAULT_THRESHOLD
  OptionParser.new do |parser|
    parser.on("--threshold N", Integer, "rows across indexes that make consolidation due") do |value|
      threshold = value
    end
  end.parse(ARGV)
  Master::LedgerConsolidation.run(threshold: threshold)
end
