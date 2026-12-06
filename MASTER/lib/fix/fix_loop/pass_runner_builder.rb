# frozen_string_literal: true

module Master
  module Fix
    class FixLoop
      # Builds the pass runner and its repair, council, and evidence collaborators.
      module PassRunnerBuilder
        def build_pass_runner(laws:, agent:, scanner:, root:, bus:, learnings:,
          ground_truth:, preserve_user_intent:, law_resolver:, homeostat: nil, discipline: nil, wishlist: nil,
          reference_graph: nil, kernel: nil)
          committer = @committer = Committer.new(git: @git, bus:, root:,
                                                 ground_truth:, preserve_user_intent:)
          conflict_resolver = ConflictResolver.new(root:, bus:, law_resolver:)
          llm_router = LlmRouter.new(agent)
          council = CouncilRound.new(agent:, root:, bus:, discipline:)
          visual_pass = VisualPass.new(agent:, root:, bus:)
          opportunity_pass = OpportunityPass.new(root:, bus:)
          preamble = method(:base_repair_preamble)
          @repair_kit = { scanner:, learnings:, preamble: }

          PassRunner.new(
            bus:, committer:, conflict_resolver:, llm_router:, root:,
            laws:, agent:, scanner:, learnings:,
            clean_runs_required:,
            plateau_window:,
            ground_truth:, homeostat:, council:, visual_pass:, opportunity_pass:, discipline:, wishlist:,
            reference_graph:, kernel:, &preamble
          )
        end
      end

      # Reads pass limits from the current mode and the fix loop's defaults.
      module ConvergenceConfig
        def max_passes_default
          configured = MAX_PASSES
          mode_cap = begin
            Master::Ground::ModePosture.current(root: @root)[:max_fix_passes]
          rescue StandardError => e
            Master::Ground::Swallow.log(e, context: "ConvergenceConfig.mode_cap")
            raise "fix_loop: mode posture unreadable: #{e.class}: #{e.message}"
          end
          [mode_cap, configured].compact.map(&:to_i).min
        end

        def clean_runs_required = CLEAN_RUNS
        def plateau_window = PLATEAU_WINDOW
      end

      class LlmRouter
        def initialize(agent)
          @agent = agent
        end

        # Only genuinely blocked if *every* model this dispatch could fall
        # back to has an open breaker -- an unrelated free-tier model at
        # the front of the chain being down must not skip the whole LLM
        # stage while a healthy fallback is still usable.
        def circuit_open?
          !open_breakers.empty?
        end

        def open_breakers
          models = candidate_models
          return [] if models.empty?

          check = optional_method(@agent.circuit_breaker, :open?)
          return [] unless check

          models.all?(&check) ? models : []
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "LlmRouter.open_breakers")
          candidate_models
        end

        private

        def candidate_models
          list = optional_method(@agent, :candidate_models)
          return Array(list.call) if list

          model = optional_method(@agent, :model)&.call
          model ? [model] : []
        end

        def optional_method(receiver, name)
          receiver.public_method(name)
        rescue NameError => error
          raise unless error.name == name
        end
      end
    end
  end
end
