# frozen_string_literal: true

require_relative "log"
require_relative "provider"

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
end
