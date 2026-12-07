# frozen_string_literal: true

require "json"
require "digest"
require_relative "council"

module Master
  # The loop: ask the model, perform each proposed tool call, record a
  # receipt for it, repeat until the model answers without a call.
  class Agent
    DEFAULT_MAX_STEPS = 40
    FIX_MAX_STEPS = 80
    REPEATED_FAILURE_LIMIT = 3
    LAW_LOOKUP = Tools.spec("law", "Retrieve one complete governing law from the current canonical snapshot. Read-only.", [:id], id: "Exact UPPER_SNAKE law ID from the index").freeze
    COUNCIL = Tools.spec("council", "Generate 12 distinct proposals, reciprocal critique and candidate ballots. Read-only; the lead selects a qualified candidate or requests another council.", [:task], task: "Complete scoped problem, constraints, source evidence and alternatives to consider").freeze
    VISUAL_CANDIDATES = Tools.spec("visual_candidates", "Render and compare 10–50 distinct complete scoped alternatives against the unchanged control. Read-only; apply only a recommended candidate through normal repair tools.", %i[page alternatives], page: "Scoped static HTML entry or MASTER/web/index.html", alternatives: "JSON array of objects mapping admitted source paths to complete replacement text").freeze
    APPLY_VISUAL_CANDIDATE = Tools.spec("apply_visual_candidate", "Apply the exact selected implementation from a completed visual_candidates receipt using normal scoped writes. Refuses stale or superseded selections.", [:receipt], receipt: "visual_candidates receipt ID").freeze
    SPECIALISTS = ["software architect", "design and accessibility critic", "reliability and domain critic"].freeze

    attr_reader :ledger

    def initialize(provider:, tools:, ledger:, constitution: nil, log: Log,
                   full_prompt: false, max_steps: DEFAULT_MAX_STEPS, read_only: false, council: nil, perception: nil, indexed_prompt: false)
      @provider = provider
      @council = council || SPECIALISTS.to_h { |role| [role, provider] }
      raise ArgumentError, "council roles must match specialist roles" unless @council.keys.sort == SPECIALISTS.sort
      @tools = tools
      @perception = perception
      @ledger = ledger
      @fixed_constitution = constitution
      @constitution = constitution
      @log = log
      @full_prompt = full_prompt
      @indexed_prompt = indexed_prompt
      @read_only = read_only
      @max_steps = max_steps
      @history = []
    end

    def run(task, scope:, visual_scope: [])
      first_receipt = begin_turn(visual_scope)
      review_requested = nil
      failures = Hash.new(0)
      @history << { role: :user, text: task }
      @max_steps.times do
        reply = next_reply
        unless reply[:calls].empty?
          stalled = perform_batch(reply[:calls], failures)
          return stalled if stalled
          next
        end

        evidence = @ledger.since(first_receipt)
        requested = request_integration_review(reply, evidence, review_requested, first_receipt)
        if requested
          review_requested = requested
          next
        end
        return Verdict.judge(reply[:text], @ledger.since(first_receipt), scope: scope)
      end
      Result.new(status: "INCONCLUSIVE", reason: "stopped at the #{@max_steps}-step limit without a final status", reply: "")
    rescue Provider::Error => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    ensure
      record_law_coverage(scope, first_receipt) if @indexed_prompt && first_receipt
    end

    private

    def begin_turn(visual_scope)
      @visual_scope = visual_scope
      @constitution = @fixed_constitution || Constitution.load
      @log.out("law", "constitution #{@constitution.version} sha #{@constitution.digest}")
      @law_delivery_boundary = @ledger.receipts.size
    end

    def record_law_coverage(scope, first)
      events = @ledger.since(first).receipts
      returned = events.take(@law_delivery_boundary - first)
      coverage = @constitution.indexed_coverage(retrieved: events, returned: returned)
      output = JSON.generate(coverage)
      @ledger.record(tool: "law_coverage", target: scope, ok: true, output: output,
                     before: @constitution.snapshot_digest, after: Digest::SHA256.hexdigest(output))
      @log.out("law", "retrieved #{coverage.fetch(:retrieved_ids).size}; returned #{coverage.fetch(:returned_ids).size}; applicability unproved")
    end

    def next_reply
      system = @indexed_prompt ? @constitution.indexed_prompt : @constitution.system_prompt(full: @full_prompt)
      reply = provider_reply(@provider, system: system,
                             history: @history, tools: available_tools)
      @law_delivery_boundary = @ledger.receipts.size if @indexed_prompt
      @history << { role: :assistant, text: reply[:text], calls: reply[:calls] }
      reply
    end

    # Recover at the provider boundary, not around writes or the evidence journal.
    def provider_reply(provider, **request)
      provider.chat(**request)
    rescue Provider::Error => error
      @ledger.record(tool: "provider_error", target: provider.label, ok: false, output: error.message)
      raise
    rescue StandardError => error
      diagnostic = [error.class.name, *Array(error.backtrace)].join("\n")
      @ledger.record(tool: "provider_error", target: provider.label, ok: false, output: diagnostic)
      raise Provider::Error, "#{provider.label}: internal provider error (#{error.class})"
    end

    def request_integration_review(reply, evidence, requested, first_receipt)
      last = evidence.writes.last
      return unless last && Verdict.claimed_status(reply[:text]) == "PASS" && Verdict.evidence_gaps(reply[:text]).empty?

      @ledger.record_integration_review(evidence.latest_writes, reply[:text]) if evidence.unread_changes.empty?
      return if @ledger.since(first_receipt).integration_gap.nil?
      return if requested == last.id

      @history << { role: :user, text: review_prompt(evidence) }
      last.id
    end

    def review_prompt(evidence)
      changes = evidence.writes.map { |r| "#{r.target}: #{r.output}" }.join("\n")
      "#{@constitution.integration_review}\nObserved writes (size signals only):\n#{changes}\n" \
        "Review the final work against the original task and surrounding code. Fix remaining issues; " \
        "otherwise include one concrete integration: line naming the owner, subtraction or justified growth, " \
        "and give the final status. This is your contextual review, not independent proof."
    end

    def available_tools
      return [] if @read_only

      tools = Tools::SPECS + [COUNCIL]
      tools << LAW_LOOKUP if @indexed_prompt
      tools += [VISUAL_CANDIDATES, APPLY_VISUAL_CANDIDATE] if @perception && @perception.candidate_scope?(@visual_scope)
      tools
    end

    # Each role has its own history and configured model. Labels identify
    # configured endpoints, not proof of independent weights or rendered evidence.
    def deliberate(args)
      task = args.fetch("task")
      proposals = council_proposals(task)
      candidates = Council.candidates(proposals)
      rounds = council_critiques(task, candidates)
      models = @council.transform_values(&:label)
      qualified = Council.shortlist(candidates, rounds.last)
      result = JSON.generate(model: @provider.label, specialists: models, distinct_models: models.values.uniq.size,
                             proposals: proposals, candidates: candidates, critiques: rounds,
                             qualified: qualified, acceptance: "candidate review only; verify the implemented repair")
      @ledger.record(tool: "council", target: @provider.label, ok: true, output: result)
      result
    rescue KeyError, JSON::ParserError, Provider::Error => e
      @ledger.record(tool: "council", target: @provider.label, ok: false)
      "error: council incomplete: #{e.message}"
    end

    def council_proposals(task)
      proposals = SPECIALISTS.to_h do |role|
        text = council_reply(role, "#{task}\nCompare deletion, direct correction, reuse and changed boundaries as applicable. Return exactly four materially distinct repair proposals as a JSON array of strings.")
        ideas = Council.parse_json(text)
        unless ideas.is_a?(Array) && ideas.size == 4 && ideas.all? { |idea| idea.is_a?(String) && !idea.strip.empty? }
          raise Provider::Error, "#{role} did not return four proposals"
        end
        [role, ideas]
      end
      ideas = proposals.values.flatten
      raise Provider::Error, "council did not return 12 distinct proposals" unless ideas.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq.size == 12

      proposals
    end

    def council_critiques(task, candidates)
      evidence = JSON.generate(candidates: candidates)
      critique = SPECIALISTS.to_h do |role|
        ids = candidates.reject { |_, candidate| candidate.fetch(:role) == role }.keys
        text = council_reply(role, "#{task}\nRound 1. Critique every other specialist's candidate (#{ids.join(', ')}). " \
          "Return only a JSON object keyed by those IDs, with a concrete critique string for each. " \
          "Identify regressions, needless complexity, subtractive alternatives, tradeoffs and evidence gaps.\n#{evidence}")
        [role, Council.parse_critiques(text, ids)]
      end
      evidence = JSON.generate(candidates: candidates, prior_critiques: critique)
      ballots = SPECIALISTS.to_h do |role|
        text = council_reply(role, "#{task}\nRound 2. Address the candidate-specific objections in each ballot reason; explain why any remaining objection does not change your decision.\n#{Council.ballot_prompt(candidates.keys)}\n#{evidence}")
        [role, Council.parse_votes(text, candidates.keys)]
      end
      [critique, ballots]
    end

    def council_reply(role, text)
      reply = provider_reply(@council.fetch(role),
        system: "#{@constitution.system_prompt(full: @full_prompt)}\nYou are the #{role}. Work independently, read-only. Never claim to have run tests or viewed renderings.",
        history: [{ role: :user, text: text }],
        tools: []
      )
      raise Provider::Error, "empty or invalid council reply from #{role}" if reply[:text].to_s.strip.empty? || reply[:calls].any?

      reply[:text]
    end

    def lookup_law(args)
      id = args.fetch("id")
      raise ArgumentError, "law requires an exact UPPER_SNAKE ID" unless id.is_a?(String) && Constitution::LAW_ID.match?(id)

      content = @constitution.lookup_law(id)
      @ledger.record(tool: "law", target: id, ok: true, output: content,
                     before: @constitution.snapshot_digest,
                     after: Digest::SHA256.hexdigest(content))
      content
    rescue ArgumentError, KeyError => error
      @ledger.record(tool: "law", target: id.to_s, ok: false, output: error.message)
      "error: #{error.message}"
    end

    def compare_visual_candidates(args)
      unless @perception && @perception.candidate_scope?(@visual_scope)
        @ledger.record(tool: "visual_candidates", target: "outside visual scope", ok: false)
        return "error: visual candidate comparison unavailable"
      end

      JSON.generate(@perception.compare_candidates(page: args.fetch("page"),
        alternatives: Council.parse_json(args.fetch("alternatives")), scope: @visual_scope))
    rescue KeyError, JSON::ParserError, TypeError => e
      @ledger.record(tool: "visual_candidates", target: "invalid arguments", ok: false)
      "error: #{e.message}"
    end

    # Finish the proposed batch before deciding whether the turn has stalled.
    def perform_batch(calls, failures)
      actions = {}
      calls.each do |call|
        receipt = perform(call)
        fingerprint = action_fingerprint(call)
        actions[fingerprint] = call[:name]
        if receipt&.write?
          failures.clear
        elsif receipt && !receipt.ok
          failures[fingerprint] += 1
        elsif receipt&.ok
          failures.delete(fingerprint)
        end
      end
      stalled = actions.keys.find { |fingerprint| failures[fingerprint] >= REPEATED_FAILURE_LIMIT }
      return unless stalled

      name = actions.fetch(stalled)
      reason = "repeated unsuccessful #{name} action without an intervening write or successful retry"
      @ledger.record(tool: "agent_stop", target: name, ok: false, output: reason, before: stalled)
      Result.new(status: "INCONCLUSIVE", reason: reason, reply: "")
    end

    def action_fingerprint(call)
      Digest::SHA256.hexdigest(JSON.generate([call[:name], canonical_arguments(call[:args] || {})]))
    end

    def canonical_arguments(value)
      case value
      when Hash then value.sort_by { |key, _| key.to_s }.to_h.transform_values { |item| canonical_arguments(item) }
      when Array then value.map { |item| canonical_arguments(item) }
      else value
      end
    end

    def apply_visual_candidate(args)
      unless @perception && @perception.candidate_scope?(@visual_scope)
        @ledger.record(tool: "visual_candidate_apply", target: "outside visual scope", ok: false)
        return "error: visual candidate application unavailable"
      end

      JSON.generate(@perception.apply_visual_candidate(receipt_id: args.fetch("receipt"), scope: @visual_scope, tools: @tools))
    rescue KeyError, TypeError => e
      @ledger.record(tool: "visual_candidate_apply", target: "invalid arguments", ok: false)
      "error: #{e.message}"
    end

    def perform(call)
      first_receipt = @ledger.receipts.size
      result = if @read_only
                 @ledger.record(tool: call[:name], target: "read-only session", ok: false)
                 "error: tools disabled in read-only session"
               elsif call[:name] == "law" && @indexed_prompt
                 lookup_law(call[:args] || {})
               elsif call[:name] == "council"
                 deliberate(call[:args] || {})
               elsif call[:name] == "visual_candidates"
                 compare_visual_candidates(call[:args] || {})
               elsif call[:name] == "apply_visual_candidate"
                 apply_visual_candidate(call[:args] || {})
               else
                 @tools.call(call[:name], call[:args] || {})
               end
      receipt = @ledger.receipts.last
      status = result.start_with?("error:") ? result : "ok"
      @log.out("tool", "#{call[:name]} #{receipt&.target} #{status}")
      @history << { role: :tool, id: call[:id], name: call[:name], result: result }
      receipt if @ledger.receipts.size > first_receipt
    end
  end
end
