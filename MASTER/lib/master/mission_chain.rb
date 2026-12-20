# frozen_string_literal: true

module Master
  # The durable handoffs a repair mission must record. A later phase never
  # implies an earlier one: a link that did not happen is named, not inferred
  # from whatever phase the mission happened to reach.
  module MissionChain
    # Journal-level handoffs only. `scope` is a fix-level detail: the journal
    # can record a mission that admitted files without resolving a tree.
    REQUIRED = [%w[started admitted], %w[admitted baseline], %w[baseline verification],
                %w[verification finished]].freeze

    # The chain must be prefix-complete. The first link that never happened
    # names the break; downstream links are not reported, because a link that
    # was never owed yet cannot be missing.
    def self.missing(state)
      visited = visited(state)
      gaps = []
      named = []
      REQUIRED.each do |from, to|
        next if before?(visited, from, to)

        gaps << "#{from}→#{to}" unless named.include?(from)
        named << to
      end
      gaps
    end

    # A finished mission may claim PASS only when the whole chain is durable.
    # An INCONCLUSIVE mission owes nothing: it stopped where it said it did.
    def self.unsupported_claim(state)
      return nil unless state["status"] == "PASS"

      gaps = missing(state)
      gaps.empty? ? nil : gaps.join(", ")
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
  end
end
