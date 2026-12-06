# frozen_string_literal: true

module Master
  module CLI
    module Routing
      # Availability is a runtime constraint, not a provider preference. The
      # policy names the lowest useful capability we may descend to and the
      # maximum age of health evidence before a cloud lane becomes inconclusive.
      class AvailabilityPolicy
        LEVELS = %w[L0 L1 L2 L3 L4].freeze
        DEFAULTS = {
          "health_freshness_s" => 120,
          "dispatch_deadline_s" => 90,
          "ladder_floor" => {
            "interactive" => "L2",
            "batch_scan" => "L1",
          },
          "degrade" => {
            "council" => [7, 3, 1],
          },
        }.freeze

        def initialize(config: nil, root: Master::ROOT)
          @root = root
          @config = config || load_config
        end

        def health_freshness_s
          positive_integer(@config["health_freshness_s"], DEFAULTS["health_freshness_s"])
        end

        # A repair must report a provider failure quickly enough to preserve its
        # own run budget. Operators can widen this explicitly for a known slow
        # lane; a silent five-minute wait is not useful progress.
        def dispatch_deadline_s
          env = ENV["MASTER_DISPATCH_DEADLINE_S"].to_s.strip
          return positive_integer(env, DEFAULTS["dispatch_deadline_s"]) unless env.empty?

          positive_integer(@config["dispatch_deadline_s"], DEFAULTS["dispatch_deadline_s"])
        end

        def ladder_floor(operation)
          floors = DEFAULTS["ladder_floor"].merge(@config.fetch("ladder_floor", {}).to_h)
          floors.fetch(operation.to_s, floors.fetch("interactive"))
        end

        def council_sizes
          sizes = Array(@config.dig("degrade", "council") || DEFAULTS.dig("degrade", "council")).filter_map do |size|
            Integer(size)
          rescue ArgumentError, TypeError
            nil
          end
          sizes.select(&:positive?)
        end

        def council_target(current:, local_posture:, scarce:, local_only: false)
          current = current.to_i
          return 0 if current <= 0

          sizes = council_sizes
          target = if scarce
                     sizes.last
                   elsif local_only
                     sizes[-2]
                   elsif local_posture
                     sizes.first
                   else
                     current
                   end
          [target || current, current].min
        end

        def level_for(model_id)
          id = model_id.to_s
          model = Master::Io::ModelId
          return "L3" if model.web_chat?(id) || model.replicate?(id) || model.free_suffix?(id)
          return "L2" if model.ollama?(id) || model.local_server?(id)
          "L4"
        end

        def meets_floor?(model_id, operation: :interactive)
          LEVELS.index(level_for(model_id)) >= LEVELS.index(ladder_floor(operation))
        end

        private

        def load_config
          data = Master.load_yaml(File.join(@root, "data", "runtime.yml"), default: {}) || {}
          data["availability"].is_a?(Hash) ? data["availability"] : {}
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "availability_policy.load_config")
          {}
        end

        def positive_integer(value, fallback)
          parsed = Integer(value)
          parsed.positive? ? parsed : fallback
        rescue ArgumentError, TypeError
          fallback
        end
      end
    end
  end
end
