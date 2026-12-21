# frozen_string_literal: true

require_relative "provider"
require_relative "model_probe"
require_relative "model_pool"
require_relative "log"

module Master
  # One model router serves conversation, repair and council. Every context
  # enters through the same admission gates (free policy, local-only,
  # production refusal) and the same disclosure log, so no path can silently
  # bypass an admission check or hide which model answered.
  class ModelRouter
    class << self
      # Route a model for the given context.
      #
      #   :conversation  - a single provider for chat/interactive replies
      #   :repair        - a single provider for /fix mission lead
      #   :council       - a hash of specialist => provider for council review
      #
      # Returns the provider(s), or nil when no model is configured for the
      # context. Raises Provider::Error on admission failure.
      def route(env, context:, io: $stdout)
        case context
        when :conversation then conversation(env, io: io)
        when :repair       then repair(env, io: io)
        when :council      then council(env, io: io)
        else raise ArgumentError, "unknown model context #{context.inspect}"
        end
      end

      # Single provider for conversation/chat. Uses MASTER_MODEL when set,
      # otherwise falls back to local models or the default cloud route.
      def conversation(env, io:)
        provider = Provider.from_env(env)
        Log.out("model", "conversation: #{provider.label}", io: io) if provider
        provider
      rescue Provider::Error => e
        Log.out("model", "conversation refused: #{e.message}", io: io)
        nil
      end

      # Single provider for repair mission lead. Uses MASTER_MODEL when set
      # (explicit lead), otherwise discovers local models via ModelProbe.
      # Admission is recorded in the journal by Fix.run_mission; here we only
      # select and disclose.
      def repair(env, io:)
        explicit = !env["MASTER_MODEL"].to_s.strip.empty?
        provider = if explicit
                     Provider.from_env(env)
                   else
                     select_lead(nil, env: env, io: io)
                   end
        Log.out("model", "repair: #{provider&.label || 'none'}", io: io)
        provider
      rescue Provider::Error => e
        Log.out("model", "repair refused: #{e.message}", io: io)
        nil
      end

      # Council specialists: one provider per council seat. Uses
      # MASTER_COUNCIL_MODELS when set, otherwise discovers local models.
      # Every member must pass local repair admission.
      def council(env, io:)
        discover = env["MASTER_DISCOVER_LOCAL_MODELS"] != "0"
        council = Provider.council_from_env(env, discover: discover)
        return nil unless council

        council.each do |specialist, provider|
          Log.out("model", "council #{specialist}: #{provider.label}", io: io)
        end
        council
      rescue Provider::Error => e
        Log.out("model", "council refused: #{e.message}", io: io)
        nil
      end

      # Select a repair lead from local model preferences. Mirrors Fix#select_lead
      # so repair and conversation share the same discovery logic.
      def select_lead(default, env:, io:)
        preferences = env["MASTER_LOCAL_MODELS"].to_s.strip
        return default unless env["MASTER_MODEL"].to_s.strip.empty?
        return default if preferences.empty? && default
        return default if preferences.empty? && env["MASTER_DISCOVER_LOCAL_MODELS"] == "0"

        names = preferences.empty? ? Provider.installed_local_models.sort : preferences.split(",")
        return default if names.empty?

        ModelProbe.new(env: env, io: io).select_lead(names)
      end
    end
  end
end
