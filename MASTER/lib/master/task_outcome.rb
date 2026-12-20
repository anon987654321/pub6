# frozen_string_literal: true

require "json"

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
      return ["unknown", "no prior receipts touch #{scope_files.join(', ')}", 0.0] if relevant.empty?

      total = relevant.size
      ok_count = relevant.count(&:ok)
      ok_ratio = ok_count.to_f / total

      # Recent receipts weigh more: last 10 count double.
      recent = relevant.last(10)
      recent_ok = recent.count(&:ok)
      recent_ratio = recent_ok.to_f / recent.size

      combined = (ok_ratio * 0.4 + recent_ratio * 0.6).round(2)

      interruption_ratio = interruption_ratio(relevant, total)
      confidence = [[total.to_f / 20.0, 1.0].min, 0.1].max

      classify(combined, interruption_ratio, ok_count, total, interruption_count(relevant), confidence)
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
      "predict#{scope_files.size}: /fix #{scope_files.join(', ')} #{prediction} (#{reason}, confidence #{(confidence * 100).round}%)"
    end
  end
end
