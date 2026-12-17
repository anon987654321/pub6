# frozen_string_literal: true

module Master
  # Turns a reply plus observed receipts into a status. The model proposes a
  # status; receipts decide whether PASS stands.
  module Verdict
    STATUS_LINE = /^[ \t]*status:[ \t]*(PASS|FAIL|INCONCLUSIVE|REFUSED)[ \t]*\r?$/i
    HYPOTHETICAL = /\b(would|could|might|should|will|shall|plan|intend|expect|hope|probably|likely|perhaps|maybe)\b/i
    UNVERIFIED = "no passing check ran after the last change"

    module_function

    def judge(reply, ledger, scope:)
      claimed = claimed_status(reply)
      return result("INCONCLUSIVE", "reply requires exactly one final status line", reply) unless claimed
      return result(claimed, "reported by the model", reply) if %w[FAIL REFUSED].include?(claimed)

      gaps = evidence_gaps(reply)
      return result("INCONCLUSIVE", "declared evidence gaps: #{gaps.join('; ')}", reply) if gaps.any?
      return result(claimed, "reported by the model", reply) unless claimed == "PASS"

      gap = ledger.integration_gap
      return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: #{gap}", reply) if gap

      check = ledger.verification
      if ledger.writes.any? && check.nil?
        return result("INCONCLUSIVE", "changed #{ledger.written_paths.join(', ')}; #{UNVERIFIED}", reply, cause: :verification_pending)
      end

      observed = ledger.receipts.select(&:observation?)
      return result("INCONCLUSIVE", "PASS reported without a successful observation", reply) if observed.empty?

      assess_claim(reply, ledger, check, observed)
    end

    # The repair engine supplies observations and lazy review instruments.
    # Per-pass critique reviews writes inside the loop; the closing gates
    # still spend on perception or council only after the cheap deterministic
    # floors, and recorded critique objections stay visible on those floors.
    def repair(changed:, verified:, remaining:, outcomes:, stop_reason:, architecture:, unadmitted:, evidence:, perception:, council:, critique: nil)
      objection = critique&.call
      suffix = objection ? "; pass critique raised: #{objection}" : ""
      worst = outcomes.map(&:status).find { |status| %w[REFUSED FAIL].include?(status) }
      return result(worst, "the model reported #{worst}#{suffix}") if worst
      return result("FAIL", "#{remaining.findings.size} findings remain#{suffix}") if remaining.findings.any?
      return result("INCONCLUSIVE", stop_reason) if stop_reason
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run#{suffix}", cause: :verification_failed) unless verified
      return result("INCONCLUSIVE", "#{remaining.skipped.size} files not scanned") if remaining.skipped.any?
      return result("INCONCLUSIVE", "unadmitted paths: #{unadmitted.join(', ')}") if unadmitted.any?

      dangling = Array(architecture[:missing_local_dependencies]).select { |_, target| evidence.removed_paths.include?(target) }
      if dangling.any?
        return result("INCONCLUSIVE", "removed source still has literal callers: #{dangling.map { |from, to| "#{from} -> #{to}" }.join(', ')}")
      end
      gap = evidence.integration_gap
      return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: #{gap}") if gap

      surfaces = perception.call
      return result("INCONCLUSIVE", "rendered or listening evidence unavailable for #{surfaces.join(', ')}", cause: :perception_pending) if surfaces.any?

      open = outcomes.find { |outcome| outcome.status == "INCONCLUSIVE" && !closing_test_resolves?(outcome, verified) }
      return result("INCONCLUSIVE", "a repair pass ended INCONCLUSIVE: #{open.reason}") if open

      council_gap = council.call
      return result("INCONCLUSIVE", council_gap, cause: :council_review) if council_gap

      summary = changed.empty? ? "no findings, nothing changed" : "#{changed.size} files changed; checks passed"
      result("PASS", "#{summary}; scoped checks only, not proof of every law")
    end

    # A model can identify a missing observation, not manufacture its proof.
    # Keep all declared gaps; even malformed declarations block acceptance.
    def claimed_status(reply)
      text = reply.to_s
      statuses = text.scan(STATUS_LINE).flatten
      return unless statuses.size == 1 && text.rstrip.lines.last&.match?(STATUS_LINE)

      statuses.first.upcase
    end

    def evidence_gaps(reply)
      reply.to_s.each_line.filter_map do |line|
        next unless line.match?(/\A[ \t]*evidence-gap:/i)

        detail = line.sub(/\A[ \t]*evidence-gap:[ \t]*/i, "").strip
        detail.empty? ? "unspecified evidence gap" : detail
      end
    end

    def closing_test_resolves?(outcome, verified)
      verified && outcome.status == "INCONCLUSIVE" && outcome.cause == :verification_pending
    end

    def assess_claim(reply, ledger, check, observed)
      evidence_id = (check || observed.last).id
      if (word = closing(reply)[HYPOTHETICAL])
        return result("FAIL", "ANTI_SIMULATION: hypothetical language in a completion claim: #{word}", reply)
      end
      return result("FAIL", "TRUTHFUL_STATUS: claim cites no evidence", reply) unless evidence_id
      unless observed.any? { |receipt| receipt.id == evidence_id }
        return result("FAIL", "TRUTHFUL_STATUS: claim cites unknown evidence #{evidence_id}", reply)
      end

      review = ledger.writes.any? ? "; model contextual review recorded, not independent proof" : ""
      review += "; syntax only, behavior unverified" if check&.verification == "syntax"
      result("PASS", "supported by #{evidence_id} (#{ledger.receipts.size} receipts)#{review}", reply)
    end

    # The paragraph that states the outcome: the last one before the status line.
    def closing(reply)
      body = reply.to_s.sub(STATUS_LINE, "")
      body.split(/\n\s*\n/).map(&:strip).reject(&:empty?).last.to_s
    end

    def result(status, reason, reply = "", cause: nil) = Result.new(status: status, reason: reason, reply: reply, cause: cause)
  end
end
