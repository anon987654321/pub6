# frozen_string_literal: true

require "date"
require "yaml"

module Master
  # StandingIntents reads and validates obligations from
  # data/standing_intents.yml and computes their live state from trigger,
  # expiry and cooldown. An intent carries an expiry and cooldown so an
  # obligation cannot live only as prose that no lane can read
  # (llm_technique_advisory_glm_20261219.md, candidate 1). The loader
  # validates and computes; it never mutates. A session that acts on an
  # intent moves its state here and names the receipt that acted.
  module StandingIntents
    MASTER_ROOT = File.expand_path("../..", __dir__).freeze
    LEDGER_PATH = File.join(MASTER_ROOT, "data/standing_intents.yml").freeze

    Error = Class.new(StandardError)

    REQUIRED = %w[id obligation trigger expiry cooldown_days state source].freeze
    OPTIONAL = %w[last_fired].freeze
    TERMINAL = %w[done cancelled].freeze

    module_function

    def load(path = LEDGER_PATH)
      data = YAML.safe_load_file(File.expand_path(path))
      validate_document!(data)
    end

    def validate_document!(data)
      unless data.is_a?(Hash)
        raise Error, "standing_intents: expected a mapping"
      end

      unless data["schema"] == 1
        raise Error, "standing_intents: unknown schema #{data["schema"].inspect}"
      end

      %w[states trigger_kinds intents].each do |key|
        raise Error, "standing_intents: missing #{key}" unless data.key?(key)
      end

      unless data.fetch("states").is_a?(Array) &&
             data.fetch("trigger_kinds").is_a?(Array) &&
             data.fetch("intents").is_a?(Array)
        raise Error, "standing_intents: states, trigger_kinds and intents must be sequences"
      end

      ids = data.fetch("intents").map { |intent| validate_intent!(data, intent) }
      if ids.uniq.size != ids.size
        raise Error, "standing_intents: duplicate ids"
      end

      data
    end

    def validate_intent!(data, intent)
      unless intent.is_a?(Hash)
        raise Error, "standing_intents: intent must be a mapping"
      end

      id = intent["id"].to_s
      missing = REQUIRED - intent.keys
      unknown = intent.keys - REQUIRED - OPTIONAL
      unless missing.empty? && unknown.empty?
        parts = []
        parts << "missing #{missing.join(", ")}" unless missing.empty?
        parts << "unknown #{unknown.join(", ")}" unless unknown.empty?
        raise Error, "standing_intents #{id}: #{parts.join("; ")}"
      end

      unless data.fetch("states").include?(intent.fetch("state"))
        raise Error, "standing_intents #{id}: unknown state #{intent["state"].inspect}"
      end

      validate_trigger!(data, intent.fetch("trigger"), id)
      validate_date!(intent, "expiry", id)
      validate_date!(intent, "last_fired", id)
      cooldown = intent["cooldown_days"]
      if cooldown && !(cooldown.is_a?(Integer) && cooldown.positive?)
        raise Error, "standing_intents #{id}: cooldown_days must be a positive integer or null"
      end

      id
    end

    def validate_trigger!(data, trigger, id)
      unless trigger.is_a?(Hash)
        raise Error, "standing_intents #{id}: trigger must be a mapping"
      end

      kind = trigger["kind"]
      unless data.fetch("trigger_kinds").include?(kind)
        raise Error, "standing_intents #{id}: unknown trigger kind #{kind.inspect}"
      end

      case kind
      when "time"
        begin
          Date.iso8601(trigger.fetch("at"))
        rescue Date::Error, KeyError
          raise Error, "standing_intents #{id}: time trigger needs an ISO at date"
        end
      when "count"
        validate_count_trigger!(trigger, id)
      end
      trigger
    end

    def validate_count_trigger!(trigger, id)
      begin
        trigger.fetch("source")
        trigger.fetch("record_kind")
        at_least = trigger.fetch("at_least")
      rescue KeyError
        raise Error, "standing_intents #{id}: count trigger needs source, record_kind and at_least"
      end

      unless at_least.is_a?(Integer) && at_least.positive?
        raise Error, "standing_intents #{id}: at_least must be a positive integer"
      end
    end

    def validate_date!(intent, field, id)
      value = intent[field]
      return if value.nil?

      begin
        Date.iso8601(value)
      rescue Date::Error
        raise Error, "standing_intents #{id}: #{field} must be an ISO date or null"
      end
    end

    # The live state of every intent at +now+: a pending intent turns due
    # when its trigger holds and its cooldown has passed, and expired when
    # the expiry passes first. Terminal states are returned as recorded.
    # The caller supplies both the ledger data and a counts function; state
    # computation never reads files itself.
    def evaluate(data:, now: Date.today, counts:)
      data.fetch("intents").map do |intent|
        [intent.fetch("id"), live_state(intent, now: now, counts: counts)]
      end
    end

    def live_state(intent, now:, counts:)
      recorded = intent.fetch("state")
      return recorded if TERMINAL.include?(recorded)

      expiry = intent["expiry"]
      return "expired" if expiry && Date.iso8601(expiry) < now

      if resting?(intent, now: now) || !trigger_holds?(intent.fetch("trigger"), now: now, counts: counts)
        "pending"
      else
        "due"
      end
    end

    def trigger_holds?(trigger, now:, counts:)
      case trigger.fetch("kind")
      when "time"
        Date.iso8601(trigger.fetch("at")) <= now
      when "count"
        counts.call(trigger.fetch("source"), trigger.fetch("record_kind")) >= trigger.fetch("at_least")
      else
        raise Error, "standing_intents: no evaluator for trigger kind #{trigger["kind"].inspect}"
      end
    end

    def resting?(intent, now:)
      fired = intent["last_fired"]
      cooldown = intent["cooldown_days"]
      return false unless fired && cooldown

      Date.iso8601(fired) + cooldown > now
    end

    # Counts records of one kind in a metrics ledger path relative to MASTER.
    def count_records(source, record_kind)
      data = YAML.safe_load_file(File.expand_path(source, MASTER_ROOT))
      data.fetch("records", []).count { |record| record.is_a?(Hash) && record["kind"] == record_kind }
    end
  end
end
