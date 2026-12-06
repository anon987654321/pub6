# frozen_string_literal: true

require_relative "tribunal"
require_relative "../../fix/best_of_n"
require_relative "../../fix/taste_memory"

module Master
  module Review
    module Council
      # Evidence, specialist panel, reciprocal critique, and final arbitration.
      class Critique
        MODES = Modes::TABLE

        def initialize(budget: nil, mode:, agent:, event_bus: nil, audio_path: nil, files: nil, visual_image: nil, visual_images: nil, visual_context: nil, briefing: nil, speak_personas: false, explore: true, harvest: true)
          @mode = MODES.fetch(mode) { raise ArgumentError, "unknown critique mode: #{mode}" }
          @agent = agent
          @bus = event_bus
          @audio_path = audio_path
          @files_override = files
          @visual_image = with_extra_images(visual_image, visual_images)
          @visual_context = visual_context
          @briefing = briefing.to_s.strip
          @speak_personas = speak_personas
          @budget = budget
          @candidate_limit = Master::Fix::UserSimulation.candidate_count if explore
          @harvest = harvest
        end

        # One council is one wall-clock budget (PassClock): a panel that has not
        # finished by then has said what it will say.
        def run = Master::Review::PassClock.within(@budget) { run_panel }

        def run_panel
          preset = load_preset
          panel = build_panel(preset)
          payload = build_payload(preset)
          @bus&.publish(@mode[:start_event], files: payload[:files], personas: panel.map(&:name))

          if payload[:coverage][:read] != payload[:coverage][:supplied]
            return Master::Result.err("critique: incomplete source coverage (#{payload[:coverage][:read]}/#{payload[:coverage][:supplied]})", category: :inconclusive)
          end

          result = deliberate(panel, payload)
          return result unless result.ok?

          build_run_result(payload, result.value!)
        end

        private

        def build_run_result(payload, feedback)
          return inconclusive_run_result(payload, feedback) if feedback_inconclusive?(feedback)

          issues = panel_issue_entries(feedback)
          judge = Array(feedback).find { |entry| entry[:persona] == "Judge" }
          return Master::Result.err("critique: final judge missing", category: :inconclusive) unless judge

          picks = repair_picks(payload, judge, issues)
          @bus&.publish(@mode[:done_event], status: picks[:status], diversity: picks[:diversity],
                        cherry_picks: picks[:cherry].size, visual_clean: picks[:visual_clean])
          harvest = harvest_path(payload:, feedback:, ideas: picks[:ideas], cherry: picks[:cherry], reason: picks[:reason]) if @harvest
          Master::Result.ok({
            feedback:, issues:, visual_clean: picks[:visual_clean], ideas: picks[:ideas],
            cherry_picks: picks[:cherry], diversity: picks[:diversity], status: picks[:status],
            reason: picks[:reason], metrics: payload[:metrics], coverage: payload[:coverage],
            mode: @mode[:preset_key], harvest:,
          })
        end

        # What the judge kept, why that is conclusive, and the ideas it weighed.
        def repair_picks(payload, judge, issues)
          candidates = Array(judge[:candidates])
          selected = Array(judge[:structured_findings]).select { |finding| CherryPick.proposed?(finding) }
          reason = selection_error(candidates, selected, judge, issues:) if @candidate_limit
          cherry = reason ? [] : selected.map { |finding| format_repair(finding) }.uniq
          visual_clean = !reason && issues.empty? && cherry.empty? && clean_visual_review?(payload, judge)
          { cherry:, reason:, visual_clean:,
            ideas: { ideas: candidates.map { |finding| format_repair(finding) }, final: judge[:feedback] },
            status: reason ? :inconclusive : :observed,
            diversity: { requested: @candidate_limit, distinct: candidates.size,
                         comparison_rounds: judge[:comparison_rounds], method: :anchored_lexical_overlap } }
        end

        def clean_visual_review?(payload, judge)
          return false unless @mode[:preset_key] == "ui_critique"

          image = payload.dig(:visual_image, :path).to_s
          return false unless File.file?(image) && File.size?(image)

          Array(judge[:structured_findings]).any? do |finding|
            !CherryPick.actionable?(finding) && finding["evidence"].to_s.match?(/\AVISUAL_CLEAN:\s*\S/)
          end
        end

        def selection_error(candidates, selected, judge, issues:)
          if candidates.size < @candidate_limit && (issues.any? || selected.any?)
            return "candidate exploration incomplete: #{candidates.size}/#{@candidate_limit} distinct proposals"
          end
          return if candidates.empty?

          verdicts = CherryPick.candidate_verdicts(judge[:position_evidence], exact: true)
          unless verdicts.map(&:first).sort == (1..candidates.size).to_a
            return "judge did not assess each candidate exactly once"
          end

          supported = CherryPick.supported_candidates(judge.fetch(:comparison_votes, {}))
          unsupported = verdicts.filter_map do |index, verdict|
            index if verdict == "KEEP" && !supported.include?(index)
          end
          return "judge kept candidates without two supporting specialists: #{unsupported.join(', ')}" if unsupported.any?

          repair_selection_error(candidates, verdicts:, selected:)
        end

        def repair_selection_error(candidates, verdicts:, selected:)
          eligible = verdicts.filter_map do |index, verdict|
            CherryPick.repair_key(candidates.fetch(index - 1)) if verdict == "KEEP"
          end
          reported = selected.map { |finding| CherryPick.repair_key(finding) }
          return "judge selected a rejected or unreviewed repair" unless (reported - eligible).empty?
          "judge did not report each kept repair exactly once" unless reported.tally == eligible.tally
        end

        def format_repair(finding)
          finding.values_at("location", "claim", "proposed_repair").join(" — ").gsub(/\s+/, " ")
        end

        def deliberate(panel, payload)
          required_veto_roles = @mode[:preset_key] == "general_critique" ? ["Security"] : []
          Tribunal.new(
            agent: @agent,
            event_bus: @bus,
            judge_enabled: true,
            speak_personas: @speak_personas,
            candidate_limit: @candidate_limit,
          ).review(
            evidence: evidence_for(payload),
            personas: panel,
            context: build_context,
            image: payload[:visual_image],
            required_veto_roles:,
          )
        end

        def feedback_inconclusive?(feedback)
          feedback.is_a?(Hash) && feedback[:status].to_s == "inconclusive"
        end

        def inconclusive_run_result(payload, feedback)
          Master::Result.ok({
            feedback:,
            issues: [],
            visual_clean: false,
            ideas: [],
            cherry_picks: [],
            metrics: payload[:metrics],
            coverage: payload[:coverage],
            mode: @mode[:preset_key],
            harvest: nil,
            status: :inconclusive,
            reason: feedback[:reason],
          })
        end

        def evidence_for(payload)
          files = Array(payload[:files]).map(&:to_s)
          observations = payload[:combined].to_s
          Evidence.new(
            artifact: @mode[:preset_key],
            domain: @mode[:quality_kind],
            status: observations.strip.empty? ? :inconclusive : :observed,
            observations: observations.strip.empty? ? [] : [observations],
            measurements: payload[:metrics] || {},
            structure: { file_count: files.size },
            anchors: files,
            provenance: { files: },
          )
        end

        def panel_issue_entries(feedback)
          Array(feedback).reject { |entry| entry[:persona] == "Judge" }.flat_map do |entry|
            Array(entry[:structured_findings]).select { |finding| CherryPick.actionable?(finding) }.map do |finding|
              { persona: entry[:persona], summary: finding["claim"], feedback: finding["evidence"], location: finding["location"] }
            end
          end.uniq { |issue| issue.values_at(:location, :summary) }
        end

        def harvest_path(payload:, feedback:, ideas:, cherry:, reason:)
          Harvest.write(
            mode: @mode[:preset_key],
            files: payload[:files],
            feedback:,
            ideas:,
            cherry:,
            reason:,
          )
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "Critique.harvest", severity: :load_bearing)
          nil
        end

        # Extra images ride on the primary image's :extra list, so the one-image
        # contract through Tribunal, Deliberation and the dispatcher is unchanged.
        def with_extra_images(primary, extras)
          extras = Array(extras).compact
          return primary if extras.empty?
          return primary.merge(extra: Array(primary[:extra]) + extras) if primary

          extras.first.merge(extra: extras.drop(1))
        end

        def build_context
          base = Context.new(preset_key: @mode[:preset_key], quality_kind: @mode[:quality_kind]).to_s
          taste = @mode[:preset_key] == "ui_critique" ? Master::Fix::TasteMemory.summary(Master::ROOT) : nil
          constraints = @mode[:constraints].join("\n- ") if @candidate_limit
          [base, constraints && "Preserve these constraints:\n- #{constraints}",
           @briefing.empty? ? nil : "REVIEW BRIEFING\n#{@briefing}", taste].compact.join("\n\n")
        end

        def load_preset
          return {} unless File.exist?(Master::COUNCIL_PATH)
          data = Master.load_yaml(Master::COUNCIL_PATH) || {}
          # A pin selects its own yaml panel (simplify_critique, security_critique)
          # so the pin narrows the panel, not only the briefing text. An unknown
          # preset name falls back to the mode's own preset, and a preset without
          # files keeps the mode's file window.
          key = pin_preset_key || @mode[:preset_key]
          data.dig("presets", key) || {}
        end

        def pin_preset_key
          return unless defined?(Master::Fix::CritiquePin)

          pin = Master::Fix::CritiquePin
          return "simplify_critique" if pin.simplify?
          return "security_critique" if pin.security?

          nil
        end

        def build_panel(preset)
          all = Personas.load
          names = Array(preset["panel"] || @mode[:panel]).map(&:downcase)
          panel = if names.empty?
                    all
                  else
                    chosen = all.select { |persona| names.include?(persona.name.downcase) }
                    chosen.empty? ? Personas::DEFAULTS : chosen
                  end
          panel = contextual_panel(panel, all) if @mode[:preset_key] == "general_critique" && !pin_preset_key
          localize_panel(panel)
        end

        # Which specialists a path kind convenes. One table, so a new artefact
        # kind adds a row instead of a sixth near-identical conditional.
        SPECIALIST_TRIGGERS = [
          [%r{\.(?:css|scss|html|erb|svg)\z}i, ["Typographer", "Graphic Designer", "Web Designer", "Accessibility"]],
          [%r{(?:/|\A)dilla/|\.(?:wav|flac|mid|mp3)\z}i, ["Sound Engineer", "Hip-Hop Producer", "Sound Designer"]],
          [%r{(?:/|\A)(?:photography|cinema|lora|postpro|replicate)(?:/|\z)|\.(?:png|jpe?g|webp|mov|mp4)\z}i,
           ["Photographer", "Colourist", "Cinematographer", "Graphic Designer", "Design Lead"]],
          [%r{(?:motion|film|video)[^/]*\.rb\z|\.(?:mov|mp4)\z}i, ["Film Editor"]],
          [%r{(?:/|\A)BIZ/|\.pdf\z}i, ["Typographer"]],
        ].freeze

        # Prefer relevant specialists without removing configured veto reviewers.
        def contextual_panel(panel, all)
          paths = Array(@files_override).map(&:to_s)
          names = SPECIALIST_TRIGGERS.flat_map { |pattern, roles| paths.any? { |path| path.match?(pattern) } ? roles : [] }
          specialists = names.uniq.filter_map { |name| all.find { |persona| persona.name == name } }
          (panel.select(&:veto?) + specialists + panel).uniq
        end

        # Local-capacity sizing (see Deliberation.local_posture?): the full
        # 26-persona panel has exceeded the local review budget in measurement.
        # Local runs take council.yml's local_panel, with veto roles and the
        # Maintainer surviving the cut first. Re-measure before raising the cap.
        def localize_panel(panel)
          return panel unless Deliberation.local_posture?

          cap = Deliberation.local_panel_size
          return panel if panel.size <= cap

          keep = panel.select { |p| (p.respond_to?(:veto?) && p.veto?) || p.name == "Maintainer" }.first(cap)
          keep + (panel - keep).first([cap - keep.size, 0].max)
        end

        def build_payload(preset)
          files = if Array(@files_override).any?
                    @files_override
                  else
                    Array(preset["files"]).any? ? preset["files"] : @mode[:files]
                  end
          sources = files.filter_map { |file| read_source(file) }
          combined = sources.map { |source| source[:text] }.join("\n\n")
          metrics = mix_metrics_block if @mode[:include_mix_metrics]
          combined = [metrics, combined].compact.join("\n\n") if metrics
          combined = [@visual_context, combined].compact.join("\n\n") if @visual_context
          coverage = { supplied: files.size, read: sources.size, excerpts: 0 }
          { combined:, files:, metrics:, coverage:, visual_image: @visual_image }
        end

        def mix_metrics_block
          require_relative "../../voice/mix_metrics"
          path = @audio_path || Master::Voice::MixMetrics.first_existing_demo
          return "mix metrics: no demo.wav found (render one with /play first)" unless path

          Master::Voice::MixMetrics.brief(path)
        rescue StandardError => e
          "mix metrics unavailable: #{e.message}"
        end

        def read_source(rel)
          # @files_override entries (whatever /scan or /fix just processed)
          # come in as absolute paths already; preset/mode file lists are
          # MASTER-root-relative.
          path = rel.to_s.start_with?("/") ? rel.to_s : File.join(Master::ROOT, rel)
          return unless File.file?(path)

          label = File.expand_path(path).delete_prefix("#{Master::REPO_ROOT}/")
          text = File.binread(path).force_encoding(Encoding::UTF_8)
          return unless text.valid_encoding? && !text.include?("\0")

          { text: "file: #{label}\n#{text}", excerpt: false }
        rescue SystemCallError
          nil
        end
      end
    end
  end
end
