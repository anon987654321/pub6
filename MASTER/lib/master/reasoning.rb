# frozen_string_literal: true

require "digest"
require "json"
require "fileutils"
require_relative "refinements"

module Master
  # Inference-time reasoning strategies: the cognitive-architecture checklist
  # (best-of-N, tree and graph of thoughts, self-consistency, mixture of
  # agents, reflexion, self-refine, ReAct, deterministic execution, chain of
  # verification, counterexamples, circular reasoning, step-back, analogical,
  # counterfactual, process supervision, adaptive test-time compute, and
  # evidence-based routing) as small Ruby
  # orchestrations over any provider-like object that answers
  # `chat(system:, history:, tools:)`.
  #
  # Discipline this module keeps:
  # - Composition only. No framework, no dependency, no network of its own.
  # - Bounded. Every strategy takes a call budget and raises
  #   BudgetExceeded before it spends one call past it.
  # - Receipted. Every model call and every deterministic step is recorded
  #   as a Step with a content digest, so a strategy run is evidence, not
  #   opinion (the constitution's rule: verified execution over model claims).
  # - No duplication. Where MASTER already carries a technique the registry
  #   names the carrier instead of reimplementing it: ReAct is Agent,
  #   deterministic reasoning is the law/checks suite, evidence-based routing
  #   is ModelPool plus ModelProbe, candidate qualification is the Council.
  module Reasoning
    BudgetExceeded = Class.new(StandardError)

    Step = Struct.new(:role, :label, :digest, :ok, keyword_init: true) do
      def to_h
        { role: role, label: label, digest: digest, ok: ok }
      end
    end

    Result = Struct.new(:strategy, :answer, :verdict, :steps, :meta, keyword_init: true) do
      def ok? = verdict == :pass
    end

    # Transport wrapper: counts calls, records receipts, enforces the budget.
    # Works with the real Provider (chat returns a hash with "content") and
    # with test stubs that return plain strings.
    class Runner
      attr_reader :steps, :calls

      def initialize(provider:, budget:, io: nil)
        @provider = provider
        @budget = budget
        @calls = 0
        @steps = []
        @io = io
      end

      def chat(system:, history: [], label: nil)
        raise BudgetExceeded, "budget #{@budget} exhausted after #{@calls} calls" if @calls >= @budget

        @calls += 1
        raw = @provider.chat(system: system, history: history, tools: [])
        text = extract_text(raw)
        record(role: :model, label: label || "call #{@calls}", text: text, ok: !text.to_s.empty?)
        text
      end

      def record(role:, label:, text: nil, ok: true)
        step = Step.new(role: role, label: label, digest: digest_of(text), ok: ok)
        @steps << step
        step
      end

      def spent? = @calls.positive?

      private

      def extract_text(raw)
        case raw
        when Hash then raw[:text] || raw["text"] || raw["content"] || raw[:content] || ""
        when String then raw
        else raw.to_s
        end
      end

      def digest_of(text)
        Digest::SHA256.hexdigest(text.to_s)[0, 16]
      end
    end

    # Strategy registry. Each entry: proc receiving (runner, task, opts)
    # and returning a Result. Carried techniques resolve to their carrier
    # and are executed by it, not here.
    module_function

    def registry
      {
        **%i[best_of_n tree_of_thoughts graph_of_thoughts self_consistency mixture_of_agents reflexion self_refine].to_h { |name| [name, native_entry(name)] },
        react: {
          kind: :carried,
          carrier: "MASTER/lib/master/agent.rb",
          note: "the tool-call loop with receipts and step budgets"
        },
        **%i[deterministic chain_of_verification counterexamples circular_reasoning step_back analogical counterfactual
           process_supervision adaptive_compute].to_h { |name| [name, native_entry(name)] },
        route: {
          kind: :native,
          run: ->(_runner, task, opts) { route(task, **opts) }
        }
      }
    end

    # One native entry per technique, so the table above reads as names
    # rather than a screen of identical lambdas.
    def native_entry(handler)
      { kind: :native, run: ->(runner, task, opts) { send(handler, runner, task, **opts) } }
    end

    def native_strategies = registry.select { |_, s| s[:kind] == :native }

    def carried_strategies = registry.select { |_, s| s[:kind] == :carried }

    def run(strategy, provider:, task:, budget: 24, **opts)
      entry = registry.fetch(strategy) { raise ArgumentError, "unknown strategy #{strategy}" }
      if entry[:kind] == :carried
        raise ArgumentError,
              "#{strategy} is carried by #{entry[:carrier]}; execute it there"
      end

      runner = Runner.new(provider: provider, budget: budget)
      entry[:run].call(runner, task, opts).tap do |result|
        result.steps.concat(runner.steps)
      end
    end

    SYSTEM = "You are a careful reasoning assistant. Be concise and concrete."

    # 1. Best-of-N: n independent drafts, one judge picks a winner with a
    # stated reason. Independence comes from separate histories; the judge
    # sees the candidate set only.
    def best_of_n(runner, task, n: 3, judge: true)
      candidates = Array.new(n) do |i|
        runner.chat(system: SYSTEM, label: "candidate #{i + 1}",
                    history: [{ role: "user", content: "#{task}\n\nIndependent attempt #{i + 1} of #{n}. Give your best answer." }])
      end
      ranked = candidates.each_with_index.map { |text, i| { index: i + 1, text: text } }
      if judge && candidates.uniq.size > 1
        ballot = runner.chat(
          system: SYSTEM, label: "judge",
          history: [{ role: "user", content: "Task: #{task}\n\nCandidates:\n#{candidates.each_with_index.map { |c, i| "[#{i + 1}] #{c}" }.join("\n\n")}\n\nReply with the number of the strongest candidate, then one line why." }]
        )
        pick = ballot.to_s.strip[/\A\*{0,2}(\d+)/, 1].to_i
        winner = ranked[pick - 1] || ranked.first
        Result.new(strategy: :best_of_n, answer: winner[:text], verdict: :pass,
                   steps: [], meta: { n: n, judge_ballot: ballot, winner_index: winner[:index] })
      else
        Result.new(strategy: :best_of_n, answer: candidates.first, verdict: :pass,
                   steps: [], meta: { n: n, judge_ballot: nil, winner_index: 1 })
      end
    end

    # 2. Tree of Thoughts: breadth k thoughts per depth, each scored, only
    # the best b survive to the next depth; returns the best root-to-leaf
    # path. Pruning is the point: the budget stays bounded while the search
    # is not linear.
    def tree_of_thoughts(runner, task, breadth: 3, depth: 2, keep: 1)
      frontier = [{ path: [], text: task }]
      best_leaf = nil
      depth.times do |d|
        frontier = score_thoughts(runner, task, tot_branches(runner, task, frontier, d, breadth), d).first(keep)
        best_leaf = frontier.first
      end
      answer = if best_leaf
                 runner.chat(system: SYSTEM, label: "final answer",
                             history: [{ role: "user", content: "Task: #{task}\n\nChosen reasoning path:\n#{best_leaf[:path].join("\n")}\n\nGive the final answer." }])
               end
      Result.new(strategy: :tree_of_thoughts, answer: answer, verdict: :pass,
                 steps: [], meta: { breadth: breadth, depth: depth, keep: keep,
                                    path: best_leaf&.fetch(:path), score: best_leaf&.fetch(:score) })
    end

    def tot_branches(runner, task, frontier, depth_index, breadth)
      frontier.flat_map do |node|
        Array.new(breadth) do |b|
          thought = runner.chat(
            system: SYSTEM, label: "depth #{depth_index + 1} branch #{b + 1}",
            history: [{ role: "user", content: "Task: #{task}\n\nReasoning so far:\n#{node[:path].join("\n")}\n\nPropose the next intermediate reasoning step." }]
          )
          { path: node[:path] + [thought], text: thought, parent: node }
        end
      end
    end

    def score_thoughts(runner, task, branches, depth_index)
      branches.each_with_index.map do |br, i|
        score = runner.chat(
          system: SYSTEM, label: "score depth #{depth_index + 1} branch #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nStep under review:\n#{br[:text]}\n\nScore promise 1-10. Reply with the number only." }]
        )
        { path: br[:path], text: br[:text], score: score.to_s.strip[/\d+/].to_i }
      end.sort_by { |s| -s[:score] }
    end

    # 3. Graph of Thoughts: n initial thought nodes, then aggregation rounds
    # that merge two nodes into one synthesized node until a single root
    # remains. The rounds are Ruby-side bookkeeping; the merges are model
    # calls, so the graph stays bounded by construction.
    def graph_of_thoughts(runner, task, nodes: 4)
      graph = Array.new(nodes) do |i|
        text = runner.chat(system: SYSTEM, label: "node #{i + 1}",
                           history: [{ role: "user", content: "#{task}\n\nProvide one distinct partial solution or insight." }])
        { id: i + 1, text: text }
      end
      edges = []
      round = 0
      while graph.size > 1 && round < nodes
        round += 1
        graph, merge_edges = got_merge_round(runner, task, graph, round)
        edges.concat(merge_edges)
      end
      Result.new(strategy: :graph_of_thoughts, answer: graph.first[:text], verdict: :pass,
                 steps: [], meta: { initial_nodes: nodes, edges: edges, rounds: round })
    end

    def got_merge_round(runner, task, graph, round)
      merged = []
      edges = []
      graph.each_slice(2) do |pair|
        if pair.size == 2
          text = runner.chat(
            system: SYSTEM, label: "merge round #{round}",
            history: [{ role: "user", content: "Task: #{task}\n\nMerge these two partial solutions into one stronger solution:\n\nA: #{pair[0][:text]}\n\nB: #{pair[1][:text]}" }]
          )
          merged << { id: "#{round}-#{merged.size + 1}", text: text }
          edges << [pair[0][:id], pair[1][:id], merged.last[:id]]
        else
          merged << pair.first
        end
      end
      [merged, edges]
    end

    # 4. Self-consistency: n independent samples, Ruby-side normalization,
    # majority vote. The distribution is the result, not just the winner.
    def self_consistency(runner, task, n: 5)
      samples = Array.new(n) do |i|
        runner.chat(system: SYSTEM, label: "sample #{i + 1}",
                    history: [{ role: "user", content: "#{task}\n\nAnswer. End your reply with 'FINAL: <answer>'." }])
      end
      finals = samples.map { |s| normalize_answer(extract_final(s)) }
      tally = finals.tally
      winner, votes = tally.max_by { |_, c| c }
      Result.new(strategy: :self_consistency, answer: winner, verdict: :pass,
                 steps: [], meta: { n: n, tally: tally, votes: votes,
                                    agreement: votes.fdiv(n).round(3), samples: finals })
    end

    # 5. Mixture of Agents: n proposer lenses then one aggregator. Carrier
    # note: production deliberation uses Master::Council with its persona
    # roster; this native form exists for ad-hoc lens sets.
    def mixture_of_agents(runner, task, lenses: 3, lens_prompts: nil)
      prompts = lens_prompts || Array.new(lenses) { |i| "Lens #{i + 1}: attack the task from a distinct discipline." }
      proposals = prompts.each_with_index.map do |lens, i|
        runner.chat(system: "#{SYSTEM} #{lens}", label: "proposer #{i + 1}",
                    history: [{ role: "user", content: task }])
      end
      aggregate = runner.chat(
        system: SYSTEM, label: "aggregator",
        history: [{ role: "user", content: "Task: #{task}\n\nProposals:\n#{proposals.each_with_index.map { |p, i| "[#{i + 1}] #{p}" }.join("\n\n")}\n\nSynthesize one answer that keeps each proposal's strongest element." }]
      )
      Result.new(strategy: :mixture_of_agents, answer: aggregate, verdict: :pass,
                 steps: [], meta: { proposers: prompts.size })
    end

    # 6. Reflexion: actor, evaluator, and a failure memory that persists
    # across runs through `store` (anything responding to [] / []=; pass a
    # ReflexionMemory for file-backed persistence). Each failed trial adds a
    # reflection; the next trial conditions on the reflections.
    def reflexion(runner, task, max_trials: 3, evaluator: nil, store: nil, key: nil)
      reflections = store && key ? store[key].to_a.dup : []
      trials = []
      verdict = :fail
      (1..max_trials).each do |trial|
        attempt = runner.chat(
          system: SYSTEM, label: "actor trial #{trial}",
          history: [{ role: "user", content: "Task: #{task}\n\n#{reflections.empty? ? '' : "Lessons from earlier failed attempts:\n#{reflections.map { |r| "- #{r}" }.join("\n")}\n\n"}Give your best solution." }]
        )
        evaluation = evaluator ? evaluator.call(attempt) : evaluate_reply(runner, task, attempt, trial)
        trials << { trial: trial, attempt: attempt, evaluation: evaluation }
        if evaluation[:pass]
          verdict = :pass
          break
        end
        reflections << evaluation[:feedback]
        store[key] = reflections if store && key
      end
      Result.new(strategy: :reflexion, answer: trials.last[:attempt], verdict: verdict,
                 steps: [], meta: { trials: trials.size, reflections: reflections, history: trials })
    end

    # File-backed failure memory for reflexion. JSON, append-only per key,
    # bounded by the caller's discipline about how many reflections a task
    # key may carry.
    class ReflexionMemory
      def initialize(path)
        @path = path
        @data = File.exist?(path) ? JSON.parse(File.read(path)) : {}
      end

      def [](key) = @data[key.to_s] || []

      def []=(key, value)
        @data[key.to_s] = Array(value).last(20)
        FileUtils.mkdir_p(File.dirname(@path))
        File.write(@path, JSON.pretty_generate(@data))
      end
    end

    # 7. Iterative Self-Refine: draft, critique, revise; the critique's
    # ACCEPT marker is the only exit besides the iteration cap.
    def self_refine(runner, task, max_iters: 3)
      draft = runner.chat(system: SYSTEM, label: "draft",
                          history: [{ role: "user", content: "#{task}\n\nGive your best first answer." }])
      iterations = []
      answer = draft
      (1..max_iters).each do |i|
        critique = runner.chat(
          system: SYSTEM, label: "critique #{i}",
          history: [{ role: "user", content: "Task: #{task}\n\nCurrent answer:\n#{answer}\n\nCritique it concretely. If it is good enough, reply exactly ACCEPT on the first line, otherwise list defects." }]
        )
        iterations << { iteration: i, critique: critique }
        break if critique.to_s.strip[/\A\s*ACCEPT\b/i]

        answer = runner.chat(
          system: SYSTEM, label: "revision #{i}",
          history: [{ role: "user", content: "Task: #{task}\n\nCurrent answer:\n#{answer}\n\nCritique:\n#{critique}\n\nProduce the improved answer." }]
        )
      end
      Result.new(strategy: :self_refine, answer: answer, verdict: :pass,
                 steps: [], meta: { iterations: iterations, accepted: iterations.last&.dig(:critique).to_s.strip.match?(/\A\s*ACCEPT\b/i) })
    end

    # 9. Deterministic reasoning: verified execution. The block is Ruby and
    # its outcome is evidence; no model call is made or permitted.
    def deterministic(_runner, _task, block_call: nil)
      raise ArgumentError, "deterministic requires block_call: a callable returning {ok:, answer:}" unless block_call

      outcome = block_call.call
      Result.new(strategy: :deterministic, answer: outcome[:answer].to_s,
                 verdict: outcome[:ok] ? :pass : :fail, steps: [],
                 meta: { evidence: "ruby execution", detail: outcome[:detail] })
    end

    # 10. Independent Chain of Verification: draft, derive verification
    # questions, answer each with a fresh history, cross-check, revise. The
    # verdict records how many checks agreed.
    def chain_of_verification(runner, task, questions: 3)
      draft = runner.chat(system: SYSTEM, label: "draft",
                          history: [{ role: "user", content: task }])
      qs = runner.chat(
        system: SYSTEM, label: "derive checks",
        history: [{ role: "user", content: "Draft answer:\n#{draft}\n\nGenerate #{questions} independent yes/no verification questions whose answers would expose errors in this draft. Number them." }]
      ).to_s.scan(/^\s*\d+[.)]\s*(.+)$/).flatten.first(questions)
      qs = ["Is the draft complete and correct for the task?"] if qs.empty?
      answers = qs.each_with_index.map do |q, i|
        { question: q,
          answer: runner.chat(system: SYSTEM, label: "verify #{i + 1}",
                              history: [{ role: "user",
                                          content: "Answer independently, yes or no with one line of reason:\n#{q}" }]) }
      end
      agreement = answers.count { |a| a[:answer].to_s.strip[/\Ayes/i] }
      final = runner.chat(
        system: SYSTEM, label: "cross-checked revision",
        history: [{ role: "user", content: "Draft:\n#{draft}\n\nVerification results:\n#{answers.map { |a| "Q: #{a[:question]}\nA: #{a[:answer]}" }.join("\n")}\n\nProduce the corrected final answer." }]
      )
      Result.new(strategy: :chain_of_verification, answer: final,
                 verdict: agreement == answers.size ? :pass : :revised, steps: [],
                 meta: { checks: answers, agreement: agreement, total: answers.size })
    end

    # 11. Counterexamples: propose one concrete refutation, then test it in a
    # fresh history. Model agreement is a judgment, never proof of the claim.
    def counterexamples(runner, task)
      candidate = runner.chat(
        system: SYSTEM, label: "counterexample",
        history: [{ role: "user", content: "Claim:\n#{task}\n\nGive one concrete counterexample that meets the claim's conditions but contradicts its conclusion. Reply exactly NONE if you cannot." }]
      ).to_s.strip
      if candidate.match?(/\ANONE\z/i)
        return Result.new(strategy: :counterexamples, answer: nil, verdict: :inconclusive, steps: [],
                          meta: { candidate: nil, counterexample: false, reason: "no counterexample proposed; absence unproven" })
      end

      verification = verify_counterexample(runner, task, candidate)
      confirmed = verification.to_s.strip.match?(/\AYES\b/i)
      Result.new(strategy: :counterexamples, answer: confirmed ? candidate : nil,
                 verdict: confirmed ? :revised : :inconclusive, steps: [],
                 meta: { candidate: candidate, counterexample: confirmed, verification: verification,
                         evidence: "independent model judgment, not proof" })
    end

    def verify_counterexample(runner, task, candidate)
      runner.chat(
        system: SYSTEM, label: "verify counterexample",
        history: [{ role: "user", content: "Claim:\n#{task}\n\nProposed counterexample:\n#{candidate}\n\nDoes it meet the conditions and contradict the conclusion? Answer YES or NO with one line of reason." }]
      )
    end

    # 12. Circular reasoning: detect cycles in a declared conclusion-to-premise
    # graph. The result covers only that graph; it proves nothing about truth.
    def circular_reasoning(_runner, task, premises:)
      graph = premises.to_h { |claim, dependencies| [claim.to_s, Array(dependencies).map(&:to_s)] }
      missing = graph.values.flatten.uniq - graph.keys
      raise ArgumentError, "undeclared premises: #{missing.sort.join(', ')}" if missing.any?

      cycles = Scan.dependency_cycles(graph)
      Result.new(strategy: :circular_reasoning, answer: cycles.empty? ? task : nil,
                 verdict: cycles.empty? ? :pass : :fail, steps: [],
                 meta: { cycles: cycles, evidence: "deterministic premise graph",
                         scope: "declared premise graph only" })
    end

    # 13. Step-back prompting: abstract the question first, answer grounded
    # second, conditioned on the abstraction.
    def step_back(runner, task)
      abstraction = runner.chat(
        system: SYSTEM, label: "step back",
        history: [{ role: "user", content: "Question: #{task}\n\nState the general principle, concept or constraint this question is an instance of. One paragraph." }]
      )
      answer = runner.chat(
        system: SYSTEM, label: "grounded answer",
        history: [{ role: "user", content: "Question: #{task}\n\nGoverning principle:\n#{abstraction}\n\nAnswer the specific question using that principle." }]
      )
      Result.new(strategy: :step_back, answer: answer, verdict: :pass,
                 steps: [], meta: { abstraction: abstraction })
    end

    # 14. Analogical reasoning: Ruby-side retrieval over a case library
    # (token overlap, stopword-free), then one model call that maps the
    # closest source case onto the target task. Retrieval is deterministic.
    STOPWORDS = %w[the a an and or of to in for on with is are be this that it as
                   at by from what how why when which who].freeze

    def analogical(runner, task, cases:, top_k: 2)
      target = tokenize(task)
      ranked = cases.map { |c| { name: c[:name], text: c[:text], outcome: c[:outcome],
                                 score: (tokenize(c[:text]) & target).size } }
                    .sort_by { |c| -c[:score] }
                    .first(top_k)
      return Result.new(strategy: :analogical, answer: nil, verdict: :fail, steps: [],
                        meta: { reason: "no case library" }) if cases.empty?

      answer = runner.chat(
        system: SYSTEM, label: "analogical transfer",
        history: [{ role: "user", content: "New task: #{task}\n\nClosest solved cases:\n#{ranked.map { |c| "Case #{c[:name]}: #{c[:text]} (outcome: #{c[:outcome]})" }.join("\n\n")}\n\nMap the solved cases onto the new task and give the solution. State the mapping explicitly." }]
      )
      Result.new(strategy: :analogical, answer: answer, verdict: :pass,
                 steps: [], meta: { retrieved: ranked.map { |c| { name: c[:name], score: c[:score] } } })
    end

    # 15. Counterfactual reasoning: flip each assumption, measure the delta,
    # rank assumptions by causal leverage. Deltas are model judgments and the
    # meta records that.
    def counterfactual(runner, task, assumptions:)
      baseline = runner.chat(system: SYSTEM, label: "baseline",
                             history: [{ role: "user", content: "#{task}\n\nAssume: #{assumptions.join('; ')}. Give the expected outcome, one paragraph." }])
      flips = assumptions.each_with_index.map do |a, i|
        delta = runner.chat(
          system: SYSTEM, label: "flip #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nBaseline outcome:\n#{baseline}\n\nNow assume the opposite of: #{a}. What changes in the outcome, and does the plan still hold? One paragraph." }]
        )
        { assumption: a, delta: delta, material: delta.to_s.match?(/\b(instead|fails|no longer|changes|breaks|invalid)\b/i) }
      end
      Result.new(strategy: :counterfactual, answer: baseline, verdict: :pass,
                 steps: [], meta: { baseline: baseline, flips: flips,
                                    material_assumptions: flips.select { |f| f[:material] }.map { |f| f[:assumption] } })
    end

    # 16. Process supervision: score every intermediate step independently
    # and report the first defective one. The final answer being right is
    # not sufficient; a defective intermediate step fails the run.
    def process_supervision(runner, task, steps:)
      scores = steps.each_with_index.map do |s, i|
        verdict = runner.chat(
          system: SYSTEM, label: "supervise step #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nReasoning steps so far:\n#{steps.first(i).join("\n")}\n\nStep under review:\n#{s}\n\nIs this step correct and justified? Reply OK or DEFECT with one line." }]
        )
        { step: i + 1, text: s, ok: verdict.to_s.strip[/\AOK\b/i] ? true : false, verdict: verdict }
      end
      first_defect = scores.find { |s| !s[:ok] }
      Result.new(strategy: :process_supervision, answer: steps.last, verdict: first_defect ? :fail : :pass,
                 steps: [], meta: { scores: scores, first_defect: first_defect&.dig(:step) })
    end

    # 17. Adaptive test-time compute: a ladder of tiers, cheapest first.
    # `quality` receives each tier's answer and returns a score 0..1; the
    # run escalates while the score is under `threshold` and tiers remain.
    # Carrier note: production repair already escalates via
    # SpeculativeRepair (small drafts, large verifies); this native ladder
    # generalizes the pattern to arbitrary strategies.
    def adaptive_compute(runner, task, tiers: nil, quality:, threshold: 0.7)
      ladder = tiers || [
        { name: :single, call: ->(r, t) { r.chat(system: SYSTEM, label: "tier single", history: [{ role: "user", content: t }]) } },
        { name: :self_consistency, call: lambda { |r, t|
            res = self_consistency(r, t, n: 3)
            res.answer
          } },
        { name: :best_of_n, call: lambda { |r, t|
            res = best_of_n(r, t, n: 3)
            res.answer
          } }
      ]
      tried = []
      ladder.each do |tier|
        answer = tier[:call].call(runner, task)
        score = quality.call(answer).to_f
        tried << { tier: tier[:name], score: score }
        if score >= threshold
          return Result.new(strategy: :adaptive_compute, answer: answer, verdict: :pass,
                            steps: [], meta: { tier: tier[:name], ladder: tried,
                                               escalated: tried.size > 1 })
        end
      end
      Result.new(strategy: :adaptive_compute, answer: nil, verdict: :fail, steps: [],
                 meta: { tier: nil, ladder: tried, escalated: true,
                         reason: "all tiers under threshold #{threshold}" })
    end

    # 18. Evidence-based model routing: pick the spec with the best measured
    # evidence. `scores` is a hash of spec => number; a `probe` callable may
    # produce the scores at run time. No scores, no route: the method fails
    # loudly instead of guessing. Carrier note: production routing lives in
    # ModelPool (health-skipping round robin) and ModelProbe (measured
    # admission); this native form is the pure decision rule.
    def route(_task, scores: nil, probe: nil)
      measured = scores || probe&.call
      raise ArgumentError, "route requires scores: or probe:" unless measured
      raise ArgumentError, "route received no evidence" if measured.empty?

      best = measured.max_by { |_, v| v.to_f }
      Result.new(strategy: :route, answer: best.first.to_s, verdict: :pass, steps: [],
                 meta: { scores: measured, evidence: "measured scores" })
    end

    # -- shared internals -------------------------------------------------

    def evaluate_reply(runner, task, attempt, trial)
      raw = runner.chat(
        system: SYSTEM, label: "evaluator trial #{trial}",
        history: [{ role: "user", content: "Task: #{task}\n\nAttempt:\n#{attempt}\n\nDoes this attempt fully solve the task? Reply PASS, or FAIL with one concrete lesson for the next attempt." }]
      ).to_s
      if raw.strip[/\APASS\b/i]
        { pass: true, feedback: nil }
      else
        { pass: false, feedback: raw.strip[/\AFAIL\s*(.*)\z/mi] ? Regexp.last_match(1).to_s.strip : raw.strip }
      end
    end

    def extract_final(text)
      text.to_s[/FINAL:\s*(.+?)\s*\z/i, 1] || text.to_s
    end

    def normalize_answer(text)
      text.to_s.strip.downcase.gsub(/\s+/, " ")
    end

    def tokenize(text)
      text.to_s.downcase.scan(/[a-z0-9]+/).reject { |w| STOPWORDS.include?(w) || w.size < 2 }
    end
  end

  # Strict parsing and validation for model JSON. The provider's promise of
  # valid JSON is not evidence; duplicate keys, trailing prose, control tokens
  # and unexpected fields are refused here.
  module StructuredOutput
    Invalid = Class.new(StandardError)
    DuplicateKey = Class.new(Invalid)
    SCHEMA = YAML.safe_load_file(File.expand_path("../../data/structured_output.yml", __dir__)).freeze
    CONTROL_TOKEN = /\x00|<\|[^>]*\|>|\[INST\]|\[\/INST\]|<<SYS>>/i.freeze

    class StrictHash
      def initialize
        @pairs = {}
      end

      def []=(key, value)
        raise DuplicateKey, "duplicate JSON key #{key.inspect}" if @pairs.key?(key)

        @pairs[key] = value
      end

      def to_h
        @pairs.transform_values do |value|
        case value
        when StrictHash then value.to_h
        when Array then value.map { |item| item.is_a?(StrictHash) ? item.to_h : item }
        else value
        end
      end
      end
    end

    module_function

    def parse(text, contract:, constitution: nil, ledger: nil)
      validate!(parse_json(text), contract, constitution: constitution, ledger: ledger)
    end

    def parse_json(text)
      source = extract_json(text)
      raise Invalid, "control token in model JSON" if source.match?(CONTROL_TOKEN)

      deep_hash(JSON.parse(source, object_class: StrictHash, max_nesting: 32, allow_nan: false))
    rescue JSON::ParserError => error
      # json 3.1 refuses duplicate keys itself, before StrictHash sees them.
      raise DuplicateKey, error.message if error.message.start_with?("duplicate key")

      raise Invalid, "malformed JSON"
    rescue TypeError
      raise Invalid, "malformed JSON"
    end

    def json_schema(contract_name)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      type = contract.fetch("type")
      return proposal_schema if type == "proposal_set"
      return claim_list_schema if type == "claim_list"
      return { "type" => "object", "additionalProperties" => json_schema(contract.fetch("each_contract")) } if type == "map" && contract.key?("each_contract")
      return { "type" => "object", "additionalProperties" => { "type" => "string", "minLength" => 1 } } if type == "map"
      return law_schema if type == "law_citation"
      return evidence_schema if type == "evidence_ref"

      properties = contract.fetch("fields", {}).to_h { |name, field| [name, field_schema(field)] }
      { "type" => "object", "properties" => properties,
        "required" => contract.fetch("required"), "additionalProperties" => false }.compact
    end

    def proposal_schema
      { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => 3, "maxItems" => 3 }
    end

    def claim_list_schema
      { "type" => "array", "minItems" => 1, "items" => json_schema("claim") }
    end

    def field_schema(field)
      case field.fetch("kind")
      when "enum" then { "type" => "string", "enum" => field.fetch("values") }
      when "nonempty_string" then { "type" => "string", "minLength" => 1 }
      when "proposal_set" then proposal_schema
      when "claim_list" then claim_list_schema
      when "contract_ref" then json_schema(field.fetch("contract"))
      when "string_list" then { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => field.fetch("min", 1) }
      when "any" then {}
      else raise ArgumentError, "unknown structured-output field kind #{field.fetch('kind')}"
      end
    end

    def law_schema
      { "type" => "object", "properties" => { "id" => { "type" => "string", "minLength" => 1 },
                                           "quote" => { "type" => "string" } },
        "required" => ["id"], "additionalProperties" => false }
    end

    def evidence_schema
      { "type" => "object", "properties" => { "receipt" => { "type" => "string", "minLength" => 1 },
                                           "sha256" => { "type" => "string", "pattern" => "\A[0-9a-f]{64}\z" } },
        "required" => ["receipt"], "additionalProperties" => false }
    end

    def validate!(data, contract_name, constitution: nil, ledger: nil)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      validate_value!(data, contract, "$", constitution: constitution, ledger: ledger)
      data
    end

    # Validation as a question, for optional ballot fields: present-and-invalid
    # is refused like any other malformed field, absent stays absent.
    def valid?(data, contract_name, constitution: nil, ledger: nil)
      validate!(data, contract_name, constitution: constitution, ledger: ledger)
      true
    rescue Invalid
      false
    end

    def with_repair(text, contract:, attempts: 1, constitution: nil, ledger: nil)
      attempts.times do |attempt|
        begin
          return parse(text, contract: contract, constitution: constitution, ledger: ledger)
        rescue Invalid => e
          raise if attempt + 1 >= attempts

          text = yield(e, attempt) || text
        end
      end
      parse(text, contract: contract, constitution: constitution, ledger: ledger)
    end

    def extract_json(text)
      source = text.to_s.strip
      match = /\A\x60{3}(?:json)?[ \t]*\r?\n(.*?)\r?\n\x60{3}\s*\z/mi.match(source)
      return match[1] if match

      source
    end

    def deep_hash(value)
      case value
      when StrictHash then value.to_h
      when Array then value.map { |item| deep_hash(item) }
      else value
      end
    end

    def validate_value!(value, contract, path, constitution:, ledger:)
      case contract.fetch("type")
      when "object" then validate_object!(value, contract, path, constitution: constitution, ledger: ledger)
      when "map" then validate_map!(value, contract, path, constitution: constitution, ledger: ledger)
      when "proposal_set" then validate_proposal_set!(value, path)
      when "claim_list" then validate_claim_list!(value, path)
      when "law_citation" then validate_law_citation!(value, constitution, path)
      when "evidence_ref" then validate_evidence_ref!(value, ledger, path)
      else raise ArgumentError, "unknown structured-output contract type #{contract.fetch('type')}"
      end
    end

    def validate_object!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)

      keys = value.keys.map(&:to_s)
      required = contract.fetch("required")
      optional = contract.fetch("optional", [])
      missing = required - keys
      unknown = keys - required - optional
      unless missing.empty? && unknown.empty?
        raise Invalid, "#{path} fields: missing #{missing.join(', ')}; unknown #{unknown.join(', ')}"
      end

      contract.fetch("fields", {}).each do |name, field|
        next unless value.key?(name) || value.key?(name.to_sym)

        validate_field!(value[name] || value[name.to_sym], field, "#{path}.#{name}", constitution: constitution, ledger: ledger)
      end
      value
    end

    def validate_map!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} must not be empty" if value.empty?

      item_contract = if contract.key?("each_contract")
                       SCHEMA.fetch("contracts").fetch(contract.fetch("each_contract"))
                     else
                       { "type" => "object", "required" => [], "optional" => [] }
                     end
      value.each do |key, item|
        raise Invalid, "#{path} key must be a nonempty string" unless key.is_a?(String) && !key.empty?

        if contract.key?("each_field")
          validate_field!(item, { "kind" => contract.fetch("each_field") }, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        else
          validate_value!(item, item_contract, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        end
      end
      value
    end

    def validate_field!(value, field, path, constitution:, ledger:)
      kind = field.fetch("kind")
      case kind
      when "enum"
        raise Invalid, "#{path} must be one of #{field.fetch('values').join(', ')}" unless field.fetch("values").include?(value)
      when "nonempty_string"
        raise Invalid, "#{path} must be a nonempty string" unless value.is_a?(String) && !value.strip.empty?
      when "proposal_set"
        validate_proposal_set!(value, path)
      when "claim_list"
        validate_claim_list!(value, path)
      when "contract_ref"
        validate!(value, field.fetch("contract"), constitution: constitution, ledger: ledger)
      when "any"
        value
      when "string_list"
        raise Invalid, "#{path} must be an array of nonempty strings" unless value.is_a?(Array) &&
          value.size >= field.fetch("min", 1) && value.all? { |item| item.is_a?(String) && !item.strip.empty? }
      else raise ArgumentError, "unknown structured-output field kind #{kind}"
      end
    end

    # Each claim names its epistemic kind: what was observed, what is inferred,
    # what is recommended. The labels stay recorded; they are the seat's own
    # classification, never runtime evidence.
    def validate_claim_list!(value, path)
      valid = value.is_a?(Array) && !value.empty? && value.all? do |claim|
        contract = SCHEMA.fetch("contracts").fetch("claim")
        validate_value!(claim, contract, "#{path}[]", constitution: nil, ledger: nil)
        true
      end
      raise Invalid, "#{path} must be a nonempty array of typed claims" unless valid

      value
    rescue Invalid => e
      raise Invalid, e.message.start_with?(path) ? e.message : "#{path} must be a nonempty array of typed claims"
    end

    def validate_proposal_set!(value, path)
      valid = value.is_a?(Array) && value.size == 3 &&
                value.all? { |idea| idea.is_a?(String) && !idea.strip.empty? } &&
                value.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq.size == 3
      raise Invalid, "#{path} must be three distinct nonempty proposals" unless valid

      value
    end

    def validate_law_citation!(value, constitution, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a law id" unless value["id"].is_a?(String) && !value["id"].empty?
      raise Invalid, "#{path} requires a constitution" unless constitution.respond_to?(:law_ids)
      raise Invalid, "#{path} cites unknown law #{value['id']}" unless constitution.law_ids.include?(value["id"])
      raise Invalid, "#{path} quote must be a string" if value.key?("quote") && !value["quote"].is_a?(String)

      value
    end

    def validate_evidence_ref!(value, ledger, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a receipt id" unless value["receipt"].is_a?(String) && !value["receipt"].empty?
      raise Invalid, "#{path} requires the receipt ledger" unless ledger.respond_to?(:receipts)
      raise Invalid, "#{path} cites unobserved receipt #{value['receipt']}" unless ledger.receipts.any? { |r| r.id == value["receipt"] }
      return value unless value.key?("sha256")

      raise Invalid, "#{path} sha256 must be a digest" unless value["sha256"].is_a?(String) && value["sha256"].match?(/\A[0-9a-f]{64}\z/)

      value
    end
  end
end
