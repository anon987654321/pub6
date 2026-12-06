# frozen_string_literal: true

require_relative "../kernel"
require_relative "../final_cleanup"

# Install the historical constant before child files reopen FixLoop. Keeping
# both names on the same class object prevents parallel coordinator graphs.
module Master
  module Fix
    remove_const(:FixLoop) if autoload?(:FixLoop, false)
    const_set(:FixLoop, Kernel::ConvergenceAdapter) unless const_defined?(:FixLoop, false)
  end
end

require "set"
require "time"
require_relative "../scanner"
require_relative "../fix_plan"
require_relative "../task_contract"
require_relative "../file_collector"
require_relative "../reachability"
require_relative "../instrument_check"
require_relative "../fix_loop/committer"
require_relative "../fix_loop/council_round"
require_relative "../fix_loop/order"
require_relative "../fix_loop/pass_runner"
require_relative "../check_focus"
require_relative "../work_lane"
require_relative "../visual_lane_world"
require_relative "../fix_loop/background_runner"
require_relative "../fix_loop/pass_runner_builder"
require_relative "../fix_loop/completion"
require_relative "../fix_loop/lifecycle"
require_relative "../fix_loop/pass_execution"
require_relative "../outcome_learning"
require_relative "../visual_pass"
require_relative "../opportunity_pass"
require_relative "../rename_sweep"
require_relative "../severity"
require_relative "../violation"
require_relative "../wishlist"
require_relative "../outcome_policy"
require_relative "../architecture_exploration"
require_relative "../transformation_plan"
require_relative "../../review/reference_graph"
require_relative "../../review/council/critique"
require_relative "../../trace/causal_trace"
require_relative "../research_pass"
require_relative "../conversation_probe"
require_relative "../convergence_discipline"
require_relative "../reflection"
require_relative "../run_budget"
require_relative "../run_ledger"
require_relative "../../boot/paths"

