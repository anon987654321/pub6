# frozen_string_literal: true

require_relative "../ground/swallow"
require_relative "improve/domains"
require_relative "improve/ideate"
require_relative "improve/restructure"

module Master
  module Fix
    # Elevation turns craft signals into small, evidence-backed improvements.
    module Improve
      LAW_ID = "ELEVATION_IDEAL"

      # Severity rides the improvement lane: elevation never blocks a run.
      SEVERITY = :warning
      CONFIDENCE = 0.8
      MAX_FINDINGS = 8

      # Retain the measured signal and suggested step so the finding is reviewable.
      Opportunity = Struct.new(:domain, :path, :signal, :detail, :leverage, :fix, :line,
                               keyword_init: true) do
        def finding(root:, line: self.line || 1)
          relative = path.delete_prefix("#{root}/").delete_prefix("#{root}\\")

          {
            law: LAW_ID,
            kind: :improvement,
            file: relative,
            line:,
            severity: SEVERITY,
            confidence: CONFIDENCE,
            message: "elevation[#{domain}] #{signal}: #{detail}",
            fix:,
          }
        end
      end

      # /fix ranks opportunities on the files scoped to the current pass.
      class Engine
        MAX_PER_DOMAIN = 2

        def initialize(root:, lane: nil)
          @root = File.expand_path(root)
          @lane = lane
        end

        def elevate(files:)
          scoped = Array(files).select { |path| File.file?(path) }
          return [] if scoped.empty?

          opportunities = Domains.scan(root: @root, files: scoped)
          strongest_by_domain(opportunities).map { |opportunity| opportunity.finding(root: @root) }
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "improve.engine.elevate")
          raise
        end

        def ideate(files:)
          Ideate.new(root: @root).generate(files: Array(files).select { |p| File.file?(p) })
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "improve.engine.ideate")
          []
        end

        def restructure_proposals(files:)
          Restructure.new(root: @root).proposals(files: Array(files))
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "improve.engine.restructure")
          raise
        end

        private

        def strongest_by_domain(opportunities)
          best_per_domain = Hash.new { |groups, domain| groups[domain] = [] }
          opportunities.each do |opportunity|
            group = best_per_domain[opportunity.domain]
            group << opportunity if group.size < MAX_PER_DOMAIN
          end

          best_per_domain.values.flatten.sort_by { |opportunity| -opportunity.leverage }.first(MAX_FINDINGS)
        end
      end
    end
  end
end
