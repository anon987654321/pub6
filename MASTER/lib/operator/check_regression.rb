# frozen_string_literal: true

module Operator
  # Judges a repaired tree against the failures it started with. /fix used to
  # demand an absolute green ladder, which no run could earn while standing
  # debt held ratchets over their ceilings, so a correct repair ended as a
  # validation error and nothing landed. This asks the narrower question that
  # a repair can answer: did the run add a failure the tree did not have?
  #
  # It relaxes nothing. A failing stage that was green at the start is a
  # regression, a failing line with no counterpart at the start is a
  # regression, and an OVER count that grew is a regression. A standing
  # failure that stays the same or shrinks is not this run's to clear.
  class CheckRegression
    SIGNAL = /OVER|unreadable|fail|error|violation|regress|blind|saturat|over a recorded|rose to|drifted from/i

    # layout_snapshot reports each surface's drift as counts per kind of change.
    DRIFT_COUNTS = /\b(?:hierarchy|density|reflow|style|nudge)\s+(\d+)/

    # The instrument owns the blocking verdict. A numeric failure is
    # comparable only when its direction, ceiling and identity are known.
    RATCHET = /\Aratchet0: ([^;]+); current=([^;]+); ceiling=([^;]+); state=([^;]+); direction=(down|up|fixed); blocking=(true|false)(?:;|\z)/
    LEGACY_RATCHET = /\Ameasure0: (.+?) (\d+) \/ (\d+) OVER \+\d+(?:\s|\z)/

    def self.ratchet(line)
      match = RATCHET.match(line)
      return unless match

      name, current, ceiling, state, direction, blocking = match.captures
      return { blocking: false } if blocking == "false"
      return { blocking: true } if line.match?(/; note=(?:unreadable|INCONCLUSIVE|NOT_RUN)\b|stale receipt:/i)

      current, ceiling = [current, ceiling].map { |value| Rational(value, exception: false) }
      return { blocking: true } unless current && ceiling

      delta = current - ceiling
      return { blocking: true } unless (delta.positive? && state.start_with?("OVER ")) ||
                                       (delta.negative? && state.start_with?("SLACK "))

      { blocking: true, key: [name, ceiling, direction, delta.positive? ? "over" : "slack"], weight: delta.abs }
    end

    # A skipped pre-repair ratchet stage may still have measured individual
    # numeric failures. Retain only those observations, never a missing audit.
    def self.snapshot(results)
      Array(results).each_with_object({}) do |result, snapshot|
        lines = signal_lines(result.body, stage: result.stage)
        if result.state == "failed"
          snapshot[result.stage] = lines
        elsif result.stage == "ratchets" && result.state == "skipped"
          measured = lines.select { |line| ratchet(line)&.fetch(:key, nil) }
          snapshot[result.stage] = measured unless measured.empty?
        end
      end
    end

    def self.signal_lines(body, stage: nil)
      lines = Array(body).map { |line| line.to_s.gsub(/\e\[[\d;]*m/, "").strip }
      lines.select do |line|
        if stage == "ratchets" && line.start_with?("ratchet0:")
          row = ratchet(line)
          !row || row[:blocking]
        elsif stage == "ratchets" && line.match?(/\Ameasure: \d+ blocking, \d+ advisory deviations; \d+ at recorded value(?:; blocking: .*|\z)/)
          false # Aggregate totals are not independent findings.
        else
          line.match?(SIGNAL)
        end
      end
    end

    def initialize(baseline)
      @baseline = baseline
    end

    def regressions(results)
      Array(results).select { |result| result.state == "failed" }.flat_map do |result|
        before = @baseline[result.stage]
        next ["#{result.stage} was green and now fails"] if before.nil?
        next ["#{result.stage}: invalid baseline evidence"] unless before.is_a?(Array) && before.all? { |line| line.is_a?(String) }

        lines = self.class.signal_lines(result.body, stage: result.stage)
        next ["#{result.stage}: failure without comparable evidence"] if lines.empty?

        lines.filter_map { |line| describe(result.stage, line, before) }
      end
    end

    private

    def describe(stage, line, before)
      if stage == "ratchets" && line.start_with?("ratchet0:")
        row = self.class.ratchet(line)
        return "#{stage}: unmeasured or uncomparable, #{line}" unless row && row[:key]

        matches = before.filter_map { |old| self.class.ratchet(old) }.select { |old| old[:key] == row[:key] }
        return "#{stage}: new, #{line}" if matches.empty?
        return "#{stage}: grew, #{line}" if row[:weight] > matches.map { |old| old[:weight] }.min

        return
      end

      same = before.select { |old| key(old) == key(line) }
      return "#{stage}: new, #{line}" if same.empty?

      now = weight(line)
      worst_before = same.filter_map { |old| weight(old) }.min
      "#{stage}: grew, #{line}" if now && worst_before && now > worst_before
    end

    # A drifted surface is the same finding whatever its detail text says, so it is matched by
    # the surface; every other line by its words with the figures stripped.
    def key(line)
      surface = line[/drifted from (\S+)/, 1]
      return "drift:#{surface}" if surface

      legacy = LEGACY_RATCHET.match(line)
      legacy ? ["legacy ratchet", legacy[1], legacy[3]] : line
    end

    # How bad a line is: an OVER row's current value, or a drift's total count of changes.
    def weight(line)
      return number(line) if line.match?(/OVER/)

      counts = line.scan(DRIFT_COUNTS).flatten.map(&:to_i)
      counts.sum unless counts.empty?
    end

    # The first figure after the name: the current value of an OVER row.
    def number(line) = line[/\s(\d+)\s*\//, 1]&.to_i
  end
end
