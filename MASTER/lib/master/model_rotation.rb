# frozen_string_literal: true

require "json"
require_relative "log"
require_relative "provider"
require_relative "retry_policy"

module Master
  # Who repairs the next batch when the current model stops answering. The
  # failed model is repaired where the runtime can do it, rested where only
  # time helps, and retired with a named remedy where only the operator can.
  # Candidates are routes the operator already admitted; rotation never widens
  # disclosure or starts paying for a model.
  class ModelRotation
    REST_S = 30
    REST_CAP_S = 300
    # A machine that is offline fails every route at once. Wait it out for a
    # bounded time, then let the journal hold the batch for /resume.
    MAX_WAIT_S = 1800
    MAX_REVIVALS = 2
    # One malformed reply is an accident; a third in a row is the model.
    MAX_UNEXPLAINED = 2

    REMEDIES = [
      [/\bHTTP 401\b|\bHTTP 403\b|authentication|unauthorized|forbidden|invalid api key|_KEY is not set/i, "replace its API key"],
      [/\bHTTP 402\b|payment required|quota exhausted|billing/i, "restore its quota or billing"],
      [/\bHTTP 404\b|model not found|invalid model|not installed locally|not an installed local model/i, "correct the model name or install it"]
    ].freeze

    Slot = Struct.new(:provider, :admitted, :failures, :rested_until, :retired, :revivals, keyword_init: true)

    attr_reader :lead
    attr_accessor :council

    # candidates: -> { [Provider, ...] }, asked only once a model has failed.
    # admit: ->(provider) { true | false }, the same repair probe a lead passes.
    # revive: ->(provider) { true | false }, restarts a local model server.
    # A lead that never passed admission is listed as retired, then replaced.
    def initialize(lead, candidates:, admit:, admitted: true, council: nil, revive: nil, io: $stdout, ledger: nil,
                   max_wait: MAX_WAIT_S, sleeper: ::Kernel.method(:sleep),
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @slots = [slot(lead, admitted:)]
      @slots.first.retired = "not admitted for repository repair" unless admitted
      @lead = lead
      @council = council
      @discover = candidates
      @admit = admit
      @revive = revive
      @io = io
      @ledger = ledger
      @wait_left = max_wait
      @sleeper = sleeper
      @clock = clock
    end

    # The operator's authorized routes, best first: the named fallbacks, the
    # preferred and installed local models, then admitted free gateways. The
    # caller supplies the free gateways, whose discovery it owns.
    def self.authorized(env, io:, free: [])
      named = env["MASTER_FALLBACK_MODELS"].to_s.split(",").map(&:strip).reject(&:empty?)
      named = named.map { |spec| spec.start_with?("ollama:") ? "ollama:#{Provider.canonical_ollama_name(spec.delete_prefix('ollama:'))}" : spec }
      routes = (named | local_specs(env)).filter_map do |spec|
        Provider.from_env(env.to_h.merge("MASTER_MODEL" => spec))
      rescue Provider::Error => error
        Log.out("model", "#{spec}: #{error.message}", io: io)
        nil
      end
      (routes + free).uniq(&:label).select do |provider|
        provider.repository_access?(env).tap do |allowed|
          Log.out("model", "#{provider.label}: not authorized to receive this checkout; skipped", io: io) unless allowed
        end
      end
    end

    def self.local_specs(env)
      return [] if Provider.free_policy?(env)

      installed = Provider.installed_local_models.sort
      preferred = env["MASTER_LOCAL_MODELS"].to_s.split(",").map(&:strip).reject(&:empty?)
                                            .map { |name| Provider.canonical_ollama_name(name) }
      names = preferred & installed
      names |= installed unless env["MASTER_DISCOVER_LOCAL_MODELS"] == "0" || preferred.any?
      names.map { |name| "ollama:#{name}" }
    end
    private_class_method :local_specs

    # Call between batches: the preferred model takes over again once rested.
    def refresh
      best = @slots.find { |entry| entry.admitted && ready?(entry) }
      switch(best, "rested") if best && best.provider != @lead
      @lead
    end

    # The batch was completed; earlier failures of this model were an episode.
    def answered
      current = @slots.find { |entry| entry.provider == @lead }
      current.failures = 0 if current
    end

    # True when a model is ready to take the same batch again.
    def recover(label, message)
      return true if label != @lead.label && reseat(label, message)

      failed = @slots.find { |entry| entry.provider == @lead }
      return true if repaired?(failed, message)

      rest_or_retire(failed, message)
      advance("#{label}: #{message}")
    end

    # The next authorized model that passes the repair probe, waiting for a
    # rested one only when nobody else can work now.
    def advance(reason)
      discover!
      loop do
        chosen = @slots.find { |entry| ready?(entry) && admitted?(entry) }
        return switch(chosen, reason) if chosen
        return false unless wait_for_rest
      end
    end

    # Why nothing is left, for the operator who has to act.
    def exhausted
      @slots.map { |entry| "#{entry.provider.label}: #{entry.retired || 'still unavailable'}" }.join("; ")
    end

    def self.remedy(message)
      REMEDIES.find { |pattern, _| pattern.match?(message.to_s) }&.last
    end

    private

    def slot(provider, admitted: nil)
      Slot.new(provider:, admitted:, failures: 0, rested_until: nil, revivals: 0)
    end

    def ready?(entry) = !entry.retired && (entry.rested_until.nil? || @clock.call >= entry.rested_until)

    def discover!
      return if @discovered

      @discovered = true
      known = @slots.map { |entry| entry.provider.label }
      @discover.call.each do |provider|
        next if known.include?(provider.label)

        known << provider.label
        @slots << slot(provider)
      end
    end

    def admitted?(entry)
      return entry.admitted unless entry.admitted.nil?

      entry.admitted = @admit.call(entry.provider) ? true : false
      entry.retired = "did not pass the synthetic repair probe" unless entry.admitted
      entry.admitted
    rescue Provider::Error => error
      entry.admitted = nil
      rest_or_retire(entry, error.message)
      false
    end

    # A local server that died is restarted, and its model keeps the batch.
    def repaired?(entry, message)
      return false unless @revive && entry.provider.respond_to?(:name) && entry.provider.name == "ollama"
      return false unless RetryPolicy.transient?(message) && entry.revivals < MAX_REVIVALS

      entry.revivals += 1
      return false unless @revive.call(entry.provider)

      note("model_repair", entry.provider.label, "local model server restarted; same model continues", message)
      true
    end

    def rest_or_retire(entry, message)
      remedy = self.class.remedy(message)
      if remedy.nil? && (RetryPolicy.transient?(message) || (!RetryPolicy.permanent?(message) && entry.failures < MAX_UNEXPLAINED))
        seconds = [REST_S * (2**entry.failures), REST_CAP_S].min
        entry.failures += 1
        entry.rested_until = @clock.call + seconds
        note("model_rest", entry.provider.label, "rested #{seconds}s", message)
      else
        entry.retired = remedy || "unexplained refusal; see its receipt"
        note("model_retired", entry.provider.label, "out for this run; #{entry.retired}", message)
      end
    end

    # A reviewer that stops answering gives its seat to the lead. The council
    # is then no longer independent, and the verdict says so.
    def reseat(label, message)
      return false unless @council&.any? { |_, member| member.label == label }

      @council = @council.transform_values { |member| member.label == label ? @lead : member }
      note("model_retired", label, "reviewer seat passed to the lead; review no longer independent", message)
      true
    end

    def switch(entry, reason)
      from = @lead.label
      @lead = entry.provider
      return true if from == @lead.label

      @lead.fallback = reason == "rested" ? nil : [from, reason] if @lead.respond_to?(:fallback=)
      note("model_failover", @lead.label, "takes over from #{from}", reason)
      true
    end

    def wait_for_rest
      due = @slots.reject(&:retired).filter_map(&:rested_until).min
      return false unless due && @wait_left.positive?

      seconds = (due - @clock.call).clamp(0, @wait_left)
      return true if seconds.zero?

      Log.out("model", "every authorized model is resting; waiting #{seconds.ceil}s", io: @io)
      @wait_left -= seconds
      @sleeper.call(seconds)
      true
    end

    def note(tool, target, outcome, cause)
      Log.out("model", "#{target}: #{outcome} (#{cause.to_s.lines.first.to_s.strip[0, 160]})", io: @io)
      @ledger&.record(tool:, target:, ok: true, output: JSON.generate(outcome:, cause: cause.to_s))
    end
  end
end
