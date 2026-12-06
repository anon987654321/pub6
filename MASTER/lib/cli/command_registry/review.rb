# frozen_string_literal: true

require_relative "../../review/council/critique"
require_relative "../../fix/execution_trace"
require_relative "../../fix/check_focus"
require_relative "../../fix/work_lane"
require_relative "../../fix/lane_preflight"
require_relative "../pipeline/residual"
require_relative "../pipeline/target_resolver"
require_relative "../../operator/check_chain"
require_relative "../../boot/paths"
require "digest"
require "json"
require "time"
require_relative "../../io/exec"
require_relative "../../fix/structural_recipes"

module Master
  module CLI
    module CommandRegistry
      module_function

      SNAPSHOT_EXTENSIONS = %w[.rb .erb .yml].freeze
      SNAPSHOT_SKIP_SEGMENTS = %w[
        .git .bundle node_modules vendor tmp log coverage storage cache dist build knowledge public var
      ].freeze

      MAX_FIX_CHECK_ROUNDS = Integer(ENV.fetch("MASTER_FIX_CHECK_ROUNDS", "5"))
      # The /fix reads that were standalone slash commands: --prove renders the
      # convergence proof with its durable receipts (the record /fix itself
      # writes) and --explain the measured five-tree topology. Neither reaches
      # the repair pipeline.
      CONVERGENCE_READ = /\A--(prove|explain)\b\s*(.*)\z/i.freeze

      def convergence_read?(raw) = CONVERGENCE_READ.match?(raw)

      def convergence_read(raw, root:)
        read = raw.match(CONVERGENCE_READ)
        render_convergence(mode: read[1].downcase, remainder: read[2].to_s, raw:, root:)
      end

      def render_convergence(mode:, remainder:, raw:, root:)
        target = remainder.split(/\s+/).reject do |token|
          token.match?(DISPATCH_FLAG) || token.match?(ONLY_FLAG) || DMESG_FLAGS.key?(token.downcase)
        end
        # The proof and the topology measure walk the governed trees, so they
        # need the repository root. The dispatch root is MASTER/, the runtime's
        # own directory: passing it here made /fix --prove look for
        # MASTER/MASTER/convergence.yml and /explain measure every tree as
        # files=0.
        repo_root = Master.repo_root
        result = with_dmesg_verbosity(raw) do
          case mode
          when "prove"
            render_proof(root: repo_root, target:)
          when "explain"
            Master::Convergence::Architecture.render(root: repo_root, target: target.join(" "))
          end
        end
        result
      rescue StandardError => e
        "#{mode}0: failed - #{e.class}: #{e.message}"
      end

      def render_proof(root:, target:)
        return Master::Convergence::Proof.render(root:) unless target.first == "history"

        Master::Convergence::Proof.history(root:, argument: target.drop(1).join(" ").strip)
      end

      # The wishlist read that closes every run: the governed workstreams and
      # their honest per-row state — what /fix still owes the trees.
      def wishlist_report
        Master::Convergence::Workstreams.render(root: Master::ROOT)
      rescue StandardError => e
        "wishlist0: failed - #{e.class}: #{e.message}"
      end

      # Standalone spellings of the two convergence reads TurnRouter reaches
      # through /fix --prove / --explain, and of the wishlist read. Both reads
      # walk the governed trees, so they measure from the repository root.
      def dispatch_prove(ctx: nil)
        raw = arg_for(ctx)
        render_convergence(mode: "prove", remainder: raw, raw:, root: Master::ROOT)
      end

      def dispatch_explain(ctx: nil)
        raw = arg_for(ctx)
        render_convergence(mode: "explain", remainder: raw, raw:, root: Master::ROOT)
      end

      def dispatch_wishlist(ctx: nil)
        wishlist_report
      end

      # /size sets the face's rendering mode (auto, small, large or WxH). The
      # terminal ASCII face is retired; the web face window still reads Sizing,
      # so the session's choice keeps one owner and one spelling. A refused
      # size changes nothing.
      def dispatch_size(ctx: nil)
        face_size(arg_for(ctx)) || "size0: the face renders at #{Master::CLI::Face::Sizing.mode}"
      end

      # nil accepts and applies the size; a string refuses it and changes nothing.
      def face_size(raw)
        words = raw.to_s.strip.split(/\s+/)
        words.shift if words.first == "size"
        value = words.join(" ")
        return if value.empty?

        mode = Master::CLI::Face::Sizing.parse(value)
        return "face0: size is auto, small, large or WxH" unless mode

        Master::CLI::Face::Sizing.mode = mode
        nil
      end

      # /fix — the convergence lifecycle, and the only pipeline command. It
      # observes, critiques, generates and picks between repairs, applies one,
      # validates it and observes again, until the tree converges, stops
      # improving, or hands back a state only a person can settle. `--dry-run`
      # stops after the reading; `--mode=audit` adds council critique to the
      # scanner and structural preview without entering mutation-capable lanes.
      # The run
      # ends with its wishlist: the governed workstreams and their state.
      #
      # Command-line overrides are temporary: a setting on one turn must
      # not change how the next command repairs the repository.

      FIX_MODES = %w[repair audit visual elevate all].freeze
      MODE_FLAG = /\A--mode(?:=(.*))?\z/i.freeze

      # Returns [mode, remaining arguments, error]. Supports --mode=value and
      # --mode value, rejecting unknown/conflicting declarations before any work.
      def extract_fix_mode(raw)
        tokens = raw.to_s.split(/\s+/)
        remaining = []
        mode = nil
        index = 0
        while index < tokens.length
          if tokens[index].match?(MODE_FLAG)
            value, index = fix_mode_value(tokens, index)
            error = fix_mode_error(value, mode)
            return [nil, nil, error] if error

            mode = value.downcase
          else
            remaining << tokens[index]
          end
          index += 1
        end
        [mode || "repair", remaining.join(" "), nil]
      end

      # The value of a --mode token: its --mode=value part, or the next token
      # for the split spelling, which the scan then skips.
      def fix_mode_value(tokens, index)
        value = tokens[index].match(MODE_FLAG)[1].to_s
        return [tokens[index + 1].to_s, index + 1] if value.empty?

        [value, index]
      end

      # The refusal a resolved --mode value earns, or nil when it names a mode.
      def fix_mode_error(value, mode)
        return "--mode requires one of: #{FIX_MODES.join(", ")}" if value.empty? || value.start_with?("--")

        value = value.downcase
        return "unknown /fix mode #{value.inspect}; use: #{FIX_MODES.join(", ")}" unless FIX_MODES.include?(value)
        return "conflicting --mode values" if mode && mode != value

        nil
      end

      private_class_method :fix_mode_value, :fix_mode_error

      # Mode presets are defaults, not a second dispatcher. Audit and visual
      # stop before repair; elevate/all select existing bounded work lanes.
      # Audit retains first-read, trace, non-persisting backlog/structural review,
      # scanner/structural preview, typography/map and council; it never enters
      # mutation-capable repair or persists review proposals.
      def apply_fix_mode(mode, raw:, apply:, critique:, only:, overrides:)
        effective = overrides.dup
        explicit_lane = raw.to_s.split(/\s+/).any? { |token| LANE_FLAG.match?(token) }
        case mode
        when "audit"
          apply = false
          critique = true
        when "visual"
          apply = false
          only = "style" if only.nil?
        when "elevate"
          effective[:lane] = "elevate" unless explicit_lane
        when "all"
          effective[:lane] = "all" unless explicit_lane
        end
        [apply, critique, only, effective]
      end

      def dispatch_structural_recipe(raw, deliberation:)
        tokens = raw.to_s.split(/\s+/)
        recipes = Master::Fix::StructuralRecipes.new(repo_root: Master.repo_root)
        return structural_recipe_list(recipes) if tokens == ["--list-recipes"]

        unless structural_recipe_call?(tokens)
          return "recipe0: usage: /fix --list-recipes | /fix --recipe NAME --dry-run | /fix --recipe NAME --apply"
        end

        # An unknown name is a refused request, not a blocked recipe.
        recipes.fetch(tokens[1])
        case tokens[2]
        when "--dry-run" then structural_recipe_preview(recipes, tokens[1])
        else structural_recipe_apply(recipes, tokens[1], deliberation)
        end
      rescue Master::Fix::StructuralRecipes::Invalid, KeyError, ArgumentError => error
        "recipe0: REFUSED: #{error.message}"
      rescue StandardError => error
        "recipe0: INCONCLUSIVE: #{error.class}: #{error.message}"
      end

      # A structural recipe call names one recipe exactly: --recipe NAME with a
      # --dry-run or --apply spelling, and nothing else on the line.
      def structural_recipe_call?(tokens)
        tokens.length == 3 && tokens[0] == "--recipe" && tokens[1].match?(/\A[a-z][a-z0-9_]*\z/) &&
          %w[--dry-run --apply].include?(tokens[2])
      end

      def structural_recipe_list(recipes)
        recipes.list.map { |name, description| "#{name}  #{description}" }.join("\n")
      end

      def structural_recipe_preview(recipes, name)
        result = recipes.preview(name)
        return "recipe0: BLOCKED: #{result.message}" unless result.ok?

        value = result.value!
        state = value.fetch(:already_applied) ? "already applied; no diff" : "dry-run; no files changed"
        diff = value.fetch(:diff).to_s
        suffix = diff.empty? ? "" : "\n#{diff}"
        "recipe0: #{name}, #{state}; operation=#{value.fetch(:operations).join(",")}; paths=#{value.fetch(:paths).join(", ")}#{suffix}"
      end

      def structural_recipe_apply(recipes, name, deliberation)
        result = recipes.apply(name, agent: deliberation&.agent)
        return "recipe0: BLOCKED: #{result.message}" unless result.ok?

        value = result.value!
        state = value.fetch(:state, :delivered)
        detail = state == :already_applied ? value.fetch(:message) : "committed and pushed"
        "recipe0: #{name}, #{detail}"
      end

      private_class_method :structural_recipe_call?, :structural_recipe_list,
                           :structural_recipe_preview, :structural_recipe_apply

      def dispatch_fix(scanner:, fix_loop:, deliberation:, root:, bus:, ctx: nil, swarm: nil)
        raw = lane_flag_joined(arg_for(ctx).to_s.strip)
        return convergence_read(raw, root:) if convergence_read?(raw)
        return dispatch_structural_recipe(raw, deliberation:) if raw == "--list-recipes" || raw.start_with?("--recipe")
        options = fix_dispatch_options(raw, ctx)
        return Master::Result.err("fix: #{options[:mode_error]}", category: :validation) if options[:mode_error]

        # A target naming no governed tree cannot be served by any lane, so it
        # is refused before the run picks one: the operator learns the tree list
        # instead of watching a model get chosen for work that cannot start.
        refusal = Master::CLI::Pipeline::TreeTarget.refusal(options[:target])
        return Master::Result.err("fix: #{refusal}", category: :validation) if refusal

        # A leading-slash word naming one of this CLI's own verbs ("/play") is
        # a command, not a path. It used to survive this check, announce, pick a
        # lane and model, then crash the execution trace on "scope does not
        # exist: \"/play\"" and leave tree reasoning inconclusive in the same
        # run (2026-11-17). Refused by name here, before any of that spends.
        refusal = command_target_refusal(options[:target])
        return Master::Result.err("fix: #{refusal}", category: :validation) if refusal

        fix_dispatch_run(scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, options:)
      end

      # Everything /fix parses before it may run: the mode (with its refusal),
      # the pass flags, the per-dispatch execution overrides with the mode preset
      # applied on top, and this dispatch's cancellation, activated.
      def fix_dispatch_options(raw, ctx)
        host_evidence = raw.to_s.split(/\s+/).any? { |token| token.casecmp?("--host-evidence") }
        # Keep the opt-in flag in raw so CodeWatch's safe re-exec preserves the
        # operator's request. DISPATCH_FLAG removes it from the target path.
        mode, raw, mode_error = extract_fix_mode(raw)
        return { mode_error: } if mode_error

        apply, critique, aesthetic, only, target = parse_pass_flags(raw)
        overrides = execution_overrides(raw)
        apply, critique, only, overrides = apply_fix_mode(mode, raw:, apply:, critique:, only:, overrides:)
        if host_evidence && !target.to_s.strip.casecmp?("OPENBSD")
          return { mode_error: "--host-evidence requires the exact OPENBSD target; it is never inferred for another tree" }
        end
        # /fix is write-enabled by default (operator, 2026-12-03): a bare /fix
        # repairs the checkout MASTER runs from, as a named one repairs its
        # target. --dry-run and --read-only remain the explicit previews.
        cancellation = ctx.cancellation if ctx.respond_to?(:cancellation)
        cancellation.activate! if cancellation&.respond_to?(:activate!)
        { mode:, raw:, apply:, critique:, aesthetic:, only:, target:, overrides:, cancellation:, host_evidence: }
      end

      # The run itself: ownership of the shared run budget first, then the
      # process-wide compatibility overrides, then the parsed dispatch.
      def fix_dispatch_run(scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, options:)
        writes_requested = writes_requested?(apply: options[:apply], only: options[:only])
        max_passes = writes_requested ? Master::Fix::FixLoop::ABSOLUTE_MAX_PASSES : 0

        # Acquire run ownership before touching the process-wide compatibility
        # overrides below. A rejected concurrent caller must not change the
        # active run's mode, lane, check focus or critique pin even briefly.
        Master::Fix::RunBudget.with_shared_run(root: Master::ROOT, max_passes:, bus:, target: options[:target]) do
          host_evidence = nil
          if options[:host_evidence]
            begin
              snapshot = Master::CLI::CommandRegistry.capture_openbsd_host_diagnostics(root)
              Master::CLI::CommandRegistry.record_openbsd_host_diagnostics(root:, snapshot:)
              host_evidence = snapshot.fetch(:output)
              Master::Trace::Dmesg.status(
                "host0", "vm23 read-only snapshot captured for OPENBSD /fix sha256=#{snapshot.fetch(:digest)[0, 12]}"
              )
            rescue StandardError => e
              next Master::Result.err(
                "BLOCKED: requested vm23 host evidence could not be captured and recorded; no /fix pass started (#{e.class}: #{e.message})",
                category: :infrastructure,
              )
            end
          end
          with_fix_overrides(options[:overrides]) do
            dispatch_fix_parsed(
              scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, raw: options[:raw],
              apply: options[:apply], critique: options[:critique], aesthetic: options[:aesthetic],
              only: options[:only], target: options[:target], cancellation: options[:cancellation],
              mode: options[:mode], task_intent: options[:overrides][:task_intent] || "functional_change",
              host_evidence:
            )
          end
        end
      end

      private_class_method :fix_dispatch_options, :fix_dispatch_run

      def observed_fix_target(raw)
        raw = lane_flag_joined(raw.to_s.strip)
        return if convergence_read?(raw) || raw == "--list-recipes" || raw.start_with?("--recipe")

        fix_dispatch_options(raw, nil)[:target]
      end

      # The execution overrides a single dispatch sets, and what the next
      # command inherits: set the run's mode, lane and pin, yield the run,
      # then restore — the same one-command lifetime the critique pin has.
      def with_fix_overrides(overrides)
        Master::Fix::Kernel.with_settings_lock do
          previous = fix_state_before
          begin
            ENV["MASTER_SKIP_TTS"] = "1"
            Master::Fix::AutofixGuard.mode = overrides[:autofix_mode] if overrides[:autofix_mode]
            Master::Fix::RunLedger.max_files = overrides[:max_files] if overrides[:max_files]
            apply_check_focus(overrides)
            Master::Fix::WorkLane.set!(overrides.fetch(:lane))
            Master::Fix::CritiquePin.set!(critique_pin_focus(overrides))
            Master::Io::LaneState.with_fix_lanes(Master::Io::LaneSelection.fix_lanes) { yield }
          ensure
            Master::Fix::CritiquePin.clear
            restore_fix_state(previous)
          end
        end
      end

      def apply_check_focus(overrides)
        Master::Fix::CheckFocus.blockers! if overrides[:blockers]
        Master::Fix::CheckFocus.plan! if overrides[:plan]
        Master::Fix::CheckFocus.until_checks! if overrides[:until_checks]
      end

      # The execution state a single dispatch momentarily rewrites, and the
      # restore of it: the next command must inherit what it found.
      def fix_state_before
        {
          mode: Master::Fix::AutofixGuard.explicit_mode_override,
          max_files: Master::Fix::RunLedger.max_files_override,
          blockers: Master::Fix::CheckFocus.blockers?,
          plan: Master::Fix::CheckFocus.plan?,
          until_checks: Master::Fix::CheckFocus.until_checks?,
          lane: Master::Fix::WorkLane.current,
          skip_tts: ENV["MASTER_SKIP_TTS"],
        }
      end

      def restore_fix_state(previous)
        ENV["MASTER_SKIP_TTS"] = previous[:skip_tts]
        Master::Fix::AutofixGuard.restore_mode_override(previous[:mode])
        Master::Fix::RunLedger.restore_max_files_override(previous[:max_files])
        Master::Fix::CheckFocus.restore_blockers(previous[:blockers])
        Master::Fix::CheckFocus.restore_plan(previous[:plan])
        Master::Fix::CheckFocus.restore_until_checks(previous[:until_checks])
        Master::Fix::WorkLane.restore(previous[:lane])
      end

      # The last run on this target named the files its red checks pointed at; they come first again.
      def resume_from_residual(target)
        left = Master::CLI::Pipeline::Residual.read(File.basename(target.to_s))
        return unless left

        Master::Fix::CheckFocus.note(left["named"])
        Master::Trace::Dmesg.status("fix0", "resuming: last run #{left["scorecard"].to_s[0, 120]}")
      end

      # A trace refuses bytes that changed while it read them. In a checkout other writers share,
      # one of their saves landing mid-read refused the whole run; a trace that failed only on such
      # drift is read again, up to TRACE_ATTEMPTS times; drift that persists is reported, not refused.
      TRACE_ATTEMPTS = 3
      TRACE_DRIFT = /changed during preflight|content differs during|file inventory changed during preflight/
      TRACE_PAUSE = Float(ENV.fetch("MASTER_FIX_TRACE_PAUSE", "2"))

      def steady_trace(scope:, dependencies:, cancellation: nil)
        (1..TRACE_ATTEMPTS).each do |attempt|
          trace = execution_trace(scope:, dependencies:)
          return trace if cancellation&.cancelled?
          return trace if trace.clean? || attempt == TRACE_ATTEMPTS || !trace.failures.all?(TRACE_DRIFT)

          Master::Trace::Dmesg.status("trace0", "#{trace.failures.size} file(s) changed while read; " \
                                                "reading again, attempt #{attempt + 1} of #{TRACE_ATTEMPTS}")
          sleep TRACE_PAUSE
        end
      end

      # Every failure the trace reports is a file that changed while it was being read.
      def trace_drift_only?(trace)
        !trace.clean? && trace.failures.any? && trace.failures.all?(TRACE_DRIFT)
      end

      # The Err that ends the run, or nil. Drift alone continues: the pass re-reads every file
      # it repairs, and its transaction refuses to overwrite a concurrent edit, so another
      # writer's saves are no reason to end the run before it observed one finding.
      def trace_refusal(trace)
        Master::Trace::Dmesg.status("trace0", trace.summary)
        return if trace.clean?

        if trace_drift_only?(trace)
          Master::Trace::Dmesg.status("trace0", "#{trace.failures.size} file(s) kept changing in preflight; continuing")
          return
        end

        message = "fix: execution trace failed - #{trace.failures.first(12).join(" | ")}"
        Master::Trace::Dmesg.status("trace0", message)
        Master::Result.err(message, category: :validation)
      end

      def execution_trace(scope:, dependencies:)
        Master::Fix::ExecutionTrace.new(root: Master.repo_root, scope:, dependencies:).run
      rescue SyntaxError, StandardError => e
        Master::Fix::ExecutionTrace::Result.new(
          ok: false, files: 0, bytes: 0, ruby_files: 0, phases: {},
          failures: ["execution trace uncaught: #{e.class}: #{e.message}"]
        )
      end

      # The first step of every /fix: lay out the tree and let the model say what it would
      # reshape, before any Law scans. Inconclusive is reported and the run goes on.
      def first_read(deliberation:, bus:, targets:, persist: true, cancellation: nil, host_evidence: nil)
        # An absent/inconclusive current read must not fall back to hints from an older run.
        results = Array(targets).to_h { |target| [target.to_s, []] }
        return results if ENV["MASTER_FIX_TREE"] == "0"
        unless deliberation
          Master::Trace::Dmesg.status("tree0", "no model lane, first read skipped")
          return results
        end

        reasoning = Master::Fix::TreeReasoning.new(agent: deliberation.agent, root: Master.repo_root, bus:)
        targets.each do |tree_target|
          return results if cancellation&.cancelled?

          external_evidence = if host_evidence && File.basename(File.expand_path(tree_target.to_s)) == "OPENBSD"
                                host_evidence
                              end
          result = reasoning.call(target: tree_target, persist:, external_evidence:)
          Master::Trace::Dmesg.status("tree0", result.summary) unless result.answered?
          results[tree_target.to_s] = result.proposals.map(&:to_h) if result.answered?
        end
        results
      end

      # Read-only weekly review hook. The registry projection already owns the
      # items and their state; this hook reports that projection without asking
      # a model to mutate, close or duplicate the work.
      def weekly_owner_registry_review(deliberation: nil, bus: nil, cancellation: nil,
                                repo_root: Master.repo_root, kernel: nil, now: Time.now, record: true)
        return :cancelled if cancellation&.cancelled?

        require_relative "../../agent/agent_cli"
        require_relative "../../agent/status_view"
        view = Master::Agent::StatusView.view
        counts = view.fetch(:counts)
        total = counts.values.sum
        Master::Trace::Dmesg.status(
          "work0", "registry review: #{total} item(s); " \
                    "#{counts.fetch("actionable-now", 0)} actionable, " \
                    "#{counts.fetch("needs-proof", 0)} need proof, " \
                    "#{counts.fetch("needs-operator", 0)} need operator; read-only"
        )
        :reviewed
      rescue StandardError => error
        Master::Trace::Dmesg.status("work0", "INCONCLUSIVE: registry review unavailable (#{error.class})")
        :inconclusive
      end

      # The second read, after the trace: the whole target reviewed with fresh eyes against the Laws.
      # Inconclusive is reported and the run goes on.
      def structural_review(deliberation:, bus:, targets:, persist: true, first_read_results: {}, cancellation: nil)
        return if ENV["MASTER_FIX_STRUCTURAL_REVIEW"] == "0"
        return Master::Trace::Dmesg.status("look0", "no model lane, structural review skipped") unless deliberation

        review = Master::Fix::StructuralReview.new(agent: deliberation.agent, root: Master.repo_root, bus:)
        targets.each do |review_target|
          return if cancellation&.cancelled?

          result = review.call(
            target: review_target,
            persist:,
            first_read_proposals: first_read_results.fetch(review_target.to_s, nil),
          )
          Master::Trace::Dmesg.status("look0", result.summary) unless result.answered?
        end
      end

      # The consolidated repo sweep is measurement-only. Attach its bounded,
      # per-tree probe receipts to audit mode, never to a write run. A successful
      # subprocess is recorded as exit=0; it is not a Law PASS.
      def run_audit_probes(targets:, cancellation: nil)
        require File.join(Master::REPO_ROOT, "MASTER", "tools", "sweep")

        repo_root = File.expand_path(Master::REPO_ROOT)
        trees = resolve_audit_probe_trees(targets, repo_root)
        return ["audit instruments: INCONCLUSIVE - target did not resolve to a governed tree"] if trees.empty?

        results = execute_audit_probe_sweeps(trees, cancellation)
        lines = audit_probe_report_lines(trees, results, cancellation)
        lines.each { |line| Master::Trace::Dmesg.status("audit0", line) }
        lines
      rescue StandardError => error
        Master::Trace::Dmesg.status("audit0", "instrument sweep INCONCLUSIVE: #{error.class}: #{error.message}")
        ["audit instruments: INCONCLUSIVE - #{error.class}: #{error.message}"]
      end

      def resolve_audit_probe_trees(targets, repo_root)
        Array(targets).flat_map do |target|
          expanded = File.expand_path(target.to_s, repo_root)
          next ::Operator::Sweep::TREES if expanded == repo_root

          tree = ::Operator::Sweep::TREES.find do |name|
            base = File.join(repo_root, name)
            expanded == base || expanded.start_with?("#{base}#{File::SEPARATOR}")
          end
          tree ? [tree] : []
        end.uniq
      end

      def execute_audit_probe_sweeps(trees, cancellation)
        results = []
        unit_index = 0
        trees.each do |tree|
          if cancellation&.cancelled?
            Master::Trace::Dmesg.status("audit0", "instrument sweep cancelled before #{tree}")
            break
          end

          batch = ::Operator::Sweep.sweep(
            tree, unit_index, detailed: true, stop: -> { cancellation&.cancelled? }
          )
          unit_index += batch.size
          results.concat(batch)
        end
        results
      end

      def audit_probe_report_lines(trees, results, cancellation)
        executed = results.count(&:executed)
        failed = results.count { |result| result.executed && !result.process_success }
        not_run = results.count { |result| !result.executed }
        lines = [
          "audit instruments: trees=#{trees.join(",")} executed=#{executed} process_failures=#{failed} not_run=#{not_run}",
          "audit instruments: exit=0 means the probe process completed; read each instrument summary for findings, not as a global Law PASS",
        ]
        results.each { |result| lines.concat(audit_probe_result_lines(result)) }
        lines << "audit instruments: INCONCLUSIVE - cancellation stopped the remaining probes" if cancellation&.cancelled?
        lines
      end

      def audit_probe_result_lines(result)
        execution = if !result.executed
                      "NOT_RUN"
                    elsif result.process_success
                      "exit=0"
                    else
                      "exit!=0"
                    end
        summary = clean_audit_probe_text(result.summary, 280)
        lines = ["audit instrument: #{result.tree}/#{result.unit} #{execution}; #{summary}"]
        return lines if result.process_success

        result.evidence.each do |detail|
          lines << "audit instrument evidence: #{result.tree}/#{result.unit}: #{clean_audit_probe_text(detail, 220)}"
        end
        lines
      end

      def clean_audit_probe_text(value, limit)
        value.to_s.gsub(/[\x00-\x1f\x7f]/, " ").gsub(/\s+/, " ").strip[0, limit]
      end

      def dispatch_fix_parsed(scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, raw:,
                              apply:, critique:, aesthetic:, only:, target:, cancellation: nil,
                              mode: "repair", task_intent: "functional_change", host_evidence: nil)
        writes_requested = writes_requested?(apply:, only:)
        max_passes = writes_requested ? Master::Fix::FixLoop::ABSOLUTE_MAX_PASSES : 0
        Master::Fix::RunBudget.with_shared_run(root: Master::ROOT, max_passes:, bus:, target:) do
          run_fix_in_shared_scope(
            scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, raw:, apply:, critique:,
            aesthetic:, only:, target:, cancellation:, mode:, task_intent:, writes_requested:, host_evidence:
          )
        end
      end

      def run_fix_in_shared_scope(scanner:, fix_loop:, deliberation:, root:, bus:, swarm:, raw:,
                                  apply:, critique:, aesthetic:, only:, target:, cancellation:,
                                  mode:, task_intent:, writes_requested:, host_evidence: nil)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        announce_fix_scope(raw:, mode:, target:, writes_requested:)

        targets = fix_targets(target, root:)
        ::Operator::CheckChain.clear_verified_fix_snapshots! if writes_requested
        Master::Trace::Dmesg.status("fix0", "target queue: #{targets.join(", ")}") if targets.size > 1
        lane_refusal = Master::Fix::WorkLane.refusal(target)
        return Master::Result.err("fix: #{lane_refusal}", category: :validation) if lane_refusal

        Master::Fix::RunBudget.current&.phase!("lane preflight", target:)
        lexical = Master::Fix::LanePreflight.deterministic_observation?(mode:, writes_requested:, critique:, only:)
        preflight = fix_lane_preflight(lexical ? nil : deliberation, cancellation)
        return preflight if preflight

        run_fix_report(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, raw:, targets:,
                       cancellation:, writes_requested:, apply:, critique:, aesthetic:, only:,
                       mode:, task_intent:, trace_scope: execution_trace_scopes(target), host_evidence:)
      end

      # The lane gate after the target is accepted: the lane summary, the model
      # lane's preflight, and the cancellation that may land during it.
      def fix_lane_preflight(deliberation, cancellation)
        Master::Trace::Dmesg.status("fix0", Master::Fix::WorkLane.summary)
        refusal = Master::Fix::LanePreflight.check(agent: deliberation.agent) if deliberation
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        refusal
      end

      # The voice-wrapped run report. A run that stopped for newer code continues
      # on it, in this process: reexec! replaces this process, so the report
      # leaves through the dmesg report facade here or the operator never sees it.
      def run_fix_report(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, raw:, targets:,
                         cancellation:, writes_requested:, apply:, critique:, aesthetic:, only:,
                         mode:, task_intent:, trace_scope:, host_evidence: nil)
        rendered = render_fix_with_voice(
          scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, raw:, targets:, cancellation:,
          writes_requested:, apply:, critique:, aesthetic:, only:, mode:, task_intent:, trace_scope:,
          host_evidence:
        )
        return rendered unless Master::Fix::CodeWatch.requested?

        Master::Trace::Dmesg::Report.print("/fix", rendered)
        Master::Fix::CodeWatch.reexec!(root, "/fix #{raw}")
        rendered
      end

      private_class_method :fix_lane_preflight, :run_fix_report

      def announce_fix_scope(raw:, mode:, target:, writes_requested:)
        display_target = display_fix_target(target)
        execution = writes_requested ? "write" : "read-only"
        boundary = writes_requested ? "current-checkout" : "no-write-or-publish"
        with_dmesg_verbosity(raw) do
          Master::Trace::Dmesg.status(
            "fix0", "command_mode=#{mode} execution=#{execution} target=#{display_target} boundary=#{boundary}"
          )
          focus = Master::Fix::CritiquePin.focus
          Master::Trace::Dmesg.status(
            "fix0", "#{focus} pin: council argues its focus only, instruments keep their findings"
          ) if focus
        end
      end

      def render_fix_with_voice(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, raw:, targets:,
                                cancellation:, writes_requested:, apply:, critique:, aesthetic:, only:, mode:,
                                task_intent:, trace_scope:, host_evidence: nil)
        Master::Trace::Dmesg.with_log_voice do
          with_dmesg_verbosity(raw) do
            render_fix_workflow(
              scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, targets:, cancellation:,
              writes_requested:, apply:, critique:, aesthetic:, only:, mode:, task_intent:, trace_scope:,
              host_evidence:
            )
          end
        end
      end

      # The run's ordered review/repair phases live outside the presentation
      # wrappers. This keeps the control path shallow without changing its
      # cancellation, refusal, verification, or final-delivery boundaries.
      def render_fix_workflow(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, targets:, cancellation:,
                              writes_requested:, apply:, critique:, aesthetic:, only:, mode:, task_intent:,
                              trace_scope:, host_evidence: nil)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        unless mode == "audit" && only
          phase_refusal = run_fix_review_phases(scanner:, fix_loop:, deliberation:, bus:, targets:,
                                                cancellation:, writes_requested:, trace_scope:, host_evidence:)
          return phase_refusal if phase_refusal
        end

        results, audit_lines = run_fix_target_passes(
          scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, targets:, cancellation:,
          writes_requested:, apply:, critique:, aesthetic:, only:, mode:, task_intent:
        )
        failure = results.find { |result| result.is_a?(Master::Result::Err) }
        return failure if failure

        delivery = publish_fix_delivery(fix_loop, targets, cancellation) if writes_requested
        return delivery if delivery

        rendered_run = [results.join("\n"), audit_lines.join("\n")]
                       .reject { |part| part.to_s.strip.empty? }.join("\n")
        return rendered_run if mode == "audit" && only

        # The run ends with its record: the governed wishlist, an honest state
        # per workstream — what /fix still owes the trees. Wishlist failure is
        # tail evidence, never a failed repair.
        [rendered_run, wishlist_report].reject { |part| part.to_s.strip.empty? }.join("\n")
      end

      # The reading phases before any repair: the model's first read, the weekly
      # backlog review, the steady execution trace and the fresh-eyes structural
      # review. Returns the result that ends the run, or nil when they all passed.
      def run_fix_review_phases(scanner:, fix_loop:, deliberation:, bus:, targets:, cancellation:,
                                writes_requested:, trace_scope:, host_evidence: nil)
        Master::Fix::RunBudget.current&.phase!("first read")
        first_read_results = first_read(
          deliberation:, bus:, targets:, persist: writes_requested, cancellation:, host_evidence:
        )
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        Master::Fix::RunBudget.current&.phase!("registry review")
        weekly_owner_registry_review(deliberation:, bus:, cancellation:, repo_root: Master.repo_root, record: writes_requested)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        Master::Fix::RunBudget.current&.phase!("execution trace")
        trace_refusal = run_fix_steady_trace(scanner:, fix_loop:, deliberation:, bus:, cancellation:, trace_scope:)
        return trace_refusal if trace_refusal

        Master::Fix::RunBudget.current&.phase!("structural review")
        structural_review(deliberation:, bus:, targets:, persist: writes_requested,
                          first_read_results:, cancellation:)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?
        nil
      end

      # The pre-repair execution trace, unless deep tracing is switched off.
      # Returns the refusal that ends the run, or nil when the trace is clean;
      # drift alone is retried and reported, not refused.
      def run_fix_steady_trace(scanner:, fix_loop:, deliberation:, bus:, cancellation:, trace_scope:)
        return if ENV["MASTER_FIX_DEEP_TRACE"] == "0"

        trace = steady_trace(
          scope: trace_scope, dependencies: { scanner:, fix_loop:, deliberation:, bus: }, cancellation:,
        )
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        trace_refusal(trace)
      end

      # One pass per target tree, then the audit-mode instrument sweep; returns
      # [results, audit_lines]. The pass recomputes writes_requested from the
      # flags, the way the workflow always did.
      def run_fix_target_passes(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, targets:,
                                cancellation:, writes_requested:, apply:, critique:, aesthetic:, only:,
                                mode:, task_intent:)
        writes_requested = writes_requested?(apply:, only:)
        effective_critique = critique.nil? ? writes_requested && council_default : critique
        results = targets.map do |fix_target|
          next cancelled_fix_result(cancellation) if cancellation&.cancelled?

          run_fix_target(
            scanner:, fix_loop:, root:, deliberation:, bus:, swarm:,
            target: fix_target, writes_requested:, effective_critique:, critique:, aesthetic:, only:,
            cancellation:, task_intent:, source_critique: mode == "audit"
          )
        end
        audit_lines = mode == "audit" && only.nil? ? run_audit_probes(targets:, cancellation:) : []
        [results, audit_lines]
      end

      # A write run publishes its pending work and persists the verified check
      # baselines; a delivery failure here ends the run DELIVERY_FAILED.
      def publish_fix_delivery(fix_loop, targets, cancellation)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        begin
          fix_loop.publish_pending!
        rescue StandardError => e
          message = "final publish failed after verification (#{e.class})"
          Master::Trace::Dmesg.status("deliver0", "DELIVERY_FAILED: #{message}")
          return Master::Result.err("DELIVERY_FAILED: #{message}", category: :delivery_failed)
        end
        ::Operator::CheckChain.persist_verified_baselines!(targets)
        nil
      end

      private_class_method :run_fix_review_phases, :run_fix_steady_trace, :run_fix_target_passes,
                           :publish_fix_delivery

      def run_fix_target(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:,
                         writes_requested:, effective_critique:, critique:, aesthetic:, only:, cancellation: nil,
                         task_intent: "functional_change", source_critique: false)
        check_label = ::Operator::CheckChain.baseline_scope_key(target)
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        Master::Fix::CheckFocus.reset!
        resume_from_residual(target)
        Master::Fix::RunBudget.current&.phase!("regression baseline", target:)
        visual_repair, baseline, refusal = visual_repair_baseline(target:, check_label:, writes_requested:)
        return refusal if refusal
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?

        Master::Fix::RunBudget.current&.phase!("target pass", target:)
        value = run_fix_target_pass(
          scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:, writes_requested:,
          effective_critique:, aesthetic:, only:, cancellation:, task_intent:, source_critique:
        )
        return cancelled_fix_result(cancellation) if cancellation&.cancelled?
        return value if !writes_requested || visual_repair
        return incomplete_fix_pipeline(value) if incomplete_fix_pipeline?(value)

        Master::Fix::RunBudget.current&.phase!("final regression proof", target:)
        verify_fix_target_delivery(
          value:, scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:, baseline:,
          check_label:, critique:, aesthetic:, only:, cancellation:, task_intent:
        )
      end

      # VisualLane captures and re-captures the same rendered surfaces around
      # each retained repair. Running the generic source/release ladder first
      # delays that evidence and cannot establish a layout baseline. Limit this
      # shortcut to the explicitly selected Rails visual lane; standard and
      # code repair retain their ordinary regression baseline and delivery gate.
      def visual_repair?(target:, writes_requested:)
        writes_requested && Master::Fix::WorkLane.visual? && Master::Fix::WorkLane.rendered_target?(target)
      end

      def visual_repair_baseline(target:, check_label:, writes_requested:)
        unless visual_repair?(target:, writes_requested:)
          baseline, refusal = capture_fix_target_baseline(target:, check_label:, writes_requested:)
          return [false, baseline, refusal]
        end

        message = "scope #{check_label}: rendered lane owns before/after proof"
        Master::Trace::Dmesg.status("visual0", "#{message}; generic ladder skipped")
        [true, nil, nil]
      end

      def capture_fix_target_baseline(target:, check_label:, writes_requested:)
        return [nil, nil] unless writes_requested || Master::Fix::CheckFocus.plan?

        Master::Trace::Dmesg.status("check0", "scope #{check_label}: capturing read-only pre-repair baseline")
        baseline = ::Operator::CheckChain.baseline(target:)
        Master::Fix::CheckFocus.note(baseline.except("lexical").values.flatten)
        next_step = writes_requested ? "starting write-enabled /fix pass" : "planning, nothing is written"
        Master::Trace::Dmesg.status("check0", "scope #{check_label}: baseline ready; #{next_step}")
        [baseline, nil]
      rescue ::Operator::CheckChain::BaselineMutation => error
        Master::Trace::Dmesg.status("check0", "scope #{check_label}: pre-repair baseline blocked; no repair started")
        [nil, Master::Result.err("pre-repair proof blocked: #{error.message}", category: :validation)]
      rescue ::Operator::CheckChain::InvalidVerificationScope => error
        Master::Trace::Dmesg.status("check0", "scope #{check_label}: invalid verification scope; no repair started")
        [nil, Master::Result.err("verification scope invalid: #{error.message}", category: :validation)]
      end

      def run_fix_target_pass(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:,
                              writes_requested:, effective_critique:, aesthetic:, only:, cancellation:, task_intent:,
                              source_critique: false)
        run_pass({ scanner:, fix_loop:, root:, deliberation:, bus:, swarm: },
          task_intent:, target:, apply: writes_requested, critique: effective_critique,
          aesthetic:, only:, cancellation:, source_critique:)
      end

      def verify_fix_target_delivery(value:, scanner:, fix_loop:, root:, deliberation:, bus:, swarm:,
                                     target:, baseline:, check_label:, critique:, aesthetic:, only:,
                                     cancellation:, task_intent:)
        state = verify_fix_target_until_stable(
          value:, scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:, baseline:,
          critique:, aesthetic:, only:, cancellation:, task_intent:
        )
        return state[:terminal] if state.key?(:terminal)

        failure = fix_target_verification_failure(
          target:, check_label:, status: state[:status], changed: state[:changed], rounds: state[:rounds]
        )
        return failure if failure

        Master::Trace::Dmesg.status("check0", "scope #{check_label}: delivery verified")
        state[:value]
      end

      def verify_fix_target_until_stable(value:, scanner:, fix_loop:, root:, deliberation:, bus:, swarm:,
                                         target:, baseline:, critique:, aesthetic:, only:, cancellation:,
                                         task_intent:)
        rounds = 0
        status = 0
        changed = []
        loop do
          return { terminal: cancelled_fix_result(cancellation) } if cancellation&.cancelled?

          status, changed = ::Operator::CheckChain.verify_fix(target:, baseline:)
          rounds += 1
          break if status == 0 && changed.empty?
          break if changed.empty? || rounds >= MAX_FIX_CHECK_ROUNDS

          value, terminal = rerun_fix_target_after_check_change(
            scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:, critique:, aesthetic:,
            only:, cancellation:, task_intent:, changed:
          )
          return { terminal: } if terminal
        end
        { value:, status:, changed:, rounds: }
      end

      def rerun_fix_target_after_check_change(scanner:, fix_loop:, root:, deliberation:, bus:, swarm:,
                                              target:, critique:, aesthetic:, only:, cancellation:,
                                              task_intent:, changed:)
        Master::Trace::Dmesg.status("check0", "verification changed #{changed.size} file(s), re-entering /fix")
        value = run_fix_target_pass(
          scanner:, fix_loop:, root:, deliberation:, bus:, swarm:, target:,
          writes_requested: true, effective_critique: critique.nil? ? council_default : critique,
          aesthetic:, only: "fix", cancellation:, task_intent:
        )
        return [nil, cancelled_fix_result(cancellation)] if cancellation&.cancelled?
        return [nil, incomplete_fix_pipeline(value)] if incomplete_fix_pipeline?(value)

        [value, nil]
      end

      def fix_target_verification_failure(target:, check_label:, status:, changed:, rounds:)
        if status != 0
          message = "check verification did not pass (status #{status})"
          Master::Trace::Dmesg.status("check0", "scope #{check_label}: #{message}")
          return Master::Result.err(message, category: :validation)
        end
        return unless rounds >= MAX_FIX_CHECK_ROUNDS && changed.any?

        message = "check verification reached #{MAX_FIX_CHECK_ROUNDS} rounds without a stable tree"
        Master::Trace::Dmesg.status("check0", "#{target}: #{message}")
        Master::Result.err(message, category: :validation)
      end

      # The report footer, at the start of a line. A patch in the same report can quote these words, and
      # a quoted one is not the pipeline failing.
      FOOTER_INCOMPLETE = /\Areview\d+:\s*incomplete\b/i
      FOOTER_OPEN_FINDINGS = /\Areview\d+:\s*complete with open findings\b/i
      FOOTER_CAUSE = /\Areview\d+:\s*cause,/i

      # run_pass returns a rendered report for compatibility. Do not allow its
      # textual failure state to fall through into check success and publication.
      def incomplete_fix_pipeline?(value)
        value.to_s.lines.any? { |line| line.match?(FOOTER_INCOMPLETE) || line.match?(FOOTER_OPEN_FINDINGS) }
      end

      def incomplete_fix_pipeline(value)
        lines = value.to_s.lines
        detail = lines.find { |line| line.match?(FOOTER_INCOMPLETE) || line.match?(FOOTER_OPEN_FINDINGS) }.to_s.strip
        cause = footer_cause(lines)
        head = detail.empty? ? "" : ": #{detail}"
        tail = cause.empty? ? "" : "; cause #{cause}"
        message = "fix pipeline incomplete#{head}#{tail}"
        Master::Trace::Dmesg.status("fix0", message[0, 200])
        Master::Result.err(message, category: :validation)
      end

      def cancelled_fix_result(cancellation)
        reason = cancellation.respond_to?(:reason) ? cancellation.reason : nil
        detail = reason.to_s.strip
        message = detail.empty? ? "CANCELLED: /fix stopped at a safe stage boundary" :
          "CANCELLED: /fix stopped at a safe stage boundary (#{detail})"
        Master::Result.err(message, category: :cancelled)
      end

      # The first `review0: cause, <stage>: <reason>` footer line, as `<stage>: <reason>`.
      def footer_cause(lines)
        found = lines.find { |line| line.match?(FOOTER_CAUSE) }.to_s.strip
        found.sub(/\Areview\d+:\s*cause,\s*/i, "")
      end

      # The repair loop owns the default council; a separate critique is opt-in.
      def council_default = Master::Review::PassClock.standalone_critique_requested?

      def execution_trace_scopes(target)
        raw = target.to_s.strip
        return if raw.empty?
        return Master::CLI::Pipeline::TreeTarget.names(raw) if Master::CLI::Pipeline::TreeTarget.list?(raw)

        raw.split(/\s+/).map { |token| token.sub(%r{\A\.\./(?=[A-Z]+(?:/|\z))}, "") }
      end

      # The leading-slash spellings /fix refuses: a word that is one of this
      # CLI's own verbs, optionally with its argument words. A real absolute
      # path has more than one segment and never matches; an unknown /word
      # keeps the execution trace's own scope refusal.
      def command_target_refusal(target)
        raw = target.to_s.strip
        first = raw.split(/\s+/).first.to_s
        return unless first.match?(%r{\A/[A-Za-z][\w-]*\z})
        return unless Master::CLI::CommandRegistry.slash_commands.include?(first)

        "#{first} is a command of this CLI, not a /fix target - a target is one path " \
          "inside a governed tree or a list of governed trees (a command's implementation " \
          "lives in MASTER/lib/cli or the MASTER/lib module it dispatches to)"
      end

      def fix_targets(target, root:)
        raw = target.to_s.strip
        # A list of governed trees is a queue of real directories; anything else
        # is one path, spaces and all. A list naming an ungoverned word is not a
        # queue and not a path either, so it is refused by name rather than
        # handed on as a directory called "OPENBSD STUDIO BIZ".
        return [target] unless Master::CLI::Pipeline::TreeTarget.list?(raw)

        # The session root is the directory bin/master started in; a start inside any tree
        # (RAILS/brgen, MASTER/lib) still names the trees of this checkout.
        repo_root = File.expand_path(root)
        repo_root = Master::REPO_ROOT if repo_root.start_with?("#{Master::REPO_ROOT}/")
        Master::CLI::Pipeline::TreeTarget.names(raw).uniq.map { |tree| File.join(repo_root, tree) }
      end

      # `bin/master /fix MASTER RAILS OPENBSD STUDIO` names every tree of the
      # checkout needs code, semantic and rendered proof together. The elevate
      # lane deliberately skips browser and screenshot evidence, which made a
      # whole-checkout /fix claim broad improvement while leaving its web
      # surfaces unmeasured. An explicit --lane still wins.
      def multi_tree_run?(raw)
        Master::CLI::Pipeline::TreeTarget.list?(raw)
      end

      # The target word as the lane question reads it: the first non-flag token,
      # before the resolver expands aliases and paths. A rendering tree spelled
      # bare ("RAILS", "RAILS/brgen") earns the standard lane; a path this text
      # cannot name the tree of stays on the code default, because a rendered
      # check run against apps nobody booted only lies INCONCLUSIVE.
      def first_target_word(raw)
        raw.to_s.split(/\s+/).reject { |token| token.start_with?("--") }.first.to_s
      end

      def run_pass(deps, task_intent: "functional_change", **call_args)
        pass = Master::CLI::Pipeline::Pass.new(**deps, task_intent:).call(**call_args)
        rendered = pass.render
        if call_args[:source_critique] && call_args[:only] && pass.failed_stages.include?("critique")
          return Master::Result.err(rendered, category: :inconclusive)
        end

        rendered
      end

      # /fix may select a read-only stage with --only. Apply permission never
      # turns critique/map into a write path; only the fix stage can mutate.
      def fix_stage_selected?(only)
        return true if only.nil?

        Array(only.to_s.split(",")).map(&:strip).any? { |stage| %w[fix converge].include?(stage.downcase) }
      end

      # A named /fix is the repair command. Read-only operation is explicit so
      # an operator does not pay an entire inspection pass and receive no repair.
      def writes_requested?(apply:, only:)
        apply == true && fix_stage_selected?(only)
      end

      # `--only critique` and `--only map` select read-only review stages.
      # /fix is the only pipeline command. Legacy spellings rewrite to it:
      # /scan is a repair preview, while /review and /critique select audit mode.
      # Every spelling a flag answers to, and the flag it sets. A table rather
      # than a `case`, because the spellings are data: `--no-autofix` is
      # bin/check --ladder's, and while it was missing it fell through to the path,
      # resolved nowhere, and the scan quietly ran over MASTER instead.
      DMESG_FLAGS = {
        "--quiet" => "quiet", "quiet" => "quiet",
        "--normal" => "normal", "normal" => "normal",
        "--verbose" => "verbose", "verbose" => "verbose",
        "--trace" => "trace", "trace" => "trace"
      }.freeze

      PASS_FLAGS = {
        "--dry-run" => [:apply, false], "--read-only" => [:apply, false],
        "preview" => [:apply, false], "dry" => [:apply, false],
        "--plan" => [:apply, false],
        "--no-autofix" => [:apply, false], "no-autofix" => [:apply, false],
        "--apply" => [:apply, true],
        "--no-critique" => [:critique, false], "no-critique" => [:critique, false],
        "--critique" => [:critique, true], "critique" => [:critique, true],
        "--no-aesthetic" => [:aesthetic, false], "no-aesthetic" => [:aesthetic, false]
      }.freeze

      # A bare `--only` captures nothing and leaves the stage unset, which is what
      # the split spelling did before it was joined.
      ONLY_FLAG = /\A--only(?:=(.+))?\z/i

      # off, dry or on: what the deterministic autofix stage may do (Fix::AutofixGuard).
      AUTOFIX_FLAG = /\A--autofix=(off|dry|on)\z/i

      # How many files the model phase takes, easiest first (Fix::RunLedger.max_files).
      MAX_FILES_FLAG = /\A--max-files=(\d+)\z/i

      # Repair only the files a red check names, without semantic reads (Fix::CheckFocus).
      BLOCKERS_FLAG = /\A--blockers\z/i
      HOST_EVIDENCE_FLAG = /\A--host-evidence\z/i

      # The critique pins: /simplify and /security are the /fix spellings whose
      # council argues one focus only (TurnRouter::FIX_PIN_SLASH). They are
      # per-dispatch overrides, never part of the target: leaving them out of
      # DISPATCH_FLAG made the tree scope "--simplify" and the execution trace
      # refused the run before a single instrument ran.
      SIMPLIFY_FLAG = /\A--simplify\z/i
      SECURITY_FLAG = /\A--security\z/i

      # code, visual or all: which half of /fix runs (Fix::WorkLane).
      # Any word: WorkLane.parse names the lanes and refuses an unknown one, so
      # --lane=elevate is honoured and a typo stops the run instead of quietly
      # running the code lane.
      LANE_FLAG = /\A--lane=([a-z]+)\z/i

      # "--lane all" as two words reads as "--lane=all". Split, the flag matched
      # nothing and "all" became part of the target, so the run took the code lane.
      def lane_flag_joined(raw) = raw.to_s.gsub(/(?<!\S)--lane\s+([a-z]+)/i, '--lane=\1')

      # Flags read per dispatch (execution_overrides), never part of the target.
      TASK_INTENT_FLAG = /\A--intent=(\S+)\z/i
      DISPATCH_FLAG = Regexp.union(
        AUTOFIX_FLAG, MAX_FILES_FLAG, BLOCKERS_FLAG, HOST_EVIDENCE_FLAG, LANE_FLAG, TASK_INTENT_FLAG,
        SIMPLIFY_FLAG, SECURITY_FLAG, /\A--until-checks\z/i, /\A--read-only\z/i
      )

      # Status messages are one-line operator evidence. Do not let a path label
      # inject terminal controls or forged log lines into the dmesg stream.
      def display_fix_target(target)
        display = target.to_s.gsub(/[\x00-\x1f\x7f]/, " ").gsub(/\s+/, " ").strip
        display = "MASTER" if display.empty? || display == "." || display.casecmp?("master")
        display = "all trees" if %w[all everything].any? { |name| display.casecmp?(name) }
        display[0, 80]
      end

      def execution_overrides(raw)
        raw = lane_flag_joined(raw)
        tokens = raw.to_s.split(/\s+/).map(&:downcase)
        lane = tokens.filter_map { |token| token[LANE_FLAG, 1] }.last ||
               (multi_tree_run?(raw) ? "all" : Master::Fix::WorkLane.default_lane(first_target_word(raw)).to_s)
        {
          autofix_mode: nil, max_files: nil, blockers: false, lane:,
          plan: tokens.include?("--plan"), until_checks: tokens.include?("--until-checks"),
          simplify: tokens.include?("--simplify"), security: tokens.include?("--security"),
          task_intent: nil,
        }.merge(flag_overrides(raw.to_s))
      end

      # One pin at a time: two focus flags in one run is the first flag's
      # command line losing, so the pin resolves to whichever focus was
      # spelled, simplify winning on a tie.
      def critique_pin_focus(overrides)
        return :simplify if overrides[:simplify]

        :security if overrides[:security]
      end

      # The flags whose value lives in the token: autofix mode, file budget,
      # blockers and the pinned task intent.
      def flag_override(token)
        match = AUTOFIX_FLAG.match(token)
        return [:autofix_mode, match[1]] if match

        match = MAX_FILES_FLAG.match(token)
        return [:max_files, match[1]] if match

        return [:blockers, true] if BLOCKERS_FLAG.match?(token)

        match = TASK_INTENT_FLAG.match(token)
        [:task_intent, match[1]] if match
      end

      def flag_overrides(raw)
        raw.split(/\s+/).each_with_object({}) do |token, overrides|
          pair = flag_override(token)
          overrides[pair[0]] = pair[1] if pair
        end
      end

      def parse_pass_flags(raw)
        flags = { apply: true, critique: nil, aesthetic: true, only: nil }
        explicit_read_only = false
        path_bits = []
        joined_only(raw.split(/\s+/)).each do |token|
          case token.downcase
          when *PASS_FLAGS.keys
            flag = PASS_FLAGS.fetch(token.downcase)
            flags[flag.first] = flag.last
            explicit_read_only ||= flag.first == :apply && flag.last == false
          when *DMESG_FLAGS.keys, DISPATCH_FLAG
            # Per-dispatch and dmesg flags do not become target path tokens.
            next
          when ONLY_FLAG
            flags[:only] = ONLY_FLAG.match(token.downcase)[1]
          else
            path_bits << token
          end
        end
        # A read-only request is a safety constraint, not an order-sensitive toggle.
        # A later compatibility --apply cannot undo --dry-run, --read-only, --plan or --no-autofix.
        flags[:apply] = false if explicit_read_only
        flags.values_at(:apply, :critique, :aesthetic, :only) + [path_bits.join(" ")]
      end

      # `--only scan` and `--only=scan` are one flag with its value in two places.
      # Joining the split form here keeps that out of the loop, which otherwise
      # needs a carried flag and a branch that reads as a third kind of token.
      def joined_only(tokens)
        tokens.each_with_object([]) do |token, out|
          split_value = out.last&.casecmp?("--only") && !token.start_with?("--")
          split_value ? out[-1] = "--only=#{token}" : out << token
        end
      end

      def with_dmesg_verbosity(raw, default: nil)
        level = raw.to_s.split(/\s+/).filter_map { |token| DMESG_FLAGS[token.downcase] }.last
        level ||= default
        return yield unless level

        Master::Trace::Dmesg.with_verbosity(level) { yield }
      end

      def snapshot_artifact(abs_path)
        raise ArgumentError, "not found: #{abs_path}" unless File.exist?(abs_path)
        raise ArgumentError, "snapshot target is a symlink: #{abs_path}" if File.symlink?(abs_path)
        return snapshot_text(abs_path) if File.file?(abs_path)

        files = snapshot_files(abs_path)
        files.map do |f|
          "--- #{f.sub(abs_path + "/", "")} ---\n#{snapshot_text(f)}"
        end.join("\n\n")
      end

      def snapshot_text(path)
        text = File.binread(path).force_encoding(Encoding::UTF_8)
        raise ArgumentError, "snapshot requires valid UTF-8 text: #{path}" unless text.valid_encoding? && !text.include?("\0")

        text
      end

      def snapshot_files(abs_path)
        pending = [abs_path]
        files = []
        until pending.empty?
          scan_snapshot_dir(pending.shift, pending, files)
        end
        files
      end

      # Scope excludes dependency, generated and symlinked entries, not
      # eligible source files that happen to exceed a size or count limit.
      def scan_snapshot_dir(current, pending, files)
        Dir.children(current).sort.each do |entry|
          path = File.join(current, entry)
          next if SNAPSHOT_SKIP_SEGMENTS.include?(entry) || File.symlink?(path)

          add_snapshot_entry(path, pending, files)
        end
      end

      def add_snapshot_entry(path, pending, files)
        return pending << path if File.directory?(path)

        files << path if snapshot_file?(path)
      end

      def snapshot_file?(path)
        File.file?(path) && SNAPSHOT_EXTENSIONS.include?(File.extname(path))
      end
    end
  end
end
