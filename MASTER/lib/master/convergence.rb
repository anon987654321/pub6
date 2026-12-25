# frozen_string_literal: true

require "digest"
require "json"

module Master
  # Reads successive scan measurements and states what changed between them.
  # A repair that resolves a security finding is not equivalent to one that
  # moves a lint finding to a new path, even when the finding count is equal.
  # The Fix kernel records these observations; it still owns the verdict.
  module Convergence
    # Severity follows the principle a detector enforces, not the volume of
    # text a model wrote about it.
    HIGH = %w[
      UNSAFE_CALLS NO_SILENT_RESCUE PRESERVE_FIRST
      CONSTITUTIONAL_INTEGRITY AUTHORIZATION MONEY_TRANSITIONS FOREIGN_WORK
    ].freeze
    HIGH_LAW = /(?:sql|unsafe|rescue|secret|token|auth|permission|migration|schema|pf_|dns|deploy|rc_block)/i
    LOW_LAW = /(?:lint|debugger|long_method|comment|prose|whitespace|format)/i

    Report = Struct.new(:status, :semantic, :severity_before, :severity_after, :resolved,
                        :introduced, :relocated, :bytes_delta, :perceptual_delta,
                        keyword_init: true) do
      def regressed? = status == :regressed
    end

    module_function

    # A path-free view: the same defect on another file is the same semantic
    # state. Line numbers are deliberately excluded; edits shift them.
    def semantic(measure)
      findings = Array(measure[:findings]).map { |finding| identity(finding) }
      counts = architecture_counts(measure.fetch(:architecture, {}))
      Digest::SHA256.hexdigest(JSON.generate([findings.sort, counts]))
    end

    # Counts only: the same architecture measured over a different path is a
    # different tree, and that is already a mechanical difference.
    def architecture_counts(observation)
      observation.sort.map do |key, value|
        "#{key}=#{value.is_a?(Array) ? value.size : value}"
      end
    end

    # A byte-level fingerprint catches oscillation between two revisions.
    def fingerprint(measure)
      Digest::SHA256.hexdigest(JSON.generate([Array(measure[:findings]).sort,
                                              Array(measure[:identities]).sort]))
    end

    def identity(finding)
      text = finding.to_s
      law = text[%r{: ([^ ]+) \(([^)]+)\) }, 1] || text
      message = text.sub(/\A.*?\d+: /, "").sub(/\A#{Regexp.escape(law.to_s)} \([^)]*\) /, "")
      [law, message]
    end

    def path(finding)
      finding.to_s[/\A(.+?):\d+: /, 1]
    end

    def severity(finding)
      # Prefer the structured weight on Law::Finding when present.
      return finding.severity if finding.respond_to?(:severity)

      text = finding.to_s
      return 3 if HIGH.any? { |principle| text.include?("(#{principle})") }
      return 3 if HIGH_LAW.match?(text)
      return 1 if LOW_LAW.match?(text)

      2
    end

    def severity_weight(findings)
      Array(findings).sum { |finding| severity(finding) }
    end

    def sorted_by_severity(findings)
      Array(findings).sort_by { |finding| [-severity(finding), finding.to_s] }
    end

    # Findings that persist but changed file: complexity was relocated rather
    # than removed. A finding that also changed its message is new work.
    def relocated(before, after)
      moved = Array(before).group_by { |finding| identity(finding) }
      Array(after).filter_map do |finding|
        key = identity(finding)
        previous = moved[key]
        next unless previous

        from = previous.map { |old| path(old) }.uniq
        to = path(finding)
        { finding: finding.to_s, from: from } unless from.include?(to)
      end
    end

    def perceptual_delta(before, after)
      return nil unless before.is_a?(Hash) && after.is_a?(Hash)

      failures = ->(reviews) { reviews.count { |_, review| review[:status] == "FAIL" } }
      failures.call(before) - failures.call(after)
    end

    # Positive means fewer failures. Lower severity weight, fewer findings and
    # fewer bytes are each improvements; a rise in any is a regression lead.
    def report(before, after, perceptual_before: nil, perceptual_after: nil)
      resolved = Array(before[:findings]) - Array(after[:findings])
      introduced = Array(after[:findings]) - Array(before[:findings])
      weight_before = severity_weight(before[:findings])
      weight_after = severity_weight(after[:findings])
      moved = relocated(before[:findings], after[:findings])
      status =
        if weight_after < weight_before then :improved
        elsif weight_after > weight_before then :regressed
        elsif semantic(before) == semantic(after) && moved.any? then :relocated
        else :plateau
        end

      Report.new(status: status, semantic: semantic(after), severity_before: weight_before,
                 severity_after: weight_after, resolved: resolved, introduced: introduced,
                 relocated: moved,
                 bytes_delta: after.fetch(:bytes, 0) - before.fetch(:bytes, 0),
                 perceptual_delta: perceptual_delta(perceptual_before, perceptual_after))
    end

    # Retain the strongest observed state: lowest severity weight, then fewest
    # findings, then fewest bytes. Never prefer a larger tree on a tie.
    def best(measurements)
      Array(measurements).min_by do |measure|
        [severity_weight(measure[:findings]), Array(measure[:findings]).size, measure.fetch(:bytes, 0)]
      end
    end

    def to_h(report)
      { status: report.status, semantic: report.semantic, severity_before: report.severity_before,
        severity_after: report.severity_after, resolved: report.resolved.size,
        introduced: report.introduced.size, relocated: report.relocated.size,
        bytes_delta: report.bytes_delta, perceptual_delta: report.perceptual_delta }
    end
  end

  # Which failing cases a run inherited, fixed or introduced. Counts alone
  # cannot say that a repair fixed one test and broke another, so read the
  # suite's own failure blocks and compare them by name.
  module TestDelta
    CASE = /^\s*\d+\) (?:Failure|Error):\n\s*([A-Za-z0-9_:]+)#(\w+)/

    module_function

    def failing_cases(output)
      output.to_s.scan(CASE).map { |klass, name| "#{klass}##{name}" }.uniq
    end

    # nil when neither run reported an output, so a first run is not a delta.
    def compare(parent_output, child_output)
      return nil if parent_output.nil? && child_output.nil?

      parent = failing_cases(parent_output)
      child = failing_cases(child_output)
      { inherited: child & parent, fixed: parent - child, introduced: child - parent }
    end

    def line(delta)
      return nil unless delta

      parts = ["#{delta[:inherited].size} inherited", "#{delta[:introduced].size} new",
               "#{delta[:fixed].size} fixed"]
      text = parts.join(", ")
      return text if delta[:introduced].empty? && delta[:fixed].empty?

      named = (delta[:introduced] + delta[:fixed]).first(3).join(", ")
      "#{text} (#{named})"
    end
  end
end
