# frozen_string_literal: true

require_relative "evidence"
require_relative "deliberation"
require_relative "voice_profile"

module Master
  module Review
    module Council
      # Evidence-first orchestration shared by UI, sound, Dilla, /fix and
      # future information-flow, 3D, particle, face and body probes.
      class Tribunal
        def initialize(agent:, event_bus: nil, judge_enabled: true, speak_personas: false, candidate_limit: nil)
          @agent = agent
          @bus = event_bus
          @judge_enabled = judge_enabled
          @speak_personas = speak_personas
          @candidate_limit = candidate_limit
        end

        def review(evidence:, personas:, context:, image: nil, required_veto_roles: [])
          bundle = normalize(evidence)
          blocker = blocker_for(bundle)
          return inconclusive(bundle, blocker) if blocker

          payload = bundle.map(&:prompt).join("\n\n")
          @bus&.publish(:tribunal_observed, evidence: bundle.map(&:to_h))

          result = deliberate(payload, personas:, context:, image:, required_veto_roles:)
          return result unless result.ok?

          publish_synthesis(result.value!, bundle)
          result
        end

        private

        def blocker_for(bundle)
          return "no evidence" if bundle.empty?
          return "all probes failed or are inconclusive" if
            bundle.none?(&:actionable?) && bundle.none? { |item| item.status == :observed }

          nil
        end

        def deliberate(payload, personas:, context:, image:, required_veto_roles:)
          Deliberation.new(
            personas:,
            agent: @agent,
            event_bus: @bus,
            judge_enabled: @judge_enabled,
            voice_personas: @speak_personas,
            candidate_limit: @candidate_limit,
            local_only: true,
          ).review_convergent(payload, context:, image:, required_veto_roles:)
        end

        def publish_synthesis(value, bundle)
          @bus&.publish(
            :tribunal_synthesized,
            evidence_count: bundle.size,
            actionable_count: bundle.count(&:actionable?),
            feedback_count: Array(value).size,
            voice_personas: @speak_personas,
          )
        end

        def normalize(value)
          # Array() turns a lone Hash into key/value pairs, so one record is wrapped first.
          (value.is_a?(Hash) ? [value] : Array(value)).filter_map do |item|
            case item
            when Evidence then item
            when Hash then Evidence.new(**symbolize(item))
            end
          end
        end

        def symbolize(hash)
          hash.each_with_object({}) { |(key, value), result| result[key.to_sym] = value }
        end

        def inconclusive(bundle, reason)
          Master::Result.ok({
            status: :inconclusive,
            reason:,
            evidence: bundle.map(&:to_h),
            feedback: [],
          })
        end
      end
    end
  end
end
