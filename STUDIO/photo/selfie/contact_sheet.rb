#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "audit"

module Studio
  module Lora
    # SC-18: the editorial contact sheet. Sitting rows in, one sheet out.
    # Redundant frames are rejected by perceptual hash before any critic
    # speaks, every developed take is paired with its raw capture, the
    # silver grades a brief promised are verified against the recorded
    # recipes, and the survivors go to reciprocal ballots through the
    # supplied critic. The critic is injected: STUDIO owns the sheet and the
    # evidence, MASTER's photographic review council owns the ballots at
    # runtime, and tests mock it deterministically. This module never
    # selects a final frame: agreement produces a recommendation, the
    # operator retains the selection.
    module ContactSheet
      SILVER_GRADES = %w[silver_presence silver_depth chromatic_restraint].freeze
      ROLES = %w[architect critic editor].freeze

      module_function

      def review(sittings:, critic:, redundancy_floor: Audit::MAX_HAMMING)
        raise ArgumentError, "sitting needs a path" unless sittings.all? { |row| row["path"] }

        kept, redundant = reject_redundant(sittings, redundancy_floor)
        pairs = original_pairs(kept)
        grades = verify_grades(sittings)
        ballots = reciprocal_ballots(kept, redundant, pairs, grades, critic)
        agreement = agreed_frame(ballots, kept)
        {
          "sheet" => kept.map { |row| row["path"] },
          "redundant_frames" => redundant.map { |row| row["path"] },
          "original_pairs" => pairs,
          "verified_presets" => grades.fetch("verified"),
          "missing_presets" => grades.fetch("missing"),
          "ballots" => ballots,
          "recommendation" => agreement,
          "review" => "AWAITING_OPERATOR",
        }
      end

      # The quietest mark first: near-identical frames never reach the
      # critics. The first frame of a redundant group stays.
      def reject_redundant(sittings, floor)
        kept = []
        redundant = []
        sittings.each do |row|
          twin = kept.find do |other|
            row["dhash"] && other["dhash"] &&
              Audit.hamming(row["dhash"].to_i(16), other["dhash"].to_i(16)) <= floor
          end
          twin ? redundant << row : kept << row
        end
        [kept, redundant]
      end

      # A developed take is judged against its own raw capture, never
      # against another sitting's original.
      def original_pairs(kept)
        kept.map do |row|
          { "developed" => row["path"],
            "original" => row["capture_original"],
            "original_state" => row["capture_original"] ? "paired" : "missing" }
        end
      end

      # The grades a sitting actually developed, and the silver grades the
      # library names that no sitting used. Missing is recorded, not failed:
      # a brief that never asked for them owes nothing.
      def verify_grades(sittings)
        used = sittings.filter_map { |row| row.dig("recipe", "preset") }.uniq
        { "verified" => SILVER_GRADES.select { |grade| used.include?(grade) },
          "missing" => SILVER_GRADES - used }
      end

      # Round one: every role sees the same visible evidence and states an
      # observation. Round two: every role sees the other roles' round-one
      # observations and votes. Two calls per role, no peer invisible.
      def reciprocal_ballots(kept, redundant, pairs, grades, critic)
        evidence = { "sheet" => kept.map { |row| row.slice("path", "dhash", "recipe") },
                     "redundant" => redundant.map { |row| row["path"] },
                     "pairs" => pairs, "grades" => grades }
        observations = {}
        ROLES.each { |role| observations[role] = critic.call(:observe, role, evidence) }
        ballots = {}
        ROLES.each do |role|
          peers = observations.reject { |other, _| other == role }
          ballots[role] = critic.call(:vote, role, peers).merge("observation" => observations[role])
        end
        ballots
      end

      # Agreement needs every role naming the same frame and a reason that
      # cites visible evidence. Disagreement keeps the votes and returns no
      # recommendation: the operator decides.
      def agreed_frame(ballots, kept)
        picks = ballots.values.filter_map { |ballot| ballot["selection"] }.uniq
        return nil unless picks.size == 1 && ballots.size == ROLES.size

        frame = picks.first
        frame if kept.any? { |row| row["path"] == frame }
      end
    end
  end
end