module Master
  module Fix
    class Kernel
      # Observe, critique, repair and observe again until the tree converges, stops
      # improving, or reaches a state MASTER may not settle on its own. A run ends
      # in one of TERMINAL_STATES and says which: "complete" for a run that merely
      # ran out of passes is the false completion this loop exists to refuse.
      class ConvergenceAdapter
      # Older integrations refer to the collector through FixLoop.
      FileCollector = Master::Fix::FileCollector

      attr_reader :homeostat, :kernel
      # How the last run ended, as a TERMINAL_STATES symbol, for the pass to read instead of its message.
      attr_reader :last_terminal_state

      # Kernel calls this inside the same lifecycle boundary that writes the
      # terminal event. The identity is transient; the hash-chained ledger
      # remains the source of truth for the public receipt.
      def clear_terminal_receipt_identity
        @terminal_receipt_identity = nil
      end

      def capture_terminal_receipt_identity(run_id:, attempt_id:)
        @terminal_receipt_identity = { run_id: run_id.to_s.freeze, attempt_id: attempt_id.to_s.freeze }.freeze
      end

      def terminal_receipt
        identity = @terminal_receipt_identity
        return unless identity

        @kernel.terminal_receipt(**identity)
      end

      # Chat-visible receipt: only the verified ledger projection, never
      # prompts, tool arguments, model text, or raw command output.
      def terminal_receipt_summary
        receipt = terminal_receipt
        return "fix-receipt0: INCONCLUSIVE (verified terminal receipt unavailable)" unless receipt

        assessment = receipt.assessment.fetch("status", "unavailable")
        "fix-receipt0: #{receipt.terminal_state} run=#{receipt.run_id} " \
          "target=#{receipt.target || "unknown"} result=#{receipt.result || "unknown"} " \
          "changed=#{receipt.changed} assessment=#{assessment} " \
          "ledger=#{receipt.ledger_seq} sha256=#{receipt.hash}"
      rescue StandardError => error
        Master::Ground::Swallow.log(error, context: "fix.terminal_receipt_summary")
        "fix-receipt0: INCONCLUSIVE (receipt read failed: #{error.class})"
      end

      # Where this loop keeps its mission: the repository root when it serves MASTER. The Fold's
      # mission stays under MASTER's root; the two are different work and both may be live.
      def mission_root = @root

      include ConvergenceConfig
      include BackgroundRunner
      include PassRunnerBuilder
      include Completion
      include Lifecycle
      include PassExecution
      include OutcomeLearning

      # How a run is allowed to end, and every ending says which it was. DONE is
      # the only one that claims the work is finished: the tree observed clean
      # the required number of times in a row, with the ground truth agreeing.
      # PLATEAU is convergence without that proof — the same findings keep
      # coming back, or the passes ran out. HUMAN_DECISION is a safe halt when a
      # proposed fix is irreversible or spans multiple files. BLOCKED is a halt
      # outside the loop's authority, and VALIDATION_FAILED is a repair the tree refused.
      # OutcomePolicy is canonical; Protocol derives its wire spelling from it.
      TERMINAL_STATES = OutcomePolicy::TERMINAL_STATES
      # A pass status that ends the run, and the state it ends in.
      PASS_ENDINGS = { clean: :done, blockers_cleared: :done, validation_failed: :validation_failed,
                       delivery_failed: :delivery_failed, human_decision: :human_decision,
                       reloading: :reloading, cancelled: :cancelled, unknown_outcome: :unknown_outcome,
                       recovery_failed: :recovery_failed }.freeze
      MEASURED_REPAIR_OUTCOMES = OutcomePolicy::MEASURED_REPAIR_OUTCOMES

      MAX_PASSES = 15
      ADAPTIVE_PASS_CHUNK = Integer(ENV.fetch("MASTER_FIX_ADAPTIVE_PASS_CHUNK", 3))
      ABSOLUTE_MAX_PASSES = Integer(ENV.fetch("MASTER_FIX_ABSOLUTE_MAX_PASSES", 60))
      # Two evidence-backed clean passes are the minimum; operators may raise,
      # but never lower, the completion bar.
      CLEAN_RUNS = [Integer(ENV.fetch("MASTER_FIX_CLEAN_RUNS", 2)), 2].max
      # Five passes without improvement before a plateau stops the run, as
      # laws.yml transformation_policy.exit.plateau says; three stopped work
      # that a slow pass was still about to land (operator, 2026-10-31).
      PLATEAU_WINDOW = 5
      # Rounds of improvement proposals after a run finishes: asked for, never by default, because
      # each round is up to three more passes once the work requested is done.
      WISHLIST_MAX_ROUNDS = Integer(ENV.fetch("MASTER_FIX_WISHLIST_ROUNDS", 0))
      WISHLIST_MAX_PASSES = 3
      WISHLIST_MIN_REMAINING_SECONDS = 60

      def initialize(laws:, agent:, scanner:, root:, axioms: nil, bus: nil, git: nil, learnings: nil,
                     incremental: false, ground_truth: nil, preserve_user_intent: nil,
                     law_resolver: nil, homeostat: nil, reference_graph: nil, kernel: nil)
        @laws = laws
        @axioms = axioms
        @agent = agent
        path_root = File.expand_path(root)
        @cognition_root = path_root
        @root = path_root == Master::ROOT ? Master::REPO_ROOT : path_root
        # Where the pass runner persists its transactions: the root given here, not the
        # repository root above. Recovery read the repository root, so a crashed pass's
        # transaction was never found and its half-applied tree was never restored.
        @transaction_root = path_root
        @bus = bus
        @reference_graph = reference_graph || Master::Review::ReferenceGraph.new(root: @root, event_bus: bus)
        @homeostat = homeostat
        @cognition = nil
        @outcome_prior = nil
        @incremental = incremental
        @halted = false
        @halt_reason = nil
        @git = git || Io::GitOperations.new(root)
        # Production boot injects the shared Kernel. Standalone callers keep
        # working by creating one owner for this loop, never one per stage.
        @kernel = kernel || Kernel.new(root: path_root, actor: "fix-loop", bus:)
        @run_mutex = @kernel.execution_mutex
        @run_journal = @kernel.lifecycle_journal
        @reachability = Reachability.new(root: @root, bus:)
        @transformation_plan = TransformationPlan.new(root: Master::ROOT)
        @wishlist = Wishlist.new(root: @root, agent: @agent, event_bus: @bus)
        @convergence_discipline = ConvergenceDiscipline.new(root: @root, bus: @bus, cognition_root: @cognition_root)
        @reflection = Reflection.new(agent: @agent, root: @root, bus: @bus)

        @file_collector = FileCollector.new(root:, bus:)
        @pass_runner = build_pass_runner(laws:, agent:, scanner:, root:, bus:, learnings:,
          ground_truth:, preserve_user_intent:, law_resolver:, homeostat: @homeostat,
          discipline: @convergence_discipline, wishlist: @wishlist, reference_graph: @reference_graph,
          kernel: @kernel)
        @sweeps = build_sweeps(agent:, root:, bus:, ground_truth:, preserve_user_intent:)
      end

      # --blockers: the corpus is the files a red check named before the repair, nothing else.
      def blocker_files(files)
        named = CheckFocus.only(files)
        Master::Trace::Dmesg.status("fix0", "blockers: #{named.size} of #{files.size} file(s) named by a red check")
        named
      end

      # Files the last run could not scan, read semantically, or finish a stage on, for its scorecard.
      def gap_count = Array(@pass_runner&.gaps&.values).sum(&:size)

      def owns_observation? = true

      # What /fix measures with, tried before anything is read: the check run_journaled repeats on entry.
      def instrument_failures = InstrumentCheck.new(root: @root, bus: @bus).broken

      # A halt stops the runs nobody asked for, the background runner and the
      # watcher, when MASTER's own tree reads red. An operator's /fix is the
      # request to repair exactly that tree; halting it too refused every fix
      # while a single violation stood, so "fix and commit" scanned and stopped.
      def run(target = @root, max_passes: max_passes_default, budget_seconds: FixTime.run_s,
              incremental: @incremental, requested: false, cancellation: nil, task_contract: nil)
        # The interactive pipeline supplies its reviewed contract. Older
        # supervisors/watchers and direct callers get a conservative contract
        # scoped to this exact target; it never declares new paths.
        contract = task_contract || TaskContract.current ||
          TaskContract.for_target(target:, root: @root)
        # The committer is built with the adapter, before Kernel#run establishes
        # its task scope. Pin the validated run contract now so parallel repair
        # workers enforce the same documentation pair at delivery time.
        @committer.task_contract = contract if @committer&.respond_to?(:task_contract=)
        @kernel.run(
          adapter: self, contract:, target:, max_passes:, budget_seconds:,
          incremental:, requested:, cancellation:
        )
      rescue Timeout::ExitException
        # A nested timer whose token escaped its own boundary must end the run truthfully
        # as a timeout, not as a crash in whatever frame the watcher interrupted.
        Master::Result.err("run interrupted by an elapsed timeout", category: :timeout)
      end

      # Installing the token is where this adapter starts honouring it. Kernel#run activates
      # it inside the shared receipt boundary; a caller scoping the adapter directly gets the same.
      def with_cancellation(token)
        previous = @cancellation
        @cancellation = token
        token.activate! if token.respond_to?(:activate!)
        yield
      ensure
        @cancellation = previous
      end

      def cancellation_requested? = @cancellation&.cancelled? == true

      def begin_causal_trace(run_id:, target:, requested:, files:)
        Master::Trace::CausalTrace.clear(@causal_trace_context)
        @causal_trace_context = Master::Trace::CausalTrace.start(
          run_id:, root: @root, agent: "MASTER /fix",
        )
        Master::Trace::CausalTrace.step(
          kind: :context, name: "fix.scope",
          input: { target: relative_target(target), requested: requested == true },
          output: { eligible_files: Array(files).size },
        )
      end

      def cancellation_terminal
        reason = @cancellation.respond_to?(:reason) ? @cancellation.reason : nil
        detail = reason.to_s.strip
        message = detail.empty? ? "/fix cancelled at a safe stage boundary" :
          "/fix cancelled at a safe stage boundary (#{detail})"
        Result.err("CANCELLED: #{message}", category: :cancelled)
      end

      def run_unlocked(target, max_passes:, budget_seconds:, incremental:, requested:)
        mission = nil
        @last_terminal_state = nil
        @outcome_prior = nil
        @convergence_discipline.outcome_prior = nil if @convergence_discipline.respond_to?(:outcome_prior=)
        current_phase = :preflight
        return cancellation_terminal if cancellation_requested?
        return halted_result if halted? && !requested

        current_phase = :stranded_recovery
        RunBudget.current&.phase!("stranded transaction recovery", target:)
        recovery = recover_stranded_transactions!(target:)
        return recovery if recovery.err?

        @pass_runner&.reset_gaps!
        @pass_runner.research_brief = nil if @pass_runner&.respond_to?(:research_brief=)
        # A requested /fix owes a semantic read to every file with a cheap finding and to a rotating
        # slice of the clean ones (Ground::ModePosture.semantic_sample); a file read before and
        # unchanged is not read again (Scan::FindingCache). A pass makes only a budget's worth of
        # those reads, after its mechanical repairs are queued (PassRunner::StreamStage), and the
        # next pass resumes where it stopped, so every file is read across runs. Reading them inline
        # held the first repair for hours. MASTER_SCAN_SEMANTIC_SAMPLE=1 owes a read to every file.
        @pass_runner.full_semantic! if requested && @pass_runner&.respond_to?(:full_semantic!)
        guidance = outcome_guidance(target:, incremental:)
        # A requested /fix lints every line of every eligible file; only an unattended run may sample.
        incremental = requested ? false : guidance.fetch(:incremental)
        @fix_plan_incremental = incremental
        @outcome_prior = guidance[:prediction]
        @convergence_discipline.outcome_prior = @outcome_prior if @convergence_discipline.respond_to?(:outcome_prior=)
        Master::Io::LaneSelection.announce
        current_phase = :corpus
        RunBudget.current&.phase!("corpus collection", target:)
        files = incremental ? @file_collector.collect_changed(target) : @file_collector.collect(target)
        files = blocker_files(files) if CheckFocus.blockers?
        coverage = {
          candidates: @file_collector.candidate_count,
          collected: files.size,
          skipped: @file_collector.skipped,
          blocking_skips: @file_collector.respond_to?(:blocking_skips) ? @file_collector.blocking_skips : {},
        }
        @bus&.publish("fix_loop:corpus", target:, **coverage)
        Master::Trace::Dmesg.status(
          "fix0",
          "corpus candidates=#{coverage[:candidates]} collected=#{coverage[:collected]} skipped=#{coverage[:skipped]}",
        )
        note_uninspectable(coverage[:blocking_skips])
        if coverage[:candidates].positive? && files.empty?
          reasons = @file_collector.skip_reasons.sort_by { |reason, count| [-count, reason] }
          detail = reasons.first(4).map { |reason, count| "#{reason}=#{count}" }.join(", ")
          suffix = detail.empty? ? "" : " (#{detail})"
          return Result.err(
            "fix_loop: corpus collected zero files from #{coverage[:candidates]} candidates#{suffix}",
            category: :validation,
          )
        end
        # Open the durable run and start its single budget before graph building
        # or research. Previously both expensive stages ran before the journal and
        # watchdog existed, so they could consume the whole allowance invisibly.
        current_phase = :journal
        journal = @run_journal.start_or_resume(target:, files:, max_passes:, budget_seconds:)
        run_id = journal["id"]
        RunBudget.current&.phase!("journal", target:, run_id:)
        begin_causal_trace(run_id:, target:, requested:, files:)
        @kernel.bind_fix_run(
          adapter: self, run_id:, target:, max_passes:, budget_seconds:, requested:,
        )
        current_phase = :mission_link
        journal_phase(run_id, "mission_link") do
          mission = mission_for(target:, requested:)
          @kernel.link_fix_mission(mission_id: mission.id, run_id:)
        end
        budget_error = exhausted_budget(journal:)
        if budget_error
          # A prior process can die mid-pass after spending the budget. Recover
          # its persisted transaction before returning the timeout, otherwise
          # each later /fix strands the same half-applied tree forever.
          stranded = @run_journal.active_pass(journal)
          transaction_id = stranded.is_a?(Hash) ? stranded["transaction_id"] : nil
          if transaction_id && (stranded["state"] == "delivery_failed" ||
                                Transaction::Recovery.persisted?(root: @transaction_root, id: transaction_id))
            recovered = resume_active_transaction(
              journal:, run_id:, start_pass: @run_journal.next_pass(journal),
            )
            return finish_run(recovered, target, run_id, mission:, requested:) if recovered.err?
          end

          # The expired run ends with its canonical terminal event, and this
          # invocation's own budget opens a fresh run. Ending here instead cost
          # the whole MASTER target of a four-tree /fix on 2026-10-26.
          finish_run(budget_error, target, run_id, mission:, requested:)

          journal = @run_journal.start_or_resume(target:, files:, max_passes:, budget_seconds:)
          run_id = journal["id"]
          RunBudget.current&.phase!("journal", target:, run_id:)
          begin_causal_trace(run_id:, target:, requested:, files:)
          @kernel.bind_fix_run(
            adapter: self, run_id:, target:, max_passes:, budget_seconds:, requested:,
          )
          mission = nil
          current_phase = :mission_link
          journal_phase(run_id, "mission_link") do
            mission = mission_for(target:, requested:)
            @kernel.link_fix_mission(mission_id: mission.id, run_id:)
          end
          budget_error = exhausted_budget(journal:)
          return finish_run(budget_error, target, run_id, mission:, requested:) if budget_error
        end

        journal_phase(run_id, "budget") { RunBudget.begin_run(root: Master::ROOT, max_passes:, bus: @bus, target:) }

        journal["budget_clock_at"] = RunBudget.elapsed_seconds
        # Capture the immutable plan inside the run's measured budget, but before
        # any structure/repair mutation. Hashing a large corpus is real work and
        # must not happen invisibly ahead of the run journal or watchdog.
        current_phase = :plan
        canonical_root = File.expand_path(defined?(Master::REPO_ROOT) ? Master::REPO_ROOT : @root)
        expanded_target = File.expand_path(target.to_s, @root)
        managed_target = expanded_target == canonical_root ||
          expanded_target.start_with?(canonical_root + File::SEPARATOR)
        repository_root = managed_target ? canonical_root : File.expand_path(@root)
        exclusions = {
          counts: @file_collector.skip_reasons,
          paths: @file_collector.excluded_path_reasons,
          sample: @file_collector.excluded_path_reasons.keys.sort.first(FixPlan::MAX_EXCLUSION_SAMPLE),
        }
        journal_phase(run_id, "plan") do
          @fix_plan = FixPlan.capture(
            root: repository_root, target:, files:, laws: @laws, excluded: exclusions,
            adapters: @pass_runner.assessment_adapters(target:),
            max_passes:, budget_seconds:, task_contract: TaskContract.current,
          )
          TaskContract.attach_plan!(@fix_plan.digest)
          bind_fix_plan!(journal, run_id) || raise("transition_missing: plan binding for run #{run_id}")
          @bus&.publish("fix_loop:plan", **@fix_plan.to_h.slice(
            "digest", "identity_digest", "source_digest", "scope_digest", "law_digest",
            "law_source_digest", "authority_digest", "toolchain_digest", "exclusion_digest",
            "adapter_digest", "eligible_files", "excluded", "adapters", "max_passes",
            "budget_seconds", "deadline_at"
          ).transform_keys(&:to_sym))
        end
        current_phase = :assessment_setup
        if @pass_runner.respond_to?(:begin_assessment_run)
          journal_phase(run_id, "assessment_setup") { @pass_runner.begin_assessment_run(files:, plan: @fix_plan) }
        end
        if RunBudget.stopping || repair_seconds_left(journal) <= 0
          exhausted = RunBudget.pass_boundary(0) ||
            Result.err("wall-clock timeout during fix-plan capture; no repair pass ran", category: :timeout)
          return finish_run(exhausted, target, run_id, mission:, requested:)
        end
        return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?

        current_phase = :begin_run
        journal_phase(run_id, "begin_run") { @convergence_discipline.begin_run(files) }
        return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?

        if requested
          current_phase = :structure
          dependency_result = journal_phase(run_id, "structure") { prepare_dependency_map!(files) }
          return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?
          return finish_run(dependency_result, target, run_id, mission:, requested:) if dependency_result.is_a?(Master::Result)
          current_phase = :architecture_exploration
          architecture = journal_phase(run_id, "architecture_exploration") { explore_architecture(target:, files:, run_id:) }
          return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?
          ux_context = UXRefinementCatalog.prompt_context(target:, root: @root)
          current_phase = :research
          research = journal_phase(run_id, "research") { run_research(target:, files:) }
          return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?
          current_phase = :conversation_probe
          conversation = journal_phase(run_id, "conversation_probe") { run_conversation_probe(target:, files:) }
          return finish_run(cancellation_terminal, target, run_id, mission:, requested:) if cancellation_requested?
          @pass_runner.conversation_findings = conversation.fetch(:findings, [])
          @pass_runner.research_brief = [
            architecture.fetch("brief"),
            ux_context,
            research.fetch(:brief),
            conversation.fetch(:brief),
          ].reject { |part| part.to_s.strip.empty? }.join("\n\n")
        end
        current_phase = :pass
        run_journaled(journal, files:, target:, max_passes:, budget_seconds:, mission:, requested:, incremental:)
      rescue StandardError => e
        payload = {
          error_class: e.class.name,
          error_message: e.message,
          phase: current_phase.to_s,
          run_id: (defined?(run_id) ? run_id : nil),
          backtrace: e.backtrace&.first(8),
        }
        @bus&.publish("fix_loop:crash", **payload)
        Master::Trace::Dmesg.status(
          "fix0",
          "crash #{e.class} @ #{current_phase}: #{e.message.to_s[0, 180]}",
        )
        result = Result.err(
          "fix_loop: crash #{e.class} @ #{current_phase}: #{e.message} @ #{e.backtrace&.first(3)&.join(" | ")}",
          category: :crash,
        )
        if defined?(run_id) && run_id
          begin
            return finish_run(result, target, run_id, mission:, requested:)
          rescue StandardError => finish_error
            Master::Ground::Swallow.log(
              finish_error,
              context: "fix_loop.crash_terminal",
              event_bus: @bus,
            )
            @run_journal&.crash(run_id, "#{e.class}: #{e.message}; terminalization failed: #{finish_error.class}: #{finish_error.message}")
          end
        end
        result
      ensure
        Master::Trace::CausalTrace.clear(@causal_trace_context)
        @causal_trace_context = nil
        cleanup_run_resources(target:, run_id: (defined?(run_id) ? run_id : nil))
      end

      # Final cleanup is separate from repair decisions: it releases only resources
      # owned by this invocation, prunes journal-indexed artifacts, and reports
      # any failure without masking the actual repair result or crash.
      def cleanup_run_resources(target:, run_id:)
        FinalCleanup.new(
          root: @root, bus: @bus, kernel: @kernel, committer: @committer,
          pass_runner: @pass_runner, run_journal: @run_journal
        ).run(target:, run_id:, terminal_state: @last_terminal_state)
      rescue StandardError => error
        @bus&.publish(
          "fix_loop:cleanup",
          run_id:, target: "(cleanup stage error)", terminal_state: @last_terminal_state.to_s,
          status: "warning", warnings: [{ step: "cleanup_stage", error_class: error.class.name }]
        )
        Master::Trace::Dmesg.status("cleanup0", "warning, #{error.class}: #{error.message.to_s[0, 160]}") rescue nil
        nil
      end

      # A cycle's digest is a stable structural signature of resolved
      # source edges. Persist it once and feed the same readback to subsequent
      # architecture probes; no model is asked to rediscover a known tangle.
      def record_dependency_antigens(report)
        store = AntigenStore.new(root: @root)
        Array(report[:cycles] || report["cycles"]).each do |cycle|
          digest = (cycle[:sha256] || cycle["sha256"]).to_s
          next unless digest.match?(/\A[0-9a-f]{64}\z/)

          boundary = "dependency-cycle/#{digest}"
          law = "SINGULARITY_architectural_tangle"
          defect_class = "resolved_source_dependency_cycle"
          next if store.known?(law:, boundary:, defect_class:)

          store.record(
            law:, boundary:, defect_class:,
            evidence: {
              tangle_digest: digest,
              paths: cycle[:paths] || cycle["paths"],
              edge_types: cycle[:edge_types] || cycle["edge_types"],
            },
            note: "resolved source dependency cycle in ReferenceGraph",
            severity: "warning",
          )
        end
        store.recent(limit: 500)
      rescue StandardError => error
        @dependency_antigen_gap = "#{error.class}: #{error.message.to_s[0, 160]}"
        Master::Ground::Swallow.log(error, context: "fix.dependency_antigens", event_bus: @bus)
        []
      end

      # Before a requested /fix can write, read every eligible text source
      # into the repository reference graph and refuse partial dependency maps.
      # The graph is refreshed per run; failed reads and corpus files with no
      # graph node are explicit gaps, not permission to guess.
      def prepare_dependency_map!(files)
        graph = @reference_graph
        snapshot = graph.build(refresh: true, required_paths: files, summary: true)
        failures = Array(snapshot[:analysis_failures])
        missing = Array(files).reject { |path| graph.includes_path?(path) }
        unless failures.empty? && missing.empty?
          detail = []
          detail << "#{failures.size} graph analysis failure(s): #{failures.first(3).map { |row| row[:path] }.join(", ")}" if failures.any?
          detail << "#{missing.size} eligible file(s) absent from dependency graph: #{missing.first(3).map { |path| path.delete_prefix("#{@root}/") }.join(", ")}" if missing.any?
          message = "fix_loop: dependency understanding incomplete; no repair started (#{detail.join("; ")})"
          Master::Trace::Dmesg.status("understand0", "BLOCKED, #{message[0, 180]}")
          @bus&.publish("fix_loop:dependency_map_incomplete", failures: failures.size, missing: missing.size, detail:)
          return Result.err(message, category: :policy)
        end

        graph_metrics = snapshot.fetch(:metrics)
        @dependency_tangle_report = snapshot.fetch(:tangles, { cycles: [], coupling_hotspots: [], metrics: {} })
        @dependency_source_digests = snapshot.fetch(:nodes).filter_map do |path|
          digest = graph.source_digest(File.join(@root, path))
          [path, digest] if digest
        end.to_h
        @dependency_antigens = record_dependency_antigens(@dependency_tangle_report)
        Master::Trace::CausalTrace.step(
          kind: :context, name: "reference_graph.ready",
          input: { files: snapshot[:nodes].size },
          output: { nodes: snapshot[:nodes].size, edges: graph_metrics.fetch(:edge_count),
                    unresolved: graph_metrics[:unresolved_ruby_references].to_i + graph_metrics[:unresolved_local_imports].to_i,
                    dependency_cycles: graph_metrics[:dependency_cycle_count].to_i,
                    coupling_hotspots: graph_metrics[:coupling_hotspot_count].to_i,
                    analysis_failures: 0 },
        )
        Master::Trace::Dmesg.status(
          "understand0",
          "text-source graph indexed, nodes=#{snapshot[:nodes].size}, edges=#{graph_metrics.fetch(:edge_count)}, " \
          "unresolved-ruby=#{graph_metrics[:unresolved_ruby_references]}, " \
          "unresolved-imports=#{graph_metrics[:unresolved_local_imports]}, " \
          "local-import-edges=#{graph_metrics[:resolved_local_import_edges]}, " \
          "dynamic-sites=#{graph_metrics[:dynamic_sites]}, analysis-failures=0",
        )
        @bus&.publish(
          "fix_loop:dependency_map_ready",
          nodes: snapshot[:nodes].size,
          edges: graph_metrics.fetch(:edge_count),
          unresolved_ruby_references: graph_metrics[:unresolved_ruby_references],
          unresolved_local_imports: graph_metrics[:unresolved_local_imports],
          resolved_local_import_edges: graph_metrics[:resolved_local_import_edges],
          dynamic_sites: graph_metrics[:dynamic_sites],
          dependency_cycles: graph_metrics[:dependency_cycle_count].to_i,
          coupling_hotspots: graph_metrics[:coupling_hotspot_count].to_i,
          analysis_failures: 0,
        )
        snapshot
      end

      # A file over the corpus limits (STUDIO/dilla/dilla.rb past the line limit) cannot be read, so
      # the run can never say DONE; it is a gap like an unread file, and the rest of the tree is
      # still repaired. Refusing the run for it left 133 STUDIO files unrepaired.
      def note_uninspectable(skips)
        @uninspectable = skips.to_h
        return if @uninspectable.empty?

        Master::Trace::Dmesg.status("fix0", "uninspectable inputs remain: #{uninspectable_detail}; repairing the rest")
      end

      def uninspectable = (@uninspectable ||= {})

      def uninspectable_detail = uninspectable.map { |reason, count| "#{reason}=#{count}" }.join(", ")

      # Structural sweeps run outside repair transactions: a rename or restructure
      # moves files the pass transaction tracks by path, so each kept change is
      # isolated and returns to fresh observation.
      def sweep_tree(target, run_id, phase: :normal)
        changes = []
        errors = []

        @sweeps.each do |sweep|
          changes.concat(Array(sweep.run(target:, run_id:, phase:)))
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "fix_loop.#{sweep.class.name.split("::").last}", event_bus: @bus)
          errors << e
        end

        return changes if errors.empty?

        details = errors.map { |error| "#{error.class}: #{error.message}" }.join(" | ")
        raise "structural sweep failed: #{details}"
      end

      # The one push of a run: called after final verification, and a no-op when
      # MASTER_FIX_PUSH=each already published every commit.
      def publish_pending!
        @pass_runner.publish_pending!
      end

      def retry_delivery(transaction_id:, expected_head:)
        return Result.err("delivery recovery held by --no-publish", category: :delivery_failed) if ENV["MASTER_FIX_NO_PUBLISH"] == "1"

        transaction = Transaction::Recovery.load_persisted(root: @transaction_root, id: transaction_id, bus: @bus)
        return Result.err("delivery recovery transaction has no recorded commit", category: :policy) unless transaction.delivery.pending?
        return Result.err("delivery recovery commit identity mismatch", category: :policy) unless transaction.delivery.head_after.to_s == expected_head.to_s
        return Result.err("delivery recovery HEAD mismatch", category: :policy) unless @git.head == expected_head

        @git.push
        return Result.err("delivery recovery HEAD changed during push", category: :policy) unless @git.head == expected_head
        ahead, behind = @git.ahead_behind
        return Result.err("delivery recovery left ahead=#{ahead} behind=#{behind} commit(s) after push", category: :infrastructure) unless ahead.zero? && behind.zero?

        result = transaction.delivery.finalize!(head: expected_head, cleanup: false)
        result.err? ? result : Result.ok(:delivery_recovered)
      rescue StandardError => e
        Result.err("delivery recovery: #{e.message}", category: :infrastructure)
      ensure
        transaction&.send(:release_lock)
      end

      def preview(target = @root)
        @pass_runner.reset_gaps!
        files = @file_collector.collect(target)
        violations = @pass_runner.preview_violations(files)
        by_law = violations.group_by { |v| v[:law].to_s }.transform_values(&:size)
        by_file = violations.group_by { |v| v[:file].to_s }.transform_values(&:size)
        structure = @sweeps.filter_map do |sweep|
          sweep.preview(target:, run_id: "preview") if sweep.respond_to?(:preview)
        end.flatten
        Result.ok(
          total: violations.size,
          laws: by_law.sort_by { |_, n| -n }.first(10).to_h,
          files: by_file.sort_by { |_, n| -n }.first(10).to_h,
          structure:,
          transformation_order: @transformation_plan.operations.map(&:name),
          blockers: CheckFocus.only(files).map { |path| path.delete_prefix("#{@root}/") },
          gaps: @pass_runner.gaps,
          coverage: {
            candidates: @file_collector.candidate_count,
            collected: files.size,
            skipped: @file_collector.skipped,
            semantic_inconclusive: @pass_runner.semantic_inconclusive.size,
          },
        )
      end

      def collect_files(target) = @file_collector.collect(target)

      def self.preamble_from_soul
        require_relative "repair_adapter"
        require_relative "../protocol"
        plan = TransformationPlan.new(root: Master::ROOT)
        [Kernel::RepairAdapter.soul_preamble, Protocol.instruction, plan.research_instructions].join("\n\n")
      end

      private

      def base_repair_preamble
        @base_repair_preamble ||= self.class.preamble_from_soul
      end

      def journal_phase(run_id, name)
        @run_journal.phase_start(run_id, name)
        RunBudget.current&.phase!(name, run_id:)
        yield.tap do
          @run_journal.phase_finish(run_id, name)
          RunBudget.current&.phase!("#{name} complete", run_id:)
        end
      end

      # --lane visual: one sweep, grouped, mechanical fixers first, the model once per group left.
      def run_visual_lane(target)
        outcome = VisualLane.new(
          world: visual_world, repo_root: Master::REPO_ROOT,
          say: ->(line) { Master::Trace::Dmesg.status("visual0", line) },
          stop: -> { cancellation_requested? || RunBudget.stopping },
          model_available: -> { visual_model_available? }
        ).run
        @bus&.publish("fix_loop:visual_lane", target:, **outcome.to_h)
        return cancellation_terminal if cancellation_requested?

        visual_terminal(outcome)
      end

      def visual_world
        tools = { reachability: @reachability, committer: @committer,
                  repair_loop: ->(brief) { visual_repair_loop(brief) }, reviewer: method(:visual_review) }
        VisualLaneWorld.new(repo_root: Master::REPO_ROOT, tools:, bus: @bus).world
      end

      def visual_model_available?
        return true unless Master::Io::LaneState.local_only?

        selection = Master::Io::LaneSelection
        router = @agent.model_router if @agent.respond_to?(:model_router)
        candidates = selection::CATALOGUE_TIERS.flat_map { |tier| selection.tier(tier) }
        candidates += Array(router.local_models) if router.respond_to?(:local_models)
        discovered = router.respond_to?(:local_server_models) ? Array(router.local_server_models) : []
        local = (candidates + discovered).select { |id| Master::Io::LaneHealth.local_model?(id) }

        selection.order(local).any? do |id|
          Master::Io::LaneState.usable?(id) && (discovered.include?(id) || selection.alive?(id))
        end
      end

      # The lane proves only what its resweep shows, so a repaired but unmeasured group never
      # reads as DONE, and the ending says which lane ran and what it left.
      def visual_terminal(outcome)
        @pass_runner.record_visual_group_result!(outcome.to_h) if @pass_runner.respond_to?(:record_visual_group_result!)
        resweep = outcome.resweep ? "" : " (no repair, no resweep)"
        detail = "#{outcome.findings} rendered finding(s) in #{outcome.groups} group(s), " \
                 "#{outcome.cleared} cleared, #{outcome.remaining} group(s) remain#{resweep}; report #{outcome.report}"
        Master::Trace::Dmesg.status("visual0", "#{WorkLane.summary}; #{detail}")
        return terminal(:inconclusive, "visual lane: incomplete rendered evidence; #{detail}") unless outcome.complete
        return terminal(:done, "visual lane: rendered groups cleared by the resweep") if
          outcome.remaining.zero? && (outcome.findings.zero? || outcome.resweep)

        terminal(:plateau, "visual lane: #{detail}")
      end

      # A separate council, rather than the repairer, reviews the paired whole
      # viewport and the changed-region crops. VisualReviewer still enforces the
      # strict APPROVE/R<n> receipt; a panel that cannot make that receipt cannot
      # clear a visible change.
      def visual_review(brief, crops)
        primary, *extra = Array(crops).select { |path| File.file?(path) }
        return "REJECT: no before/after screenshot evidence" unless primary

        visual_panel_verdict(visual_approval_panel(primary:, extra:, brief:).run)
      rescue StandardError => e
        "REJECT: critique panel unavailable - #{e.message.to_s[0, 120]}"
      end

      def visual_panel_verdict(panel)
        return "REJECT: critique panel unavailable - #{panel.message.to_s[0, 120]}" if panel.err?

        judge = Array(panel.value![:feedback]).find { |entry| entry[:persona].to_s == "Judge" }
        return "REJECT: critique panel returned no final judge" unless judge
        return "REJECT: #{judge[:position_reason]}" unless judge[:position] == "concur"

        regions = Array(judge[:structured_findings]).filter_map do |finding|
          region = finding["location"].to_s
          evidence = finding["evidence"].to_s
          "#{region}: #{evidence}" if region.match?(/\AR[1-9]\d*\z/) && !evidence.empty?
        end
        ["APPROVE", *regions].join("\n")
      end

      def visual_approval_panel(primary:, extra:, brief:)
        Master::Review::Council::Critique.new(
          mode: :ui,
          agent: @agent,
          event_bus: @bus,
          files: [Master::COUNCIL_PATH],
          visual_image: { path: primary, name: "visual-review-before-after.png", mime: "image/png" },
          visual_images: extra.map { |path| { path:, name: File.basename(path), mime: "image/png" } },
          briefing: visual_approval_brief(brief),
          explore: false,
        )
      end

      def visual_approval_brief(brief)
        <<~TEXT
          #{brief}

          This is an approval review of one already-applied visual repair. The first image pair is
          the whole before/after viewport; remaining images are changed-region crops. The final
          Judge must use position `concur` to approve or `dissent` to reject the repair. For approval,
          return one finding per changed region with location `R<n>`, evidence `Law — observed improvement`,
          and proposed_repair `none`. Reject when the
          evidence is incomplete, the change harms product identity, or any region cannot be explained.
        TEXT
      end

      def visual_repair_loop(brief)
        @kernel.build_repair_loop(
          law: VisualPass::Law.new(VisualPass::LAW_ID), agent: @agent, scanner: @repair_kit.fetch(:scanner),
          root: @root, bus: @bus, learnings: @repair_kit.fetch(:learnings), committer: @committer, stage_commit: true
        ).tap { |loop| loop.injected_preamble = [@repair_kit.fetch(:preamble).call, brief].join("\n\n") }
      end

      # Both cost minutes of model and web time before the first repair; only --lane all asks for them.
      def explore_architecture(target:, files:, run_id:)
        unless WorkLane.runs?(:architecture)
          Master::Trace::Dmesg.status("fix0", "architecture exploration skipped, lane=#{WorkLane.current}")
          return { "status" => "SKIPPED", "targets" => [], "brief" => "" }
        end

        ArchitectureExploration.new(
          root: @root, agent: @agent, bus: @bus, run_journal: @run_journal, run_id:,
          provenance: @fix_plan&.to_h, dependency_tangles: Array(@dependency_tangle_report&.dig(:cycles)),
          antigens: Array(@dependency_antigens), source_digests: @dependency_source_digests || {},
        ).run(target:, files:)
      end

      def run_research(target:, files:)
        unless WorkLane.runs?(:research)
          Master::Trace::Dmesg.status("research0", "skipped, lane=#{WorkLane.current}")
          return { status: "SKIPPED", brief: "" }
        end

        pass = ResearchPass.new(agent: @agent, bus: @bus, plan: @transformation_plan, root: @root)
        research = pass.run(target:, files:)

        Master::Trace::Dmesg.status(
          "research0",
          "#{research.fetch(:status)} domain=#{research.fetch(:domain)} " \
          "fetched=#{research.fetch(:fetched_count)} queries=#{research.fetch(:query_count)} " \
          "hosts=#{research.fetch(:independent_hosts, 0)} target=#{target}",
        )
        research
      end

      # The conversation surface, measured before the repair passes so the council
      # argues about how the replies read, not only how the code looks. The
      # deterministic suite runs without a model; the live turns cost one bounded
      # PTY boot each (MASTER_FIX_CONVERSATION_MAX, default 2).
      def run_conversation_probe(target:, files:)
        unless WorkLane.runs?(:conversation)
          Master::Trace::Dmesg.status("conv0", "skipped, lane=#{WorkLane.current}")
          return { status: "SKIPPED", brief: "", findings: [] }
        end

        ConversationProbe.run(root: @root, target:, agent: @agent, bus: @bus).to_h
      end

      # The look back over the tree after the repair passes: structural consolidation,
      # then naming cleanup. Both work from the repository root.
      def build_sweeps(agent:, root:, bus:, ground_truth: nil, preserve_user_intent: nil)
        expanded_root = File.expand_path(root)
        repo_root = if MasterPaths::TREES.include?(File.basename(expanded_root))
                      File.expand_path("..", expanded_root)
                    else
                      expanded_root
                    end
        restructure = RestructureSweep.new(
          agent:, repo_root:, bus:, transformation_plan: @transformation_plan, ground_truth:,
          preserve_user_intent:, reference_graph: @reference_graph,
        )
        [restructure, RenameSweep.new(agent:, repo_root:, bus:, ground_truth:, preserve_user_intent:)]
      end

      end
    end
  end
end
