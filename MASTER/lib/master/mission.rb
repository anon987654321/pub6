# frozen_string_literal: true

require "date"
require "yaml"

module Master
  # The durable handoffs a mission must record. A later phase never implies an
  # earlier one: a link that did not happen is named, not inferred from
  # whatever phase the mission happened to reach.
  #
  # Each mission type owns its chain. A repair hands a checkout from scope to
  # baseline to verification; a research mission hands an admitted source and
  # query to a retrieved response. The journal records phases; this module
  # decides which edges each type owes.
  module MissionChain
    # Journal-level handoffs only. `scope` is a fix-level detail: the journal
    # can record a mission that admitted files without resolving a tree.
    CHAINS = {
      "repair" => [%w[started admitted], %w[admitted baseline], %w[baseline verification],
                   %w[verification finished]],
      "research" => [%w[started admitted], %w[admitted retrieved], %w[retrieved finished]]
    }.freeze

    PROOF_EDGE = ->(state) { state["phase"] == "finished" && state["result_receipt"].to_s.empty? }

    # The chain must be prefix-complete. The first link that never happened
    # names the break; downstream links are not reported, because a link that
    # was never owed yet cannot be missing.
    def self.missing(state)
      visited = visited(state)
      gaps = []
      named = []
      chain(state).each do |from, to|
        next if before?(visited, from, to)

        gaps << "#{from}→#{to}" unless named.include?(from)
        named << to
      end
      gaps
    end

    # A later phase implies the record it depends on. Each rule is an
    # implication, so a mission that never owed an edge is not blamed.
    EDGES = {
      "repair" => {
        "link" => ->(state) { state.key?("files") && Array(state["files"]).empty? },
        "pass" => ->(state) { visited(state).include?("repair") && state["passes_started"].to_i.zero? },
        "proof" => PROOF_EDGE
      },
      "research" => { "proof" => PROOF_EDGE }
    }.freeze

    def self.missing_edges(state)
      edges(state).filter_map { |name, broken| name if broken.call(state) }
    end

    # A finished mission may claim PASS only when the whole chain is durable.
    # An INCONCLUSIVE mission owes nothing: it stopped where it said it did.
    def self.unsupported_claim(state)
      return nil unless state["status"] == "PASS"

      gaps = missing(state)
      gaps.empty? ? nil : gaps.join(", ")
    end

    # Where a resumed mission picked up: the phase its last interruption
    # abandoned, and the recovery action that named the break. Nil until the
    # mission has actually moved past that interruption.
    def self.resume_point(state)
      history = state["phase_history"]
      return nil unless history.is_a?(Array)

      index = history.rindex { |row| row.is_a?(Hash) && row["to"] == "interrupted" }
      return nil unless index
      return nil unless history[(index + 1)..].to_a.any? { |row| row.is_a?(Hash) && row["to"] == "resuming" }

      action = state["interruption_reason"].to_s
      { from: history[index]["from"], action: action.empty? ? "interrupted" : action }
    end

    def self.visited(state)
      history = state["phase_history"]
      return [] unless history.is_a?(Array)

      history.filter_map { |row| row["to"] if row.is_a?(Hash) }
    end

    def self.before?(visited, from, to)
      first = visited.index(from)
      last = visited.index(to)
      !first.nil? && !last.nil? && first < last
    end

    def self.chain(state) = CHAINS.fetch(state["mission_type"].to_s, CHAINS.fetch("repair"))

    def self.edges(state) = EDGES.fetch(state["mission_type"].to_s, EDGES.fetch("repair"))

    private_class_method :chain, :edges
  end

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
  end

  # Goals and features from data/features.yml. /fix orders its chunks by feature
  # priority and hands the council each touched feature's goal and acceptance
  # check, so a critique judges whether the feature still works, not whether five
  # files look tidy. A path belongs to the first feature whose glob matches it.
  # This module reads and never edits.
  module Features
    MASTER_ROOT = File.expand_path("../..", __dir__).freeze
    DATA_PATH = File.join(MASTER_ROOT, "data/features.yml").freeze
    UNMAPPED_RANK = 99
    BRIEF_FEATURES = 6
    FIELD_LIMIT = 600

    Error = Class.new(StandardError)
    Feature = Struct.new(:id, :priority, :goal, :acceptance, :paths, keyword_init: true)

    module_function

    def load(path = DATA_PATH)
      data = YAML.safe_load_file(File.expand_path(path))
      validate!(data)
    end

    def validate!(data)
      raise Error, "features: expected a mapping" unless data.is_a?(Hash)
      raise Error, "features: unknown schema #{data["schema"].inspect}" unless data["schema"] == 1

      rows = data["features"]
      raise Error, "features: expected a nonempty list" unless rows.is_a?(Array) && rows.any?

      features = rows.map { |row| build(row) }
      duplicate = features.map(&:id).tally.find { |_, count| count > 1 }
      raise Error, "features: duplicate id #{duplicate.first}" if duplicate

      features
    end

    def build(row)
      raise Error, "features: each feature is a mapping" unless row.is_a?(Hash)

      id = row["id"].to_s
      raise Error, "features: id #{id.inspect} must be snake_case" unless id.match?(/\A[a-z][a-z0-9_]*\z/)

      priority = row["priority"]
      unless priority.is_a?(Integer) && priority.between?(0, UNMAPPED_RANK - 1)
        raise Error, "features #{id}: priority must be an integer from 0 to #{UNMAPPED_RANK - 1}"
      end

      %w[goal acceptance].each do |key|
        raise Error, "features #{id}: #{key} is required" unless row[key].is_a?(String) && !row[key].strip.empty?
        next unless row[key].strip.size > FIELD_LIMIT

        raise Error, "features #{id}: #{key} runs past #{FIELD_LIMIT} characters; shorten it, the council reads it whole"
      end
      paths = row["paths"]
      raise Error, "features #{id}: paths must be a nonempty list of globs" unless paths.is_a?(Array) && paths.any? && paths.all?(String)

      Feature.new(id: id, priority: priority, goal: row["goal"].strip, acceptance: row["acceptance"].strip, paths: paths.freeze)
    end

    def owner(path, features = load)
      features.find { |feature| feature.paths.any? { |glob| match?(glob, path) } }
    end

    def match?(glob, path)
      File.fnmatch?(glob, path, File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH)
    end

    # The best (lowest) priority among a chunk's paths; unclaimed paths rank last.
    def rank(paths, features = load)
      Array(paths).filter_map { |path| owner(path, features)&.priority }.min || UNMAPPED_RANK
    end

    # Features a set of paths touches, in priority order.
    def touched(paths, features = load)
      Array(paths).filter_map { |path| owner(path, features) }.uniq.sort_by { |feature| [feature.priority, feature.id] }
    end

    # How many of the paths each feature owns, in priority order.
    def tally(paths, features = load)
      touched(paths, features).to_h do |feature|
        [feature.id, Array(paths).count { |path| owner(path, features)&.id == feature.id }]
      end
    end

    # What the council reads beside the diff. Empty when no feature is touched.
    def brief(paths, features = load)
      hit = touched(paths, features)
      return "" if hit.empty?

      lines = hit.first(BRIEF_FEATURES).map do |feature|
        "- #{feature.id} (#{tally(paths, features).fetch(feature.id)} changed): goal: #{feature.goal} acceptance: #{feature.acceptance}"
      end
      more = hit.size > BRIEF_FEATURES ? "\n- #{hit.size - BRIEF_FEATURES} further features touched; see data/features.yml" : ""
      "Feature goals this diff touches. Judge each feature against its goal and acceptance check, not against file tidiness, " \
        "and say in your reason whether each goal still holds:\n#{lines.join("\n")}#{more}"
    end
  end
end
