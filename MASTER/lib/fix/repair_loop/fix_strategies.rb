# frozen_string_literal: true

require "tempfile"
require "ripper"
require_relative "../../io/exec"
require_relative "../best_of_n"
require_relative "../unified_diff"
require_relative "candidate_threads"

module Master
  module Fix
    class RepairLoop
      module FixStrategies
        include CandidateThreads
        CandidateProposal = Data.define(:source, :author_models)

        ARCHITECTURE_PLAN_GUIDANCE = <<~TEXT.strip
          Before answering, perform a depth check:
          - enumerate the module hierarchy, data flow, side effects, implicit invariants, and edge cases
          - list direct callers, callees, and related files
          - state the design pattern being used or violated
          - audit assumptions about input types, object state, concurrency, and failure modes
          - run an inversion test: if this plan is wrong, what breaks, where, and when?

          Produce a short architecture plan only:
          1. Identify the smallest missing abstraction or boundary.
          2. List the changes in order.
          3. Name the risks and tests to preserve.
        TEXT

        private

        def reflexion_verify(violation, proposed_src)
          Thread.current[:reflexion_reason] = nil
          path = violation[:file]
          return unverified(path, what: "source disappeared", error: IOError.new("missing source")) unless File.file?(path)

          original_src = begin
            File.read(path, encoding: "UTF-8")
          rescue StandardError => e
            Master::Ground::Swallow.log(e, context: "RepairLoop.reflexion_source_read", rule: @law.id)
            return unverified(path, what: "the verifier could not read the source", error: e)
          end
          prompt = reflexion_prompt(violation, original_src, proposed_src)
          prompt += "\nActively seek a concrete counterexample: changed authorization, stale state, invalid inputs, partial failure or an affected caller. Do not approve merely because the cited finding disappears."
          # The verdict reads a diff and answers SAFE or UNSAFE; a cheaper model
          # (MASTER_FIX_VERIFIER_MODEL) can give it, and Opus keeps the repairs.
          pin = ENV.fetch("MASTER_FIX_VERIFIER_MODEL", "")
          Thread.current[:master_llm_answer_model] = nil
          response = Master::Review::LLMDispatcher::ModelPin.with(pin) { ask_once_agent(prompt, image: @visual_image).to_s.strip }
          # A reply that is neither verdict (a tool call, a ramble) is asked for again, once, with the
          # reason it was refused. Only SAFE still approves, so a second non-verdict is still a refusal.
          unless reflexion_verdict?(response)
            retry_prompt = "#{prompt}\nYour last reply was not a verdict. Judge only the supplied evidence; if context is incomplete, answer UNSAFE with the missing evidence. Do not call tools. Reply with exactly one line: SAFE, or UNSAFE: <reason>."
            response = Master::Review::LLMDispatcher::ModelPin.with(pin) { ask_once_agent(retry_prompt, image: @visual_image).to_s.strip }
          end
          if response == "SAFE" && (alternate = independent_review_model(Thread.current[:master_llm_answer_model]))
            Thread.current[:master_llm_answer_model] = nil
            response = ask_once_agent(prompt + "\nIndependently challenge the change; return SAFE or UNSAFE: reason.", model: alternate, image: @visual_image).to_s.strip
            actual = Thread.current[:master_llm_answer_model].to_s
            if actual != alternate.to_s
              return unverified(path, what: "independent review not confirmed", error: IOError.new("alternate model identity unavailable or changed"))
            end
          end
          handle_reflexion_response(response, path, proposed_src)
        rescue StandardError => e
          # A check that could not run approves nothing, as a broken quorum
          # approves nothing: the fix is refused and says why.
          Master::Ground::Swallow.log(e, context: "RepairLoop.reflexion_verify", rule: @law.id)
          unverified(path, what: "the verifier could not run", error: e)
        end

        # Prefer a different actual model, not a different persona on the
        # same model. A single available model remains a single-model review.
        # Only a lane that is alive and allowed can review: a refused or dead pick
        # fails over to another model, the identity check then fails, and every
        # patch is refused (2026-11-30: 13 rejections under the /fix lane allowlist).
        def independent_review_model(first)
          return if first.to_s.empty? || @visual_image || !@agent.respond_to?(:candidate_models)
          return unless ENV.fetch("MASTER_FIX_VERIFIER_MODEL", "").empty?

          review_candidates.find { |model| model != first.to_s && Master::Io::LaneSelection.alive?(model) }
        end

        def review_candidates
          authors = Array(Thread.current[:master_fix_candidate_author_models]).map(&:to_s)
          Array(@agent.candidate_models(task_type: :review)).map(&:to_s).reject do |model|
            model.empty? || authors.include?(model)
          end
        end

        # A verifier that could not judge says why: the refusal names the exception, not "UNSAFE".
        def unverified(path, what:, error:)
          reason = "#{what}: #{error.class}: #{error.message[0, 160]}"
          Thread.current[:reflexion_reason] = reason
          @bus&.publish("repair_loop:reflexion_rejected", rule: @law.id, file: path, reason:)
          nil
        end

        # The verifier judges the change, so it is shown the change. It used to
        # see the first 600 characters of each version: a fix at line 113 of
        # bin/doctor was invisible, both excerpts matched, and the verifier
        # rightly called the fix byte-identical and refused it. Every repair
        # below a file's first screen died the same way.
        #
        # A repair may take one of a group's findings and leave the rest for a later pass; the
        # verifier refused those as "fixes none of the cited lines". And it cannot read files, so
        # a changed signature was refused as unverifiable: the callers ride along instead.
        def reflexion_prompt(violation, original_src, proposed_src)
          <<~PROMPT
            Verify this proposed code fix is correct. Reply ONLY with "SAFE" or "UNSAFE: <reason>".
            Judge correctness, not completeness: a change that resolves some of the findings, keeps
            behaviour and introduces no defect is SAFE; the rest are left for a later pass.

            VIOLATION: #{violation[:law]} line #{violation[:line]} - #{violation[:message]}
            #{scale_snap_rule(violation, for_verifier: true)}
            The proposed change as a unified diff (a truncation marker means the evidence is incomplete; do not approve it):
            ```diff
            #{change_under_review(original_src, proposed_src)}
            ```
            #{signature_callers(original_src, proposed_src)}
          PROMPT
        end

        # Laws whose finding is a value off a declared scale. The operator decided on 2026-10-27
        # that /fix may snap such a value to the nearest scale token: the small visible change
        # brings the element into line with the rest of the page. Every snap was refused as
        # "alters rendering" before, so none of these findings could ever be repaired.
        SCALE_LAWS = %w[EIGHT_PX_RHYTHM LINE_HEIGHT_ON_SCALE WHITESPACE_RHYTHM].freeze

        def scale_snap_rule(violation, for_verifier: false)
          return "" unless violation[:law].to_s.split("+").intersect?(SCALE_LAWS)

          for_verifier ? SCALE_SNAP_FOR_VERIFIER : SCALE_SNAP_FOR_REPAIR
        end

        SCALE_SNAP_FOR_VERIFIER = "A scale finding is repaired by snapping the value to the nearest token on its " \
                                  "declared scale (a var(--...) the stylesheets define), and the visible change " \
                                  "that brings is intended: do not refuse it for altering rendering. Refuse a raw " \
                                  "literal, a token that is not the nearest step, or a change to anything else.\n"

        SCALE_SNAP_FOR_REPAIR = "Repair a scale finding by replacing the value with the nearest token on its " \
                                "declared scale, a var(--...) the stylesheets define (for line-height, " \
                                "var(--leading-*)); never another raw number.\n"

        CALLER_LINES = 30

        # Bounded lexical caller hints, not a complete dispatch graph.
        def signature_callers(original_src, proposed_src)
          names = changed_signatures(original_src, proposed_src)
          return "" if names.empty?

          sites = names.flat_map { |name| call_sites(name) }.uniq.sort
          listing = sites.empty? ? "(no lexical matches; dynamic calls remain unresolved)" : sites.first(CALLER_LINES).join("\n")
          omitted = sites.size - CALLER_LINES
          listing += "\n... #{omitted} additional lexical matches omitted" if omitted.positive?
          "Lexical caller hints for changed or removed methods #{names.join(", ")}; dynamic dispatch and ownership are not resolved:\n```\n#{listing}\n```"
        end

        DEF_LINE = /^\s*def\s+(?:self\.)?([a-z_]\w*[?!=]?)(.*)$/

        def changed_signatures(original_src, proposed_src)
          before, after = [original_src, proposed_src].map { |src| method_signatures(src) }
          before.select { |name, signatures| after[name] != signatures }.keys
        end

        # Ripper supplies complete parameter trees, including multiline defaults,
        # keyword arguments and singleton definitions. Keep duplicate names rather
        # than letting a later definition silently overwrite an earlier one.
        def method_signatures(src)
          tree = Ripper.sexp(src)
          return src.scan(DEF_LINE).group_by(&:first).transform_values { |rows| rows.map(&:last) } unless tree

          signatures = Hash.new { |hash, name| hash[name] = [] }
          visit = lambda do |node, owners|
            return unless node.is_a?(Array)

            case node.first
            when :class, :module, :sclass
              owners = owners + [[node.first, signature_shape(node[1])]]
            when :def
              signatures[node[1][1]] << [owners, :instance, signature_shape(node[2])]
            when :defs
              signatures[node[3][1]] << [owners, :singleton, signature_shape(node[1]), signature_shape(node[4])]
            end
            node.each { |child| visit.call(child, owners) if child.is_a?(Array) }
          end
          visit.call(tree, [])
          signatures
        end

        def signature_shape(node)
          return node unless node.is_a?(Array)
          return node.first(2) if node.first.to_s.start_with?("@")

          node.map { |child| signature_shape(child) }
        end

        def call_sites(name)
          root, status = Master::Io::Exec.capture2e("git", "-C", @root, "rev-parse", "--show-toplevel", timeout: 10)
          raise IOError, "caller search repository unavailable" unless status&.success?

          out, err, status = Master::Io::Exec.capture3("git", "-C", root.strip, "grep", "-n", "-F", "-I",
                                                      "-e", name, "--", "*.rb", "*.rake", timeout: 30)
          return [] if status.is_a?(Process::Status) && status.exitstatus == 1 && out.empty? && err.empty?
          raise IOError, "caller search failed for #{name}" unless status&.success? && err.empty?

          token = /(?<!\w)#{Regexp.escape(name)}(?![\w!?=])/
          declaration = /\A\s*def\s+(?:self\.)?#{Regexp.escape(name)}(?![\w!?=])/
          out.dup.force_encoding(Encoding::UTF_8).scrub.lines.map(&:strip).select do |line|
            source = line.split(":", 3).last.to_s
            source.match?(token) && !source.match?(declaration)
          end
        end

        REVIEW_DIFF_LINES = 400

        def change_under_review(original_src, proposed_src)
          return "(no change: the proposal is identical to the original)" if original_src == proposed_src

          # The same diff the per-fix checks read, with context for a reader; it comes back as
          # scrubbed UTF-8, since a non-ASCII line in git's BINARY bytes made the prompt raise.
          out = UnifiedDiff.between(original_src, proposed_src, context: 5)
          raise "git could not diff the proposal against the original" unless out

          lines = out.lines.drop_while { |line| !line.start_with?("@@") }
          raise IOError, "proposal has no reviewable diff hunks" if lines.empty?
          raise IOError, "proposal exceeds complete review diff budget (#{lines.size}/#{REVIEW_DIFF_LINES} lines)" if lines.size > REVIEW_DIFF_LINES

          lines.join
        end

        # Only SAFE approves. A reply that was neither word, a refusal, a rambling
        # paragraph, an empty string, approved the fix before.
        def reflexion_verdict?(response) = response.to_s.match?(/\A(?:SAFE|UNSAFE(?:: [^\n]+)?)\z/)

        def handle_reflexion_response(response, path, proposed_src)
          unless response == "SAFE"
            # The log and the retry note must not call a non-answer an UNSAFE verdict.
            reason = reflexion_verdict?(response) ? response[0, 160] : "no verdict from the reviewer (it replied: #{response[0, 100]})"
            Thread.current[:reflexion_reason] = reason
            @bus&.publish("repair_loop:reflexion_rejected", rule: @law.id, file: path, reason:)
            return
          end
          @bus&.publish("repair_loop:reflexion_approved", rule: @law.id, file: path)
          proposed_src
        end

        def council_fix(violation)
          path = violation[:file]
          return unless File.file?(path)

          src = File.read(path, encoding: "UTF-8")
          candidate_fix(
            violation:, src:, path:, style: :council,
            event: "repair_loop:council_error"
          )
        end

        def request_fix(violation)
          path = violation[:file]
          return unless File.exist?(path)
          src = File.read(path, encoding: "UTF-8")
          if src.lines.count > 200
            architect_then_fix(violation:, src:, path:)
          else
            src.bytesize > PatchApplier::DIFF_THRESHOLD ? diff_fix(violation:, src:, path:) : genetic_fix(violation:, src:, path:)
          end
        end

        def diff_fix(violation:, src:, path:)
          count = UserSimulation.candidate_count
          rows = candidate_threads(count, violation:, event: "repair_loop:fix_error") do |index|
            prompt = candidate_prompt(
              violation:, src:, path:, style: :diff, index:,
              suffix: "Return one unified diff for this candidate only. Do not combine it with any other candidate."
            )
            response = ask_agent(prompt, image: @visual_image).to_s
            author_model = Thread.current[:master_llm_answer_model]
            next if response.strip == "UNCHANGED"

            applied = PatchApplier.apply(src, response)
            if applied.is_a?(PatchApplier::Success)
              @bus&.publish(
                "repair_loop:candidate_proposed",
                law: @law.id, file: path, candidate: index + 1,
                approach: UserSimulation.approach(index + RunLedger.retry_attempt * UserSimulation.candidate_count).fetch(:name), format: :diff
              )
              candidate_proposal(applied.source, author_model)
            else
              @bus&.publish(
                "repair_loop:candidate_rejected",
                law: @law.id, file: path, candidate: index + 1,
                reason: "invalid diff: #{applied.reason.to_s[0, 140]}"
              )
              nil
            end
          end
          candidates = rows.compact

          selected = best_candidate(candidates, path, original: src, violation:)
          return selected if selected

          candidate_fix(
            violation:, src:, path:, style: :file,
            suffix: "The independent diff candidates were unusable or rejected by verification. Propose a fresh, materially different corrected-file candidate; do not repeat or merge the rejected diffs.",
            event: "repair_loop:fix_error"
          )
        end

        def genetic_fix(violation:, src:, path:)
          candidate_fix(
            violation:, src:, path:, style: :file,
            event: "repair_loop:fix_error"
          )
        end

        def architect_then_fix(violation:, src:, path:)
          strong_model = routing_model_ids[:strong]
          fast_model = routing_model_ids[:fast]
          plan = architecture_plan(violation:, src:, path:, model: strong_model)
          suffix = if plan.to_s.strip.empty?
                     "Architecture planning produced no usable plan. Still generate distinct, bounded repair alternatives from the verified source and user-simulation oracles."
                   else
                     "Architecture plan from a separate planning pass:\n#{plan}"
                   end
          candidate_fix(
            violation:, src:, path:, style: :file, suffix:,
            model: fast_model, event: "repair_loop:fix_error"
          )
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "RepairLoop.architect_then_fix", rule: @law.id)
          candidate_fix(
            violation:, src:, path:, style: :file,
            suffix: "Architecture planning failed safely (#{e.class}). Propose materially different bounded alternatives without assuming a plan succeeded.",
            event: "repair_loop:fix_error"
          )
        end

        def fix_attempt(violation, attempts: MAX_FIX_RETRIES, event:)
          Attempt.new(
            agent: @agent,
            attempts:,
            wait: ->(attempt, context) { wait_before_retry(attempt, **context) },
            extractor: ->(response, ext) { extract_code(response, ext) },
            on_error: ->(error) { handle_fix_exception(error, violation, event:) },
          )
        end

        def wait_before_retry(attempt, rule:, file:, mode:)
          return unless attempt.positive?

          delay = RATE_LIMIT_SLEEP * attempt
          @bus&.publish("repair_loop:retry_wait", rule:, file:, mode:, attempt:, delay:)
          deadline = Time.now + delay
          while (remaining = deadline - Time.now).positive?
            sleep [remaining, RETRY_WAIT_SLICE].min
            Thread.pass
          end
        end

        def best_candidate(candidates, path, original: nil, violation: nil)
          Thread.current[:master_fix_candidate_author_models] = []
          proposals = normalize_candidate_proposals(candidates)
          return if proposals.empty?

          proposal_authors = proposals.to_h { |row| [row.source, row.author_models] }
          candidates = proposals.map(&:source)
          original ||= File.read(path, encoding: "UTF-8")
          unless File.file?(path) && File.read(path, encoding: "UTF-8") == original
            @bus&.publish(
              "repair_loop:candidate_simulation_blocked",
              law: @law.id, file: path, reason: "target changed since candidate generation",
            )
            return
          end

          candidates = BestOfN.distinct_changes(candidates.reject { |source| source == original }) do |source|
            BestOfN.change_signature(original, source)
          end
          @bus&.publish("repair_loop:candidate_diversity", BestOfN.diversity_receipt(
            requested: UserSimulation.candidate_count, generated: proposals.size, distinct: candidates.size
          ))
          baseline = rescan_candidate(original, path)
          viable = Array(candidates).map(&:to_s).reject(&:empty?).uniq.filter_map do |candidate|
            count = rescan_candidate(candidate, path)
            next if candidate == original || count > baseline

            { source: candidate, findings: count, diff_bytes: UnifiedDiff.between(original, candidate, context: 0).to_s.bytesize, author_models: proposal_authors.fetch(candidate, []) }
          end
          return if viable.empty?

          viable.sort_by! { |row| [row.fetch(:findings), row.fetch(:diff_bytes)] }
          budget = candidate_council_budget(path)
          refine = lambda do |row, critique|
            next if @file_deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) >= @file_deadline

            request = candidate_prompt(violation:, src: original, path:, style: :file, index: 0,
              suffix: "Council critique (advisory):\n#{critique}\nSelected change:\n#{BestOfN.change_signature(original, row.fetch(:source)).join("\n")}\nReturn one improved complete source, preserving all contracts.")
            Thread.current[:master_llm_answer_model] = nil
            source = extract_code(ask_agent(request, image: @visual_image).to_s, File.extname(path).downcase)
            author = Thread.current[:master_llm_answer_model]
            next if source.to_s.strip.empty? || source == original
            signature = BestOfN.change_signature(original, source)
            next if viable.any? { |item| BestOfN.change_signature(original, item[:source]) == signature }

            count = rescan_candidate(source, path)
            next if count > baseline

            { source:, findings: count, diff_bytes: UnifiedDiff.between(original, source, context: 0).to_s.bytesize,
              author_models: (Array(row[:author_models]) + [author]).compact.uniq }
          end
          viable = BestOfN.council_order(viable, agent: @agent, domain: :general, artifact: path, bus: @bus, budget:, refine:) do |row|
            BestOfN.change_signature(original, row.fetch(:source)).join("\n")
          end
          viable = BestOfN.distinct_changes(viable) { |row| BestOfN.change_signature(original, row[:source]) }.first(BestOfN::MAX_N + BestOfN::SYNTHESIS_ROUNDS)
          return if viable.empty?

          simulation = user_simulation
          simulations = simulation.evaluate_candidates(
            path:, original:, candidates: viable.map { |row| row.fetch(:source) },
            writer: ->(target, content) { write_atomic(target, content) },
            deadline: @file_deadline
          )

          ranked = viable.each_with_index.filter_map do |row, index|
            proof = simulations[index] || { status: :unavailable, reason: "candidate has no simulation result", test_paths: [] }
            status = proof.fetch(:status).to_sym
            # A mapped test that could not provide a verdict cannot qualify a
            # candidate. Missing coverage is a separate source-only fallback,
            # always reported as unverified rather than passed.
            source_only = status == :unavailable && Array(proof[:test_paths]).empty? &&
              proof[:reason] == "no focused test path exists for this surface"
            measured = %i[pass improved no_regression].include?(status) && Array(proof[:test_paths]).any?
            unless source_only || measured
              @bus&.publish(
                "repair_loop:candidate_rejected",
                law: @law.id, file: path, candidate: index + 1,
                reason: "candidate simulation #{status}: #{proof[:reason] || proof[:regressions].to_a.first || "focused proof did not clear"}"
              )
              next
            end

            [
              [UserSimulation.rank(status), row.fetch(:findings), row.fetch(:diff_bytes)],
              row.fetch(:source),
              proof,
              row.fetch(:author_models),
            ]
          end
          selected = ranked.min_by(&:first)
          unless selected
            @bus&.publish(
              "repair_loop:candidate_selection_blocked",
              law: @law.id, file: path, candidates: viable.size,
              reason: "every candidate introduced a test regression or focused verification was blocked"
            )
            return
          end

          Thread.current[:master_fix_candidate_author_models] = Array(selected[3]).map(&:to_s).reject(&:empty?).uniq.freeze
          proof = selected[2]
          proof_status = proof.fetch(:status).to_sym
          selection_event = proof_status == :unavailable ?
            "repair_loop:candidate_selected_unverified" : "repair_loop:candidate_selected"
          @bus&.publish(
            selection_event,
            law: @law.id, file: path, candidates: viable.size,
            status: proof_status, tests: proof.fetch(:test_paths),
            reason: proof_status == :unavailable ? proof[:reason] : nil,
            remaining_findings: selected[0][1], diff_bytes: selected[0][2],
            regressions: proof.fetch(:regressions).length,
            improvements: proof.fetch(:improvements).length
          )
          selected[1]
        rescue UserSimulation::RestoreFailure
          raise
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "RepairLoop.best_candidate", rule: @law.id)
          nil
        end

        # The file deadline is monotonic. Reserve time for focused and final proof.
        def candidate_council_budget(path)
          return 120 unless @file_deadline

          test_count = user_simulation.test_paths_for(path).length
          remaining = @file_deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
          reserve = UserSimulation::POST_SIMULATION_RESERVE_S + 2 * test_count * UserSimulation::MIN_TEST_TIMEOUT_S
          [(remaining - reserve) / 3, 120].min.clamp(0, 120)
        end

        def rescan_candidate(candidate, path)
          Tempfile.open(["rl_score", File.extname(path)]) do |f|
            f.write(candidate); f.flush
            result = Master::Result.wrap(@scanner.scan(f.path, laws: [@law]))
            raise "candidate rescan failed: #{result.message}" unless result.ok?

            result.value!.size
          end
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "RepairLoop.rescan_candidate", rule: @law.id)
          raise
        end

        def user_simulation
          @user_simulation ||= UserSimulation.new(root: @root, bus: @bus)
        end

        def candidate_prompt(violation:, src:, path:, style:, index:, suffix: nil)
          approach = UserSimulation.approach(index + RunLedger.retry_attempt * UserSimulation.candidate_count)
          [
            build_prompt_for(violation:, src:, path:, style:),
            "Independent candidate #{index + 1}/#{UserSimulation.candidate_count}: #{approach.fetch(:name)}. Return only this candidate, not a comparison or a combined patch.",
            approach.fetch(:instruction),
            user_simulation.scenario_context(path:),
            suffix,
          ].compact.reject { |part| part.to_s.strip.empty? }.join("\n\n")
        end

        def propose_candidates(violation:, src:, path:, style:, suffix: nil, event: "repair_loop:fix_error", model: nil)
          count = UserSimulation.candidate_count
          ext = File.extname(path).downcase
          rows = candidate_threads(count, violation:, event:) do |index|
            prompt = candidate_prompt(violation:, src:, path:, style:, index:, suffix:)
            # Capture the model that returned the source, not the configured route head.
            # Agent records the actual fallback lane in the current candidate thread.
            candidate = if model
                          response = ask_once_agent(prompt, model:, image: @visual_image).to_s
                          author_model = Thread.current[:master_llm_answer_model]
                          extract_code(response, ext)
                        else
                          codes = fix_attempt(violation, attempts: 1, event:).codes(
                            prompt:, ext:, source: src,
                            wait_context: { rule: @law.id, file: path, mode: "candidate-#{index + 1}" },
                            image: @visual_image
                          )
                          author_model = Thread.current[:master_llm_answer_model]
                          Array(codes).first
                        end
            next if candidate.to_s.strip.empty? || candidate.strip == src.strip

            @bus&.publish(
              "repair_loop:candidate_proposed",
              law: @law.id, file: path, candidate: index + 1,
              approach: UserSimulation.approach(index + RunLedger.retry_attempt * UserSimulation.candidate_count).fetch(:name), format: style
            )
            candidate_proposal(candidate, author_model)
          end
          rows.compact
        end

        def candidate_proposal(source, author_model = nil)
          authors = Array(author_model).map(&:to_s).reject(&:empty?).uniq.freeze
          CandidateProposal.new(source.to_s, authors)
        end

        def normalize_candidate_proposals(candidates)
          Array(candidates).filter_map do |candidate|
            source = candidate.respond_to?(:source) ? candidate.source.to_s : candidate.to_s
            next if source.strip.empty?

            authors = candidate.respond_to?(:author_models) ? Array(candidate.author_models) : []
            candidate_proposal(source, authors)
          end.group_by(&:source).map do |source, rows|
            candidate_proposal(source, rows.flat_map(&:author_models))
          end
        end
        def candidate_fix(violation:, src:, path:, style:, suffix: nil, event: "repair_loop:fix_error", model: nil)
          candidates = propose_candidates(violation:, src:, path:, style:, suffix:, event:, model:)
          best_candidate(candidates, path, original: src, violation:)
        end

        def whole_file_fallback(violation:, src:, path:, reason:)
          @bus&.publish("repair_loop:edit_format_fallback", rule: @law.id, file: path, reason: reason.to_s[0, 160])
          prompt = candidate_prompt(
            violation:, src:, path:, style: :file, index: 0,
            suffix: "A previous diff could not be applied (#{reason}). Return a corrected whole-file candidate, not a diff, and keep the change within the finding."
          )
          model = routing_model_ids[:fast]
          raw = model ? ask_once_agent(prompt, model:, image: @visual_image).to_s : ask_once_agent(prompt, image: @visual_image).to_s
          # The reply, not the file: a fenced block, a sentence around it, or
          # UNCHANGED would otherwise be written over the source.
          extract_code(raw, File.extname(path).downcase)
        end

        def architecture_plan(violation:, src:, path:, model:)
          prompt = architecture_plan_prompt(violation, src, path)
          raw = model ? ask_once_agent(prompt, model:, image: @visual_image) : ask_once_agent(prompt, image: @visual_image)
          raw.to_s
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "RepairLoop.architecture_plan", rule: @law.id)
          ""
        end

        def architecture_plan_prompt(violation, src, path)
          <<~PROMPT
          You are planning a safe refactor for a Ruby file.

          File: #{path}
          Rule: #{violation[:law]}
          Violation: line #{violation[:line]} - #{violation[:message]}

          #{ARCHITECTURE_PLAN_GUIDANCE}

          Source:
          ```ruby
          #{src}
          ```
        PROMPT
        end

        def ask_agent(prompt, image: nil)
          image ? @agent.ask(prompt, image:) : @agent.ask(prompt)
        end

        def ask_once_agent(prompt, image: nil, **options)
          return @agent.ask_once(prompt, **options) unless image

          @agent.ask_once(prompt, **options, image:)
        end

        def routing_model_ids
          @routing_model_ids ||= begin
            {
              strong: routed_fix_model(:file_write, fallback: :architecture),
              fast: routed_fix_model(:code_generation, fallback: :detect_lexical),
            }
          rescue StandardError => e
            Master::Ground::Swallow.log(e, context: "RepairLoop.routing_model_ids", event_bus: @bus)
            { strong: nil, fast: nil }
          end
        end

        # Repair stages use the live router, not the first YAML entry in a tier.
        # This preserves an explicit MASTER_MODEL pin while allowing Grok, GLM,
        # Claude, Gemini, Ollama and other configured lanes to participate through
        # the same availability, health, quota and failover machinery.
        def routed_fix_model(operation, fallback:)
          return unless @agent.respond_to?(:model_for)

          @agent.model_for(operation:)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "RepairLoop.routed_fix_model", operation:)
          return @agent.model_for(operation: fallback) if @agent.respond_to?(:model_for)

          nil
        end
      end
    end
  end
end
