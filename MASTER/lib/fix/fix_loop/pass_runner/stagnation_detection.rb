# frozen_string_literal: true

require "json"

module Master
  module Fix
    class FixLoop
      class PassRunner
        # Detects a pass making no real progress — exact repeat (oscillation),
        # the same violation recurring across N passes (cycle), or the
        # violation count holding flat across a window (plateau) — and
        # triggers rollback. Separate concern from running a pass.
        module StagnationDetection
          private

          def stagnant?(history, seen_snapshots, recurring_violations, found, pass, progressed: false)
            # A write cannot excuse an exact recurrence: streamed/model repairs
            # may change bytes while leaving the observed finding set unchanged.
            return true if oscillating?(seen_snapshots, found, pass)
            # Only consecutive non-progressing passes contribute to a plateau
            # or recurring-finding cycle. Exact oscillation remains independent.
            if progressed
              history.clear
              recurring_violations.clear
              return false
            end
            return true if recurrence_cycle?(recurring_violations, found, pass, progressed:)

            history << found.size
            plateaued?(history, found, pass)
          end

          def oscillating?(seen_snapshots, found, pass)
            snap = violation_snapshot(found)
            if seen_snapshots.include?(snap)
              @bus&.publish("fix_loop:oscillation", pass:, violations: found.size)
              @homeostat&.observe(:llm_failure)
              trigger_rollback("fix loop oscillation")
              return true
            end
            seen_snapshots << snap
            false
          end

          def recurrence_cycle?(recurring_violations, found, pass, progressed: false)
            recurring = recurring_violation(found, recurring_violations)
            return false unless recurring
            return false if progressed

            @bus&.publish("fix_loop:cycle_detected", pass:, threshold: @plateau_window, violation: recurring)
            @homeostat&.observe(:llm_failure)
            trigger_rollback("fix loop cycle detected")
            true
          end

          def plateaued?(history, found, pass)
            window = @plateau_window
            return false unless history.size >= window && history.last(window).uniq.size == 1

            @bus&.publish("fix_loop:plateau", pass:, violations: found.size)
            @homeostat&.observe(:llm_failure)
            true
          end

          def recurring_violation(found, recurring_violations)
            current = found.to_h { |v| [violation_key(v), v] }
            (recurring_violations.keys - current.keys).each { |key| recurring_violations.delete(key) }
            current.each_key { |key| recurring_violations[key] += 1 }
            current.values.find { |violation| recurring_violations[violation_key(violation)] >= @plateau_window }
          end

          def violation_snapshot(found)
            entries = found.map { |v| [violation_key(v).to_s, v[:severity].to_s] }.sort
            Digest::SHA256.hexdigest(JSON.generate(entries))
          end

          def violation_key(v)
            return v.evidence_key if v.respond_to?(:evidence_key)
            "#{v[:law]}:#{v[:file]}:#{v[:line]}:#{v[:fingerprint]}"
          end

          def trigger_rollback(message)
            result = @committer.abort_transaction!
            @bus&.publish("fix_loop:transaction_rollback", reason: message, result: result&.to_s)
          rescue StandardError => e
            @bus&.publish("fix_loop:rollback_error", error: e.message)
          end
        end
      end
    end
  end
end
