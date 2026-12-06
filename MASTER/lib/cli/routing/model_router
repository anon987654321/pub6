# frozen_string_literal: true

require_relative "model_router/provider_availability"
require_relative "model_router/route_policy"
require_relative "model_router/selection"
require_relative "availability_policy"
require_relative "provider_health"
require_relative "model_router/pool"
require_relative "model_router/hosted_endpoints"
require_relative "compute_pool"

module Master
  module CLI
    module Routing
      class ModelRouter
        # Text -> task_type classification (code_generation/refactoring/
        # architecture/review/explanation/chitchat) — separate from
        # ModelRouter's own model-selection/escalation/failover logic.
        module IntentClassification
          def classify_intent(text)
            s = text.to_s
            return :exploration if s.strip.empty?
            return :chitchat if chitchat_intent?(s)
            INTENT_PATTERNS.each { |intent, re| return intent if re.match?(s) }
            :exploration
          end

          def chitchat_greeting?(text)
            CHITCHAT_GREETING_RE.match?(text.to_s.strip)
          end

          def chitchat_intent?(text)
            trimmed = text.to_s.strip
            return true if chitchat_greeting?(trimmed)
            return true if CHITCHAT_CASUAL_RE.match?(trimmed) && trimmed.length <= CHITCHAT_CASUAL_MAX_LENGTH
            return false if MEDIA_PLAY_RE.match?(trimmed) || MEDIA_ARTIST_RE.match?(trimmed)
            return false if trimmed.length > CHITCHAT_MAX_LENGTH
            return false if trimmed.match?(%r{/|\b(?:implement|refactor|fix|deploy|scan|code|build)\b}i)
            return false if INTENT_PATTERNS.values.any? { |re| re.match?(trimmed) }

            trimmed.split.size <= 8
          end

          def preferred_for(text)
            preferred(task_type: classify_intent(text))
          end
        end

        # Uncertainty-triggered model escalation (stronger tier when a
        # response reads as low-confidence) — separate from ModelRouter's own
        # provider-availability and failover-config concerns.
        module Escalation
          def escalate?(response, threshold: DEFAULT_THRESHOLD)
            return false unless @rules.dig("routing", "escalation_enabled")

            text = response.to_s.downcase
            hits = UNCERTAINTY_PHRASES.count { |p| text.include?(p) }
            hits.to_f / UNCERTAINTY_PHRASES.size >= threshold
          end

          # One step up the chain, not a jump to the end.
          #
          # This read a single static `escalation_tier` key — "strong" by
          # default — so escalating from cheap skipped default entirely, and
          # escalating twice asked for the same tier both times.
          # fallback_chain.rb:150 caps escalation depth at 2, which only means
          # something if the second step differs from the first; until now it
          # re-requested the tier it had been given, so a retry changed
          # nothing. ESCALATION_CHAIN exists to express exactly this and
          # next_escalation_tier walks it; neither had a caller.
          #
          # The configured key stays as the fallback, for a routes entry whose
          # tier is not in the chain — routes values are sometimes a hash rather
          # than a tier name, and next_escalation_tier answers nil for those.
          def stronger_model(task_type: :exploration)
            tier = next_escalation_tier(current_tier(task_type:)) ||
                   @rules.dig("routing", "escalation_tier") || "strong"
            candidates = @rules.dig("models", tier).to_a
            return preferred(task_type:) if candidates.empty?

            healthy(candidates).max_by { |m| effective_score(m) }&.dig("id") || preferred(task_type:)
          end

          def escalate_if_low_confidence(response, current_model:, task_type: :exploration)
            return unless escalate?(response)

            strong_model = stronger_model(task_type:)
            return if current_model == strong_model

            strong_model
          end

          def tier_for_model(model_id)
            @rules.fetch("models", {}).each do |tier, models|
              return tier if models.is_a?(Array) && models.any? { |m| m["id"] == model_id }
            end
            "cheap"
          end

          def next_escalation_tier(current_tier)
            tier_index = ESCALATION_CHAIN.index(current_tier.to_s)
            return unless tier_index

            ESCALATION_CHAIN[tier_index + 1]
          end

          def confidence_threshold(task_type: :exploration)
            route = @rules.dig("routes", task_type.to_s)
            return DEFAULT_THRESHOLD unless route.is_a?(Hash)

            route.fetch("confidence_threshold", DEFAULT_THRESHOLD).to_f
          end

          def current_tier(task_type: :exploration)
            @rules.dig("routes", task_type.to_s) || @rules.dig("routes", "fallback_default") || "cheap"
          end
        end

        # Failover retry/cooldown thresholds read from data/models.yml —
        # separate from ModelRouter's own model-selection/escalation logic.
        module FailoverConfig
          def failover_max_retries
            @rules.dig("failover", "max_retries").to_i
          end

          def failover_cooldown_seconds
            val = @rules.dig("failover", "cooldown_seconds").to_i
            val.positive? ? val : 300
          end

          def failover_cooldown_tiers
            tiers = Array(@rules.dig("failover", "cooldown_tiers")).map(&:to_i).select(&:positive?)
            tiers.empty? ? [30, 60, failover_cooldown_seconds] : tiers
          end

          # Categories that stop retrying a model and move on. nil when unconfigured,
          # so the caller supplies its own default rather than this file naming a
          # constant from lib/review and depending on its load order. An unread key is
          # found by hand and held by a test; tools/audit/data_reach.rb's header says why.
          def failover_skip_categories
            configured = Array(@rules.dig("fallback_policy", "on"))
                         .map { |name| name.to_s.strip }
                         .reject(&:empty?)
                         .map(&:to_sym)
            configured.empty? ? nil : configured.freeze
          end

        end

        # Score reporting, provider-outcome recording, and runtime-registry
        # lookup — separate from ModelRouter's own model-selection logic.
        module Diagnostics
          # The outcome feeds ProviderHealth, whose score the router routes on. A provider
          # that keeps failing is parked by Io::LaneState's skip cache, the one place every
          # "may I call this model" question asks; the separate quarantine log this once
          # wrote had no reader left, so a parked provider stayed in the pool regardless.
          def record_provider_outcome(model:, status:, latency_ms: nil, error: nil)
            return unless @provider_health

            @provider_health.record(model:, status:, latency_ms:, error:)
          rescue StandardError => e
            Master::Ground::Swallow.log(e, context: "Diagnostics.record_provider_outcome")
            nil
          end

          # @capability_map is always constructed (ModelRouter#initialize), unlike
          # @provider_health above which nothing in this codebase ever passes in —
          # so this has no equivalent guard to fall silent behind. Until today
          # nothing called it: preferred(task_type:) already checks
          # @capability_map.best_model_for(task_type) first, but with zero
          # recorded outcomes that check always fell through to the static
          # weights in data/models.yml.
          def record_capability_outcome(model:, task_type:, success:, metrics: {})
            return unless task_type

            # preferred(task_type:) passes task_type straight into
            # best_model_for with no type coercion, so the key written here
            # must match whatever form the caller used (a bare symbol in
            # every real call site) or the read side never finds it.
            @capability_map.record_outcome(model, task_type, success, metrics)
          rescue StandardError => e
            Master::Ground::Swallow.log(e, context: "Diagnostics.record_capability_outcome")
            nil
          end
        end

        # How a lane treats prompt content, and whether it may carry a request
        # tagged :sensitive. The posture is an evidence field, not a guess: a
        # lane earns `anonymous` only from the provider's own written policy,
        # and every hosted lane starts `unknown` until someone cites one. The
        # local bed is `anonymous` because the operator owns the disk the
        # prompt lands on.
        #
        # `anonymous` is the only posture that may carry :sensitive work.
        # `logs_prompts` and `trains_on_data` refuse it by their own names,
        # and `unknown` refuses it because "nobody wrote the policy down" is
        # not consent.
        module PrivacyPosture
          ANONYMOUS = :anonymous
          LOGS_PROMPTS = :logs_prompts
          TRAINS_ON_DATA = :trains_on_data
          UNKNOWN = :unknown

          SENSITIVE_SAFE = [ANONYMOUS].freeze
          POSTURES = [ANONYMOUS, LOGS_PROMPTS, TRAINS_ON_DATA].to_h { |posture| [posture.to_s, posture] }.freeze
          private_constant :POSTURES

          module_function

          def parse(value) = POSTURES.fetch(value.to_s, UNKNOWN)

          def allows?(posture, sensitivity)
            return true unless sensitivity == :sensitive

            SENSITIVE_SAFE.include?(posture)
          end
        end

        include ProviderAvailability
        include Escalation
        include IntentClassification
        include FailoverConfig
        include Diagnostics
        include Pool
        include HostedEndpoints
        include Selection

        UNCERTAINTY_PHRASES = [
          "i'm not sure", "i don't know", "cannot determine",
          "unclear", "uncertain", "migh#{?t} be", "possibly",
          "probably not", "limited information", "i cannot",
          "i am unable", "i lack the", "not enough information",
          "i need more"
        ].freeze

        ESCALATION_CHAIN = %w[cheap default strong].freeze
        DEFAULT_THRESHOLD = 0.3

        def initialize(config:, root: Master::ROOT, provider_health: nil)
          @config = config
          @root = root
          @availability = AvailabilityPolicy.new(root: @root)
          @provider_health = provider_health || ProviderHealth.new(
            path: File.join(@root, "runtime", "telemetry", "provider_health.ndjson"),
          )
          @rules = load_laws
          @capability_map = Master::CLI::Routing::CapabilityMap.new(path: File.join(@root, "runtime", "telemetry", "model_capabilities.json"),
                                                                    write: Object.new.extend(Io::AtomicWrite).method(:write_atomic))
          @compute_pool = ComputePool.new(router: self, root: @root)
          start_pool_probes
        end

        # Boot and Core/Fold need the same live hosted endpoint rules without
        # constructing a full router or starting its background probe threads.
        def self.hosted_resolver(root: Master::ROOT)
          resolver = Object.new.extend(Pool).extend(HostedEndpoints)
          resolver.instance_variable_set(:@rules, Master.models_config(root:))
          resolver
        end

        def compute_pool
          @compute_pool
        end

        def api_provider_for(model_id)
          api_provider(model_id)
        end

        def capability_score(model_id, task_type: :exploration)
          @capability_map.score_for(model_id, task_type)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "model_router.capability_score", model: model_id)
          0.5
        end

        # ComputePool asks the router whether a model supports tool calls;
        # the same TOOL_CAPABLE_RE the dispatcher already builds from
        # data/models.yml#tool_capable_prefixes, not a second copy of it.
        def tool_capable?(model_id) = Review::LLMDispatcher::TOOL_CAPABLE_RE.match?(model_id.to_s.downcase)

        def record_provider_outcome(model:, status:, latency_ms: nil, error: nil)
          # Diagnostics records the health event first. This method shadows the included
          # module method, so the explicit super keeps that recording wired.
          super
          @compute_pool&.record(model:, status:, latency_ms:, error:)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "model_router.record_provider_outcome")
        end
        def record_first_token(model:, latency_ms:)
          @compute_pool&.record_first_token(model:, latency_ms:)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "model_router.record_first_token", model: model.to_s)
        end

        INTENT_PATTERNS = {
          code_generation: /\b(implement|build|add|create|write|make|generate|scaffold|port|wire)\b/i,
          refactoring: /\b(refactor|rename|clean ?up|simplify|extract|inline|dedup|consolidate|tidy)\b/i,
          architecture: /\b(design|architect|structure|plan|approach|module|boundary|layer|topology)\b/i,
          review: /\b(review|critique|audit|check|council|tribunal|inspect|evaluate|judge)\b/i,
          explanation: /\b(explain|what is|how does|why does|describe|clarify|walk me through)\b/i,
        }.freeze
        CHITCHAT_GREETING_RE =
          /\A(?:hi|hello|hey|yo|sup|howdy|good (?:morning|afternoon|evening))[!?.\u2026\s]*\z/i.freeze
        CHITCHAT_CASUAL_RE = /\b(?:how are you|what'?s up|thanks|thank you|nice to meet|good night)\b/i.freeze
        MEDIA_PLAY_RE = /\b(?:play|start|put on|spin|queue|open)\s+(?:some\s+)?(?:(?:j\s*)?dilla|radio(?:\s+bergen)?|warp\s+tunnel)\b/i.freeze
        MEDIA_ARTIST_RE = /\b(?:j\s*dilla|dilla\s+beats?|radio\s+bergen|flying\s+lotus|madlib)\b/i.freeze
        CHITCHAT_CASUAL_MAX_LENGTH = 120
        CHITCHAT_MAX_LENGTH = 80

        private

        def load_laws
          path = File.join(@root, "data", "models.yml")
          Master.load_yaml(path) || {}
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "model_router.load_laws", path:)
          {}
        end
      end
    end
  end
end
