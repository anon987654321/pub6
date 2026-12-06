# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "set"
require "time"
require_relative "../kernel"
require_relative "../../boot/paths"
require_relative "../lane_preflight"
require_relative "../lane_probe"

# Some callers load PassRunner directly. Establish the canonical class identity
# before child files reopen FixLoop, without recursively loading a half-evaluated
# convergence adapter.
module Master
  module Fix
    remove_const(:FixLoop) if autoload?(:FixLoop, false)
    const_set(:FixLoop, Kernel::ConvergenceAdapter) unless const_defined?(:FixLoop, false)
  end
end

require_relative "pass_runner/fast_stage"
require_relative "pass_runner/llm_stage"
require_relative "pass_runner/stagnation_detection"
require_relative "pass_runner/evidence_stage"
require_relative "pass_runner/stream_stage"
require_relative "structural_stage"
require_relative "pass_runner/assessment_matrix"
require_relative "../scan_phase"
require_relative "../scan_skip_guard"
require_relative "../transaction"
require_relative "../resource_budget"
require_relative "../wishlist"
require_relative "../constitutional_check"
require_relative "../../review/scan/law_health"
require_relative "../improve"
require_relative "../../operator/polish_lens"
require_relative "../commit_message"

module Master
  module Fix
    class FixLoop
      class PassRunner
        PASS_BUDGET_SECONDS = Integer(ENV.fetch("MASTER_FIX_PASS_BUDGET_S", 8 * 60))

        PassResult = Struct.new(:status, :message, :consecutive_clean, keyword_init: true)

        include FastStage
        include LlmStage
        include StagnationDetection
        include EvidenceStage
        include StreamStage
        include StructuralStage
        include AssessmentMatrix

        def initialize(bus:, committer:, conflict_resolver:, llm_router:, root:,
                       laws:, agent:, scanner:, learnings:, preamble: nil,
                       clean_runs_required:, plateau_window:, ground_truth: nil, homeostat: nil, council: nil,
                       visual_pass: nil, opportunity_pass: nil, preflight: nil, discipline:, wishlist:,
                       reference_graph: nil, kernel: nil, &preamble_builder)
          @bus = bus
          @committer = committer
          @conflict_resolver = conflict_resolver
          @llm_router = llm_router
          @root = root
          @reference_graph = reference_graph
          @kernel = kernel
          @resource_budget = ResourceBudget.new(root:)
          @agent = agent
          @scanner = scanner
          @assessment_mutex = Mutex.new
          @assessment_ledger = nil
          @assessment_observation = nil
          @assessment_plan = nil
          @assessment_last_pass = 0
          @scan_phase = ScanPhase.new(scanner:, root:, bus:)
          @skip_guard = ScanSkipGuard.new
          @preflight = preflight || Preflight.new(root:, bus:)
          @learnings = learnings
          @base_preamble = preamble
          @preamble_builder = preamble_builder
          @law_order = LawOrder.new(laws:, learnings:, bus:, root:)
          take_limits(clean_runs_required:, plateau_window:, ground_truth:, homeostat:, council:, visual_pass:, opportunity_pass:, discipline:, wishlist:)
        end

        def take_limits(clean_runs_required:, plateau_window:, ground_truth:, homeostat:, council:, visual_pass:, opportunity_pass:, discipline:, wishlist:)
          @clean_runs_required = clean_runs_required
          @plateau_window = plateau_window
          @violation_counts = Hash.new(0)
          @law_recurrence = Hash.new(0)
          @ground_truth = ground_truth
          @homeostat = homeostat
          @council = council
          @visual_pass = visual_pass
          @opportunity_pass = opportunity_pass
          @wishlist = wishlist
          @discipline = discipline
          @ground_truth_failures = 0
          emit_coverage = lambda do |target, pass|
            semantic = @scan_phase.semantic_full? ? "full" : "conditional/sampled"
            # This is an adapter inventory, not a receipt that a review ran.
            # The council emits separate start, completion, veto and inconclusive events.
            abstract = @council ? "configured" : "unavailable"
            visual = @visual_pass&.applicable?(target) ? "configured-rendered" : "not-applicable"
            lexical_opportunities = @opportunity_pass&.applicable?(target) ? "bounded-tree-heuristics" : "no-universal-adapter"
            matrix_status = assessment_matrix_status
            matrix_label = case matrix_status
                           when :complete then "runtime_ledger_complete"
                           when :incomplete then "runtime_ledger_partial"
                           else "contract_only_not_measurement"
                           end
            matrix_summary = assessment_matrix_summary
            @bus&.publish(
              "fix_loop:coverage",
              pass:,
              evidence: "configuration",
              lexical: "mechanical+structural-full-eligible-corpus",
              structural: "full-eligible-corpus",
              lexical_violations: "fixture-backed deterministic detectors; universal tree coverage not measured",
              lexical_opportunities: "declared opportunity-mode detectors plus bounded tree heuristics; universal per-law coverage not measured",
              semantic_violations: semantic == "full" ? "separate violation request per applicable recognized-language file; surface matrix not measured" : semantic,
              semantic_opportunities: semantic == "full" ? "separate opportunity request per applicable recognized-language file; surface matrix not measured" : semantic,
              semantic:,
              abstract:,
              opportunity: lexical_opportunities,
              visual:,
              assessment_matrix: matrix_label,
              assessment_matrix_status: matrix_status.to_s,
              assessment_matrix_summary: matrix_summary,
            )
            Master::Trace::Dmesg.status(
              "fix0",
              "pass #{pass}, coverage-plan (not execution proof) lexical-violations=mechanical+structural " \
              "lexical-opportunities=#{lexical_opportunities} semantic-violations=configured-#{semantic} " \
              "semantic-opportunities=configured-#{semantic} visual=#{visual} " \
              "law-stream-surface-matrix=#{matrix_status.to_s.upcase}#{matrix_cells(matrix_summary)}",
            )
          end
          @coverage_reporter = emit_coverage
          @pass_progress = false
        end

        # Measurable/unmeasurable/not-applicable cells per stream, so INCOMPLETE says how.
        def matrix_cells(summary)
          coverage = summary.is_a?(Hash) ? summary[:stream_coverage] : nil
          return "" unless coverage.is_a?(Hash)

          cells = coverage.map do |stream, row|
            " #{stream}=#{row.values_at(:measurable, :unmeasurable, :not_applicable).join("/")}"
          end
          cells.join
        end

        def full_semantic!
          @scan_phase.full_semantic!
          self
        end

        def research_brief=(brief)
          @research_brief = brief.to_s.strip
          @preamble = nil
        end

        def repair_preamble
          @preamble ||= begin
            base = @preamble_builder&.call || @base_preamble
            @research_brief.to_s.empty? ? base : [base.to_s.strip, @research_brief].join("\n\n")
          end
        end

        # The conversation stage's findings ride one repair pass, like the wishlist's:
        # merged once into found, then consumed, so a stalled conversation repair is
        # re-raised by the next probe (next pass or run) instead of repeating forever.
        def conversation_findings=(findings)
          @conversation_findings = Array(findings)
        end

        def take_conversation_findings
          findings = @conversation_findings
          @conversation_findings = nil
          Array(findings)
        end

        def pass_progress? = @pass_progress == true
        def publish_pending! = @committer.publish_pending!

        def uninspected = (@uninspected ||= {})
        def stage_failures = (@stage_failures ||= Hash.new { |hash, stage| hash[stage] = [] })
        def semantic_inconclusive
          @scanner.respond_to?(:semantic_gaps) ? @scanner.semantic_gaps : {}
        end

        def gaps? = [uninspected, stage_failures, semantic_inconclusive, semantic_pending].any? { |gap| !gap.empty? }
        def gaps = {
          uninspected: uninspected.dup,
          stage_failures: stage_failures.transform_values(&:dup),
          semantic_inconclusive: semantic_inconclusive.dup,
          semantic_pending: semantic_pending.dup,
        }

        def reset_gaps!
          @uninspected = nil
          @semantic_pending = nil
          @skip_guard.reset!
          @stage_failures = nil
          @scanner.reset_semantic_gaps! if @scanner.respond_to?(:reset_semantic_gaps!)
          self
        end

        def cleanup_visual_runtime
          @visual_pass&.stop_runtime!
        end

        # Scratch captures are run-owned; the durable visual evidence lives in the journal.
        def cleanup_visual_artifacts
          @visual_pass&.cleanup
        end

        # All production pass repairs go through the Kernel-owned repair policy.
        # Standalone runners load the same implementation rather than a second class.
        def build_repair_loop(**options)
          repair_preamble
          return @kernel.build_repair_loop(**options) if @kernel

          require_relative "../kernel/repair_adapter"
          Kernel::RepairAdapter.new(**options)
        end

        # A lane cool-off during the scan recovers on its own, so it must not
        # cost the pass its life (the OPENBSD run of 2026-11-09 died exactly
        # there). Wait out the silence, then rescan once; a second cool-off
        # aborts the pass as before.
        LANE_COOLOFF_MAX_WAIT_S = Master::Io::LaneSilence::SILENCE_COOLOFF_S + 30
        LANE_COOLOFF_POLL_S = 10

        def violations(files)
          attempt_violations(files)
        rescue LaneCooloffSkipError => e
          @bus&.publish("fix_loop:lane_cooloff", error: e.message[0, 200])
          Master::Trace::Dmesg.status("fix0", "lane cool-off during scan; waiting for the lane, then rescanning"[0, 180])
          wait_out_lane_cooloff
          @skip_guard.reset!
          attempt_violations(files)
        end

        def wait_out_lane_cooloff
          waited = 0
          while waited < LANE_COOLOFF_MAX_WAIT_S && lane_silent?
            sleep(LANE_COOLOFF_POLL_S)
            waited += LANE_COOLOFF_POLL_S
          end
        end

        def lane_silent?
          Master::Io::LaneState.any_lane_silent?
        rescue StandardError
          # If the silence store cannot answer, do not wait on its account.
          false
        end

        def attempt_violations(files)
          paths = Array(files)
          # Preview calls this outside observe_pass; seed the denominator here too
          # so the systemic-skip guard has accurate evidence in both paths.
          @scan_total = paths.size
          resolve_violations(paths.flat_map { |path| violations_for(path) })
        end

        def violations_for(path)
          unless File.exist?(path)
            note_assessment_path(path, :failed, reason: "file absent at observation")
            return []
          end

          preflight = @preflight.findings([path])
          if preflight.any?
            note_assessment_path(path, :preflight, reason: "preflight short-circuited scanner observation")
            return preflight.map { |finding| Violation.from_finding(finding, file: path.delete_prefix("#{@root}/")) }
          end

          result = @scan_phase.call(path)
          unless result.ok?
            note_assessment_path(path, :failed, reason: result.message)
            return skip_unreadable(path, result)
          end

          findings = result.value!.map { |finding| Master::Review::Scan::LawHealth.annotate(finding) }
          note_assessment_path(path, :scanned, findings:)
          @bus&.publish("fix_loop:scan_progress", file: path.delete_prefix("#{ @root }/"), count: findings.size) if findings.any?
          findings.select { |finding| Severity.at_least?(finding.fetch(:severity, :warning), :warning) }
                  .map { |finding| Violation.from_finding(finding, file: path.delete_prefix("#{@root}/")) }
        end

        def resolve_violations(raw)
          @conflict_resolver.filter_findings(raw.map(&:to_h)).map { |row| row.transform_keys(&:to_sym) }
        end

        MAX_UNINSPECTED_LINES = 20

        def skip_unreadable(path, result)
          relative = path.delete_prefix("#{@root}/")
          uninspected[relative] = result.message.to_s[0, 200]
          @skip_guard.record(relative, result)
          @skip_guard.check!(total: @scan_total.to_i)
          @bus&.publish("fix_loop:unreadable", file: relative, category: result.category, message: result.message)
          if uninspected.size <= MAX_UNINSPECTED_LINES
            Master::Trace::Dmesg.status("fix0", "scan skipped #{relative}: #{result.message}"[0, 180])
          end
          []
        end

        def guarded(stage, pass, fallback = nil)
          enter_phase(stage)
          yield
        rescue StandardError => e
          stage_failures[stage] << "pass #{pass}: #{e.class}: #{e.message.to_s[0, 160]}"
          @bus&.publish("fix_loop:stage_failed", stage:, pass:, error_class: e.class.name, message: e.message)
          Master::Trace::Dmesg.status("fix0", "pass #{pass}, #{stage} failed, carrying on: #{e.class}: #{e.message}"[0, 200])
          Master::Ground::Swallow.log(e, context: "fix_loop.stage.#{stage}", event_bus: @bus, severity: :load_bearing)
          fallback
        end

        def enter_phase(stage, pass = nil)
          Master::Review::PassClock.reset_cancel!
          @bus&.publish("fix_loop:phase", stage:, pass:)
        end

        def run_pass(files:, target:, pass:, deadline:, transaction_id:, history:, seen_snapshots:,
                     recurring_violations:, consecutive_clean:, wishlist_proposals: [], run_id: nil)
          plan_failures = stage_failures.fetch(:fix_plan, [])
          if plan_failures.any?
            message = "fix plan refresh remains inconclusive; no repair pass attempted: #{plan_failures.last}"
            Master::Trace::Dmesg.status("fix0", message[0, 200])
            return PassResult.new(status: :continue, consecutive_clean: 0, message:)
          end

          pass_mtimes = mtimes(files)
          # Credential paths are refused by Core::World#within at fingerprint
          # time, so one secrets file anywhere in the pass list would crash the
          # transaction and fail the whole run (STUDIO/lora/johann/subject.env
          # did exactly that). Drop them once, here, with a note.
          secrets = files.select { |path| Master::Core::World.secret?(path) }
          unless secrets.empty?
            Master::Trace::Dmesg.status(
              "fix0",
              "pass #{pass}: dropped #{secrets.size} credential file(s) from the pass: " +
                secrets.map { |p| File.basename(p) }.first(3).join(", "),
            )
            files = files.reject { |path| Master::Core::World.secret?(path) }
            pass_mtimes = mtimes(files)
          end
          @pass_progress = false
          @human_decision_required = false
          @coverage_reporter&.call(target, pass)
          start_pass_transaction(files:, target:, pass:, transaction_id:, run_id:)
          begin_assessment_pass(pass, files)
          stale_plan_paths = if @assessment_ledger && @assessment_mutex
                               @assessment_mutex.synchronize do
                                 Array(@assessment_observation && @assessment_observation[:stale_plan_paths]).dup
                               end
                             else
                               []
                             end
          if stale_plan_paths.any?
            @assessment_mutex.synchronize { @assessment_observation = nil }
            @committer.abort_transaction!
            @bus&.publish(
              "fix_loop:plan_stale_before_pass",
              pass:, files: stale_plan_paths.first(20),
              plan_digest: @assessment_plan&.digest
            )
            return PassResult.new(
              status: :continue,
              consecutive_clean: 0,
              message: "source signature changed after plan capture; refreshed plan required before repair",
            )
          end
          found, streamed = observe_pass(files, target, pass, deadline)

          visual, opportunities, found = guarded(:evidence, pass, [nil, nil, found]) do
            merge_evidence_findings(target:, files:, pass:, found:)
          end
          finalize_assessment_pass(pass, visual:, opportunities:)
          found += Wishlist.findings(wishlist_proposals, root: @root)
          found += take_conversation_findings
          return evidence_abort_result(visual, opportunities) if found.empty? && (visual&.err? || opportunities&.err?)

          found, shed = guarded(:improvements, pass, [found, nil]) do
            supplement_with_improvements(found, pass:, files:, deadline:, consecutive_clean:)
          end
          return shed if shed

          @discipline.observe(pass:, findings: found, files:, progressed: @pass_progress)
          unless Master::Fix::ConstitutionalCheck.admit_clean?(found)
            residual = Master::Fix::ConstitutionalCheck.residual_errors(found)
            Master::Trace::Dmesg.status(
              "fix0",
              "pass #{pass}: #{residual.size} constitutional error(s) block clean/done",
            )
            found = residual if found.empty?
          end
          return clean_pass_result(files, pass_mtimes, pass, consecutive_clean) if found.empty?
          return blockers_cleared(files, pass) if CheckFocus.cleared?(found)
          return plateau_result(found) if stagnant?(history, seen_snapshots, recurring_violations, found, pass, progressed: @pass_progress)

          dispatch_llm_stages(unstreamed(found, streamed), files, pass, deadline, visual, run_id:) unless CodeWatch.requested?
          delivered = deliver_pass(found, files, pass)
          return delivered unless CodeWatch.requested? && delivered.status == :continue

          PassResult.new(status: :reloading, consecutive_clean: 0, message: "MASTER changed on origin/main")
        rescue StandardError
          @committer.abort_transaction!
          raise
        ensure
          @visual_pass&.cleanup
        end

        def finish_transaction(files, pass, result)
          delivery = @committer.finish_transaction(CommitMessage.pass(:clean, pass), owned_paths: files)
          return PassResult.new(status: :delivery_failed, consecutive_clean: 0, message: delivery.message) if delivery.err?

          result
        end

        def abort_transaction(result = nil)
          @committer.abort_transaction!
          result
        end

        private

        # A finding that needs a person was never applied, so it does not taint the pass's other
        # repairs: they are delivered, and the finding is reported for a person. Ending the run here
        # threw away every verified fix of the pass and stopped the run on any one such finding.
        def deliver_pass(found, files, pass)
          delivery = @committer.finish_transaction(CommitMessage.pass(:pass, pass), findings: found, owned_paths: files)
          return PassResult.new(status: :delivery_failed, consecutive_clean: 0, message: delivery.message) if delivery.err?

          if @human_decision_required
            Master::Trace::Dmesg.status("fix0", "pass #{pass}: a finding needs a person and was left; " \
                                                  "the rest was delivered")
          end
          PassResult.new(status: :continue, consecutive_clean: 0)
        end

        def clean_pass_result(files, pass_mtimes, pass, consecutive_clean)
          result = handle_clean_pass(files, pass_mtimes, pass, consecutive_clean)
          return abort_transaction(result) if result.status == :validation_failed

          finish_transaction(files, pass, result)
        end

        def start_pass_transaction(files:, target:, pass:, transaction_id:, run_id: nil)
          boundary_scope = Master::Phoenix.scope_for(target, root: @root)
          @committer.baseline!(scope: boundary_scope)
          @bus&.publish("fix_loop:boundary_scope", target:, boundaries: boundary_scope)
          transaction = Transaction.new(root: @root, paths: files, id: transaction_id, bus: @bus)
          @committer.begin_transaction!(transaction)
          @bus&.publish("fix_loop:pass_start", pass:, target:, file_count: files.size, run_id:)
        end

        def blockers_cleared(files, pass)
          Master::Trace::Dmesg.status("fix0", "pass #{pass}: the files the red checks named are clean (--until-checks)")
          finish_transaction(files, pass, PassResult.new(status: :blockers_cleared, consecutive_clean: 0,
                                                         message: "blockers cleared"))
        end

        def plateau_result(found)
          abort_transaction
          PassResult.new(status: :plateau, consecutive_clean: 0,
                         message: "incomplete: #{found.size} unresolved findings at plateau")
        end

        def supplement_with_improvements(found, pass:, files:, deadline:, consecutive_clean:)
          elevation = Array(elevation_findings(files:, pass:))
          if found.empty? && consecutive_clean.zero?
            resources = @resource_budget.measure
            if @resource_budget.critical?(resources)
              @committer.abort_transaction!
              @bus&.publish("fix_loop:model_work_shed", pass:, reasons: resources[:reasons], values: resources[:values])
              Master::Trace::Dmesg.status("fix0", "pass #{pass}, improvement review shed: #{resources[:reasons].join("; ")}")
              shed = PassResult.new(status: :plateau, consecutive_clean: 0, message: "model work shed: #{resources[:reasons].join("; ")}")
              return [found + elevation, shed]
            end

            enter_phase(:council_improve, pass)
            review = @council&.improve(files:, pass:, deadline:)
            if review.respond_to?(:err?) && review.err?
              stage_failures[:improvements] << "pass #{pass}: #{review.message}"
              @bus&.publish("fix_loop:improvement_council_inconclusive", pass:, reason: review.message)
              return [found + elevation, nil]
            end
            return [found + elevation + Array(review), nil]
          end
          [found + elevation, nil]
        end

        # The Elevation Engine: even a pass with repairs outstanding owes the
        # tree its strongest improvement step, because /fix improves, it does
        # not only repair. The engine's findings carry their own law id and
        # route to the improvement stage; on the elevate lane they are the
        # primary output, on the other lanes they ride alongside the repairs.
        def elevation_findings(files:, pass:)
          lane = WorkLane.current
          return [] unless WorkLane.elevate? || WorkLane.runs?(:improve_code)
          return [] if lane != :elevate && @elevation_used_for_pass == pass

          @elevation_used_for_pass = pass
          engine = Improve::Engine.new(root: @root, lane:)
          found = engine.elevate(files:)
          polish = mechanical_polish_findings(files:)
          found.concat(polish)
          ideas = WorkLane.runs?(:ideate) ? engine.ideate(files:) : []
          restructures = WorkLane.runs?(:restructure_drive) ? engine.restructure_proposals(files:) : []
          coverage = Improve::Domains.coverage(files:)
          found += ideas_to_findings(ideas, pass:)
          @bus&.publish("fix_loop:structural_candidates", pass:, count: restructures.size, delivery: "structural_sweep")
          record_improvement_assessment!(
            pass:, findings: found.size, ideas: ideas.size, restructures: restructures.size,
            files_seen: coverage.fetch(:files_seen), measured_files: coverage.fetch(:measured_files),
            domains: coverage.fetch(:domains),
            quality_areas: coverage.fetch(:quality_areas, []),
            external_review_areas: coverage.fetch(:external_review_areas, []),
          ) if respond_to?(:record_improvement_assessment!)
          unless found.empty?
            Master::Trace::Dmesg.status(
              "fix0", "pass #{pass}, elevation #{found.size} step(s) toward the ideal (lane=#{lane})"
            )
            @bus&.publish("fix_loop:elevation", pass:, steps: found.size, lane: lane.to_s)
          end
          found
        end

        # PolishLens supplements the ordinary source-domain probes with
        # deterministic repository-hygiene candidates. It is opt-in under the
        # same operator gate as the durable backlog executor, and it can only
        # name files already owned by this pass in one registered tree. Its
        # findings enter the existing Council-selected improvement repair,
        # transaction, veto and proof path; it never writes or starts a second
        # mission queue.
        def mechanical_polish_findings(files:)
          return [] unless ENV["MASTER_BACKLOG_AUTORUN"] == "1"

          scoped = Array(files).filter_map do |path|
            absolute = File.expand_path(path, @root)
            next unless absolute.start_with?(File.expand_path(@root) + File::SEPARATOR)

            absolute
          end
          trees = scoped.map do |path|
            path.delete_prefix(File.expand_path(@root) + File::SEPARATOR).split(File::SEPARATOR).first
          end.uniq
          return [] unless trees.one? && MasterPaths::TREES.include?(trees.first)

          ::Operator::PolishLens.findings_for_paths(root: @root, paths: scoped)
            .select { |finding| finding.path.split("/").first == trees.first }
            .first(3)
            .map do |finding|
              {
                law: Improve::LAW_ID,
                kind: :improvement,
                file: finding.path,
                line: [finding.line.to_i, 1].max,
                severity: Improve::SEVERITY,
                confidence: Improve::CONFIDENCE,
                message: "polish[lens:#{finding.id}] Law=#{finding.law}: #{finding.detail}; proposed=#{finding.edit}; proof=#{finding.proof}",
                fix: finding.edit,
              }
            end
        end

        def ideas_to_findings(ideas, pass:)
          Array(ideas).first(3).map.with_index do |idea, index|
            { law: Improve::LAW_ID, kind: :improvement, file: "docs/IDEATION.md", line: index + 1,
              severity: Improve::SEVERITY, confidence: Improve::CONFIDENCE,
              message: "elevation[ideate] #{idea.kind}: #{idea.title}",
              fix: "Record this idea where it belongs (doc, issue or implementation); an idea only counts when written down." }
          end
        end

        def dispatch_llm_stages(found, files, pass, deadline, visual, run_id: nil)
          resources = @resource_budget.measure
          if @resource_budget.critical?(resources)
            @bus&.publish("fix_loop:model_work_shed", pass:, reasons: resources[:reasons], values: resources[:values])
            Master::Trace::Dmesg.status("fix0", "pass #{pass}, model work shed: #{resources[:reasons].join("; ")}")
            return
          end

          @homeostat&.observe(:llm_call)
          routed = route_findings(found)
          source_found = routed.fetch(:source)
          council = guarded(:council, pass) { @council&.run(files: files_with_violations(source_found, files), pass:, deadline:) } if source_found.any?
          urgent = source_found.any? { |finding| %w[critical error high].include?(finding[:severity].to_s) }
          # Preserve source-law dependency order when an urgent finding needs repair.
          guarded(:model_fixes, pass) { run_llm_stage(source_found, files, pass, deadline, council:) } if urgent
          guarded(:visual, pass) do
            run_visual_stage(routed.fetch(:visual), pass:, image: visual&.value!&.fetch(:image, nil), files:, deadline:)
          end if routed.fetch(:visual).any?
          improvements = (routed.fetch(:improvement) + Array(council&.fetch(:improvements, []))).uniq
          guarded(:improvements_fix, pass) { run_improvement_stage(improvements, pass:, files:, deadline:) } if improvements.any?
          guarded(:opportunities, pass) { run_opportunity_stage(routed.fetch(:opportunity), files, pass, deadline, council:) } if routed.fetch(:opportunity).any?
          guarded(:wishlist, pass) { run_wishlist_stage(routed.fetch(:wishlist), pass:, files:, deadline:, run_id:) } if routed.fetch(:wishlist).any?
          guarded(:model_fixes, pass) { run_llm_stage(source_found, files, pass, deadline, council:) } if !urgent && source_found.any?
        end

        def route_findings(found)
          by_law = ->(law_id) { found.select { |violation| violation[:law].to_s == law_id } }
          special = [VisualPass::LAW_ID, OpportunityPass::LAW_ID, CouncilRound::IMPROVEMENT_LAW_ID, Wishlist::LAW_ID,
                     Improve::LAW_ID]
          {
            source: unremembered(found.reject { |violation| special.include?(violation[:law].to_s) }),
            improvement: by_law.(CouncilRound::IMPROVEMENT_LAW_ID) + by_law.(Improve::LAW_ID),
            opportunity: by_law.(OpportunityPass::LAW_ID),
            visual: by_law.(VisualPass::LAW_ID),
            wishlist: by_law.(Wishlist::LAW_ID),
          }
        end

        def run_fast_stage(files, pass)
          fixed = fast_pass(files)
          if fixed > 0
            @pass_progress = true
            @committer.commit_if_dirty(CommitMessage.pass(:fast, pass), owned_paths: files)
          end
          fixed
        end

        def observe_pass(files, target, pass, deadline)
          @scan_total = files.size
          guarded(:fast_fixes, pass) { run_fast_stage(files, pass) }
          guarded(:lane_probe, pass) { probe_lanes_once }
          enter_phase(:stream, pass)
          begin_assessment_pass(pass, files)
          found, streamed = streaming_observation(files, target, pass, deadline)
          structure = files.empty? ? [] : guarded(:structure, pass, []) { structural_findings(files:) }
          [found + structure, streamed]
        end

        def probe_lanes_once
          return if @lanes_probed

          @lanes_probed = true
          return unless LaneProbe.enabled? && ENV["MASTER_IN_PROOF"] != "1" && @agent.respond_to?(:ask_once)
          # This probe follows the deterministic fast stage. Unavailable lanes
          # are shed from model work; they do not erase independent findings.
          models = if @agent.respond_to?(:candidate_models)
                     Array(@agent.candidate_models(task_type: :code_generation))
                   else
                     []
                   end
          models = models.select { |model| Master::Io::LaneSelection.alive?(model) }
          if Master::Io::LaneState.local_only?
            models.select! { |model| Master::Io::LaneHealth.local_model?(model) }
          elsif models.empty?
            models = Master::Io::LaneSelection.catalogue.select do |model|
              Master::Io::LaneSelection.alive?(model)
            end
          end
          # Nothing selection calls alive died since the preflight; the llm
          # stage names the refusal per file. An empty probe would say
          # "no lane answered" without having asked one.
          return if models.empty?

          LaneProbe.run(models:, ask: LaneProbe.ask_with(@agent))
        end

        def run_observation_stage(files, target)
          violations(files).tap { |v| emit_topology(v, target) }
        end

        def files_with_violations(found, files)
          named = found.filter_map { |violation| violation[:file].to_s }.uniq.select { |path| File.file?(path) }
          named.empty? ? files.first(CouncilRound::FILES_PER_ROUND) : named
        end

        def run_llm_stage(found, files, pass, deadline, council: nil)
          if circuit_open?
            @bus&.publish("fix_loop:llm_skipped", pass:, reason: "circuit_open", open: open_breakers)
            Master::Trace::Dmesg.status("fix0", "pass #{pass}, model fixes skipped, circuit open for #{open_breakers.join(", ")}")
            return 0
          end
          return 0 unless llm_stage_resources_ok?(pass)

          pass_deadline = [Time.now + PASS_BUDGET_SECONDS, deadline].min
          llm_fixed = llm_pass(violations: found, files:, pass:, deadline: pass_deadline, council:)
          @pass_progress = true if llm_fixed.positive?
          Master::Trace::Dmesg.status("fix0", "pass #{pass}, #{llm_fixed} of #{Master::Trace::Dmesg.counted(found.size, "violation")} fixed")
          if llm_fixed.positive?
            @committer.commit_if_dirty(CommitMessage.pass(:llm, pass), findings: found, owned_paths: files)
          end
          track_recurrence(found)
          llm_fixed
        end

        def llm_stage_resources_ok?(pass)
          resources = @resource_budget.measure
          if @resource_budget.critical?(resources)
            @bus&.publish("fix_loop:llm_skipped", pass:, reason: "resource_critical",
                          reasons: resources[:reasons], values: resources[:values])
            Master::Trace::Dmesg.status("fix0", "pass #{pass}, model fixes shed: #{resources[:reasons].join("; ")}")
            return false
          end
          @bus&.publish("fix_loop:resource_warning", pass:, reasons: resources[:reasons]) if @resource_budget.warning?(resources)
          true
        end

        def handle_clean_pass(files, pass_mtimes, pass, consecutive_clean)
          ground_truth = ground_truth_violations(files)
          unless ground_truth.empty?
            @ground_truth_failures += 1
            @bus&.publish("fix_loop:ground_truth_failed", pass:, violations: ground_truth.size,
                                                          consecutive: @ground_truth_failures)
            status = @ground_truth_failures >= @clean_runs_required ? :validation_failed : :continue
            refused = "#{ground_truth.size} file(s) failed the ground truth after #{pass} pass(es)"
            return PassResult.new(status:, consecutive_clean: 0, message: refused)
          end
          @ground_truth_failures = 0
          @bus&.publish("fix_loop:ground_truth_ok", pass:)
          unless quiescent?(files, pass_mtimes)
            @bus&.publish("fix_loop:quiesce_wait", pass:)
            return PassResult.new(status: :continue, consecutive_clean: 0)
          end
          clean_count = consecutive_clean + 1
          @bus&.publish("fix_loop:clean", pass:, consecutive_clean: clean_count)
          @homeostat&.observe(:llm_success)
          proof = @discipline.clean_proof(
            files:, pass:, clean_runs: clean_count, required_runs: @clean_runs_required, findings: ground_truth,
          )
          unless proof[:eligible]
            return PassResult.new(
              status: proof[:fatal] ? :validation_failed : :continue,
              consecutive_clean: proof[:fatal] ? 0 : clean_count,
              message: proof[:reason],
            )
          end
          @bus&.publish("fix_loop:convergence_proof", pass:, clean_runs: clean_count,
                        files_verified: proof[:files_verified], quality_delta: proof[:quality_delta],
                        diminishing_returns: proof[:diminishing_returns], best_pass: proof[:best_pass])
          status = :clean
          PassResult.new(status:, message: "clean after #{pass} pass(es)", consecutive_clean: clean_count)
        end

        def ground_truth_violations(files)
          return [] unless @ground_truth

          files.filter_map do |path|
            next unless File.exist?(path)

            result = @ground_truth.assert_fresh!(path, reason: "claim_task_complete")
            next if result.ok?

            { law: "GROUND_TRUTH", file: path.delete_prefix("#{@root}/"), line: 0, message: result.message }
          end
        end

        def mtimes(files) = files.to_h { |p| [p, File.exist?(p) ? File.mtime(p).to_f : nil] }

        def quiescent?(files, before)
          mtimes(files) == before
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "PassRunner.quiescent?")
          false
        end

        def emit_topology(found, target)
          by_mod = found.group_by { |v| v[:file].to_s.split("/").first(3).join("/") }.transform_values(&:size)
          @bus&.publish("codebase:topology", {
            timestamp: Time.now.utc.iso8601,
            target: target.delete_prefix("#{@root}/"),
            total_violations: found.size,
            any_dirty: found.any?,
            modules: by_mod.map { |path, count| { path:, violations: count } },
          })
        end

        def track_recurrence(found)
          tally = found.group_by { |v| v[:law].to_s }.transform_values(&:size)
          tally.each do |law_id, _|
            @law_recurrence[law_id] += 1
            next unless @law_recurrence[law_id] >= 3

            @law_recurrence.delete(law_id)
            sample = found.select { |v| v[:law].to_s == law_id }.first(5)
            @bus&.publish("fix_loop:soul_proposal", root: @root, law: law_id, sample:)
          end
          (@law_recurrence.keys - tally.keys).each { |key| @law_recurrence.delete(key) }
        end
        def circuit_open? = @llm_router.circuit_open?
        def open_breakers = @llm_router.open_breakers
      end
    end
  end
end
