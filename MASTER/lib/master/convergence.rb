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

  # Predicts /fix outcome from observed receipts. Evidence-based, not a
  # guarantee: a green prediction still needs the full verification run.
  module TaskOutcome
    module_function

    # Predict whether a /fix on the given scope is likely to converge.
    # Returns [prediction, reason, confidence] where prediction is one of
    # "likely", "unlikely", "unknown".
    def predict(scope_files, ledger:, root:)
      receipts = ledger.receipts
      return ["unknown", "no prior receipts to learn from", 0.0] if receipts.empty?

      relevant = relevant_receipts(scope_files, receipts)
      return ["unknown", "no prior receipts touch #{scope_label(scope_files)}", 0.0] if relevant.empty?

      analyze(relevant)
    end

    # One path speaks for itself; a tree of them is a count, not a transcript.
    def scope_label(scope_files)
      scope_files.one? ? scope_files.first : "#{scope_files.size} files"
    end

    # Prequential score for a scope: for each terminal receipt in order, predict
    # from the receipts before it and score the outcome, so no receipt is scored
    # against knowledge of itself. Rows carry a SHA-256 receipt identity. Returns
    # {score:, baseline:, n:, rows:}; baseline is the constant majority predictor.
    def score(scope_files, ledger:, root:)
      receipts = relevant_receipts(scope_files, ledger.receipts)
      return { score: 0.0, baseline: 0.0, n: 0, rows: [] } if receipts.empty?

      rows = receipts.each_with_index.map do |receipt, index|
        prior = receipts[0...index]
        predicted = prior.empty? ? "unknown" : analyze(prior).first
        actual = receipt.ok ? "likely" : "unlikely"
        { receipt: Digest::SHA256.hexdigest(receipt.to_h.to_json), predicted:, actual:, correct: predicted == actual }
      end
      n = rows.size
      { score: rows.count { |row| row[:correct] }.to_f / n, baseline: baseline_score(receipts), n:, rows: }
    end

    def baseline_score(receipts)
      hits = receipts.each_with_index.count do |receipt, index|
        prior = receipts[0...index]
        majority = prior.empty? ? "unknown" : (prior.count(&:ok) * 2 > prior.size ? "likely" : "unlikely")
        majority == (receipt.ok ? "likely" : "unlikely")
      end
      receipts.empty? ? 0.0 : hits.to_f / receipts.size
    end

    # Classify a receipt list, ignoring which scope it came from; used by the
    # prequential score, which classifies one receipt at a time from its priors.
    def analyze(receipts)
      return ["unknown", "no receipts", 0.0] if receipts.empty?

      total = receipts.size
      ok_count = receipts.count(&:ok)
      recent = receipts.last(10)
      recent_ratio = recent.count(&:ok).to_f / recent.size
      combined = ((ok_count.to_f / total) * 0.4 + recent_ratio * 0.6).round(2)
      interruptions = interruption_count(receipts)
      confidence = [[total.to_f / 20.0, 1.0].min, 0.1].max
      classify(combined, interruption_ratio(receipts, total), ok_count, total, interruptions, confidence)
    end

    def relevant_receipts(scope_files, receipts)
      scope_set = scope_files.to_set
      receipts.select { |r|
        next false unless r.target
        target_tree = r.target.split("/").first
        scope_set.include?(target_tree) || scope_set.include?(r.target)
      }
    end

    def interruption_count(receipts)
      receipts.count { |r|
        %w[provider_error provider_context_overflow agent_stop unresolved_findings].include?(r.tool) && !r.ok
      }
    end

    def interruption_ratio(receipts, total)
      interruption_count(receipts).to_f / total
    end

    def classify(combined, interruption_ratio, ok_count, total, interruption_count, confidence)
      if combined >= 0.8 && interruption_ratio < 0.2
        ["likely", "#{ok_count}/#{total} relevant receipts succeeded; #{interruption_count} interruptions", confidence]
      elsif combined <= 0.4 || interruption_ratio >= 0.5
        ["unlikely", "#{ok_count}/#{total} relevant receipts succeeded; #{interruption_count} interruptions", confidence]
      else
        ["unknown", "#{ok_count}/#{total} relevant receipts succeeded; #{interruption_count} interruptions", confidence]
      end
    end

    # Summarize the outcome history for a scope as a one-line dmesg record.
    def summary(scope_files, ledger:, root:)
      prediction, reason, confidence = predict(scope_files, ledger: ledger, root: root)
      "predict#{scope_files.size}: /fix #{scope_label(scope_files)} #{prediction} (#{reason}, confidence #{(confidence * 100).round}%)"
    end
  end
end
