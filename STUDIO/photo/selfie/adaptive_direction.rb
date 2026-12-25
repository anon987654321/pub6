#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "lora"

module Studio
  module Lora
    # SC-16: adaptive photographic direction over one subject's sitting
    # ledger. The input is evidence only: explicit operator decisions from
    # the preference ledger and the render rows already recorded for the
    # subject's series. Every rejected or failed candidate is attributed to
    # a capture, inference or development fault, and the proposal is the
    # smallest shot-axis change the evidence supports. Nothing renders here:
    # spend stays with the operator. Rows are filtered by subject and
    # direction, so another subject's or another brief's taste cannot leak
    # into a proposal.
    module AdaptiveDirection
      AXES = (Craft::SHOT_AXES + %w[preset]).freeze
      FAULT_CLASSES = %w[capture inference development].freeze

      module_function

      # Build the next sitting proposal from ledger evidence. preferences
      # are the explicit approve/reject events; renders are the subject's
      # recorded render rows; candidates are optional alternative shot plans
      # to rank against the evidence.
      def propose(subject:, direction: "varied", preferences:, renders:, candidates: [], budget_remaining: nil)
        prefs, rows, faults = ledger_evidence(preferences, renders, subject, direction)
        return stopped("no reviewed candidates for this subject and brief", faults: faults) if rows.empty?

        evidence = axis_evidence(rows)
        changes = smallest_changes(rows, evidence)
        return stopped("budget_exhausted", faults: faults, evidence: evidence) if budget_remaining == 0
        if changes.empty?
          return stopped("plateau: the evidence names no new axis change", faults: faults, evidence: evidence)
        end

        {
          "subject" => subject, "direction" => direction,
          "faults" => faults, "evidence" => evidence,
          "selected_candidate" => select_candidate(candidates, evidence),
          "changes" => changes,
          "proposal" => proposal_shot(rows, changes),
          "review" => "AWAITING_OPERATOR",
          "stop" => nil,
        }
      end

      # Scope the render rows to this subject and brief, carry the explicit
      # decisions onto the fault rows, and join decisions to renders for the
      # axis evidence.
      def ledger_evidence(preferences, renders, subject, direction)
        scoped = renders.select do |row|
          row["subject"] == subject &&
            (row.dig("recipe", "direction").nil? || row.dig("recipe", "direction") == direction)
        end
        prefs = explicit_decisions(preferences, subject, direction)
        decisions = prefs.to_h { |pref| [[pref["series_id"], pref["index"]], pref["decision"]] }
        fault_rows = scoped.map do |row|
          decision = decisions[[row["series_id"], row["index"]]]
          decision ? row.merge("decision" => decision) : row
        end
        [prefs, joined(prefs, scoped, subject, direction), attribute_faults(fault_rows)]
      end

      # Only explicit decisions teach the direction. Unreviewed renders are
      # never read as approval.
      def explicit_decisions(preferences, subject, direction)
        preferences.select do |row|
          row["subject"] == subject && %w[approve reject].include?(row["decision"]) &&
            (row["direction"].nil? || row["direction"] == direction)
        end
      end

      # Join each decision to its render row so proposals can speak in shot
      # axes rather than series ids.
      def joined(prefs, renders, subject, direction)
        by_key = renders.select { |row| row["subject"] == subject }.to_h do |row|
          [[row["series_id"], row["index"]], row]
        end
        prefs.filter_map do |pref|
          row = by_key[[pref["series_id"], pref["index"]]]
          next unless row

          row.merge("decision" => pref["decision"], "brief" => direction)
        end
      end

      # Attribution reads only recorded evidence, in this order of proof: a
      # provider error or failed likeness is an inference fault; a failed
      # technical grade is development; a rejected but clean take is the
      # capture - the shot design the operator declined.
      def attribute_faults(rows)
        faults = FAULT_CLASSES.to_h { |kind| [kind, []] }
        rows.each do |row|
          kind = fault_class(row)
          faults[kind] << { "series_id" => row["series_id"], "index" => row["index"],
                            "reason" => fault_reason(row, kind) } unless kind.nil?
        end
        faults
      end

      def fault_class(row)
        return "inference" if row["error"] || row.dig("likeness", "state") == "FAIL"
        return "development" if row.dig("quality", "technical") == "FAIL"
        return "capture" if row["decision"] == "reject"

        nil
      end

      def fault_reason(row, kind)
        case kind
        when "inference" then row["error"] ? "render failed: #{row["error"]}" : "likeness failed"
        when "development" then "technical grade failed"
        else "declined by the operator"
        end
      end

      def axis_values(row)
        shot = row.dig("recipe", "shot") || {}
        values = AXES.to_h do |axis|
          value = shot[axis] || row.dig("recipe", axis)
          [axis, value.is_a?(String) && !value.strip.empty? ? value : nil]
        end
        values.compact
      end

      def axis_evidence(rows)
        { "approved" => tally_axis(rows, "approve"), "rejected" => tally_axis(rows, "reject") }
      end

      def tally_axis(rows, decision)
        rows.select { |row| row["decision"] == decision }
            .flat_map { |row| axis_values(row).to_a }
            .group_by(&:first)
            .to_h { |axis, pairs| [axis, pairs.group_by(&:last).transform_values(&:size)] }
      end

      # The smallest effective change: one axis per pass, moved from its
      # rejected value toward the most approved value the same brief has
      # seen. An axis with no approved alternative is reported, not guessed.
      def smallest_changes(rows, evidence)
        current = rows.select { |row| row["decision"] == "reject" }
                      .flat_map { |row| axis_values(row).to_a }
        changes = []
        current.map(&:first).uniq.each do |axis|
          rejected = current.select { |a, _| a == axis }.map(&:last)
          approved = evidence.dig("approved", axis) || {}
          replacement = approved.max_by { |_, count| count }&.first
          next if replacement.nil?

          rejected.each do |value|
            next if value == replacement

            changes << { "axis" => axis, "from" => value, "to" => replacement,
                         "because" => "#{axis} #{value.inspect} was declined; #{axis} #{replacement.inspect} was approved" }
          end
        end
        changes.first(1)
      end

      # Improvement selection ranks operator-supplied candidates by approved
      # evidence and attributed faults; a candidate carrying an approved
      # axis value wins before any tiebreak.
      def select_candidate(candidates, evidence)
        return nil if candidates.empty?

        scores = candidates.map.with_index do |shot, index|
          values = shot.is_a?(Hash) ? shot.slice(*AXES) : {}
          approved_hits = values.count { |axis, value| (evidence.dig("approved", axis) || {}).key?(value) }
          rejected_hits = values.count { |axis, value| (evidence.dig("rejected", axis) || {}).key?(value) }
          { "index" => index, "approved_axis_matches" => approved_hits, "rejected_axis_matches" => rejected_hits }
        end
        scores.max_by { |score| [score["approved_axis_matches"] - score["rejected_axis_matches"], -score["index"]] }
              .fetch("index")
      end

      def proposal_shot(rows, changes)
        base = rows.select { |row| row["decision"] == "reject" }
                   .filter_map { |row| row.dig("recipe", "shot") }
                   .first
        shot = base ? base.dup : {}
        changes.each { |change| shot[change["axis"]] = change["to"] }
        shot
      end

      def stopped(reason, faults: nil, evidence: nil)
        { "review" => "AWAITING_OPERATOR", "changes" => [], "proposal" => nil,
          "faults" => faults || FAULT_CLASSES.to_h { |kind| [kind, []] },
          "evidence" => evidence || { "approved" => {}, "rejected" => {} },
          "selected_candidate" => nil, "stop" => reason }
      end
    end
  end
end
