# frozen_string_literal: true

module Master
  # Turns a reply plus observed receipts into a status. The model proposes a
  # status; receipts decide whether PASS stands. Claim checks are delegated to
  # MinimalMaster so the claim rules keep one owner.
  module Verdict
    STATUS_LINE = /^\s*status:\s*(PASS|FAIL|INCONCLUSIVE|REFUSED)\b/i

    module_function

    def judge(reply, ledger, scope:)
      claimed = reply.to_s[STATUS_LINE, 1]&.upcase
      return result("INCONCLUSIVE", "reply carries no status line", reply) unless claimed
      return result(claimed, "reported by the model", reply) unless claimed == "PASS"
      return result("INCONCLUSIVE", "PASS reported without any observation", reply) if ledger.receipts.empty?

      check = ledger.verification
      if ledger.writes.any? && check.nil?
        paths = ledger.written_paths.join(", ")
        return result("INCONCLUSIVE", "changed #{paths}; no passing check ran after the last change", reply)
      end

      evidence_id = (check || ledger.receipts.last).id
      claims = [{ kind: "completion", text: closing(reply), evidence_id: evidence_id }]
      commands = ledger.receipts.to_h { |r| [r.id, r.to_h] }
      minimal = MinimalMaster.new(task: "scope: #{scope}", evidence: { claims: claims, commands: commands }).evaluate
      return result(minimal[:status], "#{minimal[:rule]}: #{minimal[:detail]}", reply) unless minimal[:status] == "PASS"

      result("PASS", "supported by #{evidence_id} (#{ledger.receipts.size} receipts)", reply)
    end

    # The paragraph that states the outcome: the last one before the status line.
    def closing(reply)
      body = reply.to_s.sub(STATUS_LINE, "")
      body.split(/\n\s*\n/).map(&:strip).reject(&:empty?).last.to_s
    end

    def result(status, reason, reply) = Result.new(status: status, reason: reason, reply: reply)
  end
end
