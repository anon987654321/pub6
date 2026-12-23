# frozen_string_literal: true

require "json"
require "digest"

module Master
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
