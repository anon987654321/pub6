# frozen_string_literal: true

module Master
  # Turns a reply plus observed receipts into a status. The model proposes a
  # status; receipts decide whether PASS stands. Claim checks are delegated to
  # MinimalMaster so the claim rules keep one owner.
  module Verdict
    STATUS_LINE = /^\s*status:\s*(PASS|FAIL|INCONCLUSIVE|REFUSED)\b/i
    UNVERIFIED = "no passing check ran after the last change"

    module_function

    def judge(reply, ledger, scope:)
      claimed = reply.to_s[STATUS_LINE, 1]&.upcase
      return result("INCONCLUSIVE", "reply carries no status line", reply) unless claimed
      return result(claimed, "reported by the model", reply) unless claimed == "PASS"

      unread = ledger.unread_changes
      unless unread.empty?
        return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: missing original or final read: #{unread.join(', ')}", reply)
      end

      if ledger.unreviewed_changes.any?
        return result("INCONCLUSIVE", "SEAMLESS_INTEGRATION: contextual review missing after last change", reply)
      end

      check = ledger.verification
      if ledger.writes.any? && check.nil?
        return result("INCONCLUSIVE", "changed #{ledger.written_paths.join(', ')}; #{UNVERIFIED}", reply)
      end

      observed = ledger.receipts.select(&:observation?)
      return result("INCONCLUSIVE", "PASS reported without a successful observation", reply) if observed.empty?

      assess_claim(reply, scope, ledger, check, observed)
    end

    def assess_claim(reply, scope, ledger, check, observed)
      evidence_id = (check || observed.last).id
      claims = [{ kind: "completion", text: closing(reply), evidence_id: evidence_id }]
      commands = observed.to_h { |r| [r.id, r.to_h] }
      minimal = MinimalMaster.new(task: "scope: #{scope}", evidence: { claims: claims, commands: commands }).evaluate
      return result(minimal[:status], "#{minimal[:rule]}: #{minimal[:detail]}", reply) unless minimal[:status] == "PASS"

      review = ledger.writes.any? ? "; model contextual review recorded, not independent proof" : ""
      result("PASS", "supported by #{evidence_id} (#{ledger.receipts.size} receipts)#{review}", reply)
    end

    # The paragraph that states the outcome: the last one before the status line.
    def closing(reply)
      body = reply.to_s.sub(STATUS_LINE, "")
      body.split(/\n\s*\n/).map(&:strip).reject(&:empty?).last.to_s
    end

    def result(status, reason, reply) = Result.new(status: status, reason: reason, reply: reply)
  end
end
