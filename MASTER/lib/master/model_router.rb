# frozen_string_literal: true

require_relative "provider"
require_relative "model_probe"
require_relative "log"

module Master

  # Round-robin across multiple keyless free-gateway endpoints so one
  # rate-limited route does not poison a whole repair mission. The pool
  # skips models returning 429/5xx and advances to the next, wrapping
  # around once all candidates have been tried.
  class ModelPool
    # specs: array of ["provider:model", ...]
    def initialize(specs, env: ENV, io: $stdout)
      @specs = specs
      @env = env
      @io = io
      @index = 0
      @cooled_until = {}
      @skipped = []
    end

    # What the last selection passed over, and why. A run that fell back to
    # another model made a substitution, not a free choice.
    attr_reader :skipped

    # The next available provider, skipping rate-limited or failing ones.
    def next
      @skipped = []
      @specs.size.times do
        spec = @specs[@index % @specs.size]
        @index += 1

        if cooled?(spec)
          @skipped << [key_for(spec), "cooled"]
          Log.out("model", "pool: #{key_for(spec)} cooled until #{cooldown_for(spec)}; skipping", io: @io)
          next
        end

        provider = provider_for(spec)
        return provider if provider

        # Provider construction failed (bad key, unknown provider, etc.).
        @skipped << [key_for(spec), "unavailable"]
        Log.out("model", "pool: #{key_for(spec)} unavailable; skipping", io: @io)
      end
      nil
    end

    # Mark spec as rate-limited until the given seconds have elapsed.
    def cooldown(spec, seconds)
      key = key_for(spec)
      @cooled_until[key] = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      Log.out("model", "pool: #{key} rate-limited; cooled for #{seconds}s", io: @io)
    end

    private

    def key_for(spec)
      spec.is_a?(Master::Provider) ? spec.label : spec
    end

    def cooled?(spec)
      return false unless (until_ts = @cooled_until[key_for(spec)])
      return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= until_ts

      true
    end

    def cooldown_for(spec)
      until_ts = @cooled_until[key_for(spec)]
      remaining = until_ts - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      remaining.positive? ? "#{remaining.to_i}s" : "expired"
    end

    def provider_for(spec)
      # Already a Provider object from free_repair_candidates; reuse it.
      return spec if spec.is_a?(Master::Provider)

      name, model = spec.split(":", 2)
      preset = Master::Provider::PRESETS.fetch(name) { raise Provider::Error, "unknown provider #{name}" }
      base = @env[preset[:base_env].to_s] || preset[:base]
      key = nil
      Master::Provider.new(name: name, model: model, key: key, base: base,
                           format: preset[:format],
                           timeout: Master::Provider.model_timeout(@env),
                           external_review: false)
    rescue StandardError => e
      Log.out("model", "pool: #{spec} provider failed (#{e.class}): #{e.message}", io: @io)
      nil
    end
  end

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
