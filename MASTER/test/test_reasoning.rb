# frozen_string_literal: true

# Contract tests for the inference-time reasoning strategies
# (lib/master/refinements.rb). Every strategy runs against a scripted
# provider: no network, no real model, no flake. The suite pins what the
# checklist's cognitive-architecture section demands of each technique:
# bounded call budgets, per-step receipts, deterministic Ruby-side
# bookkeeping (vote tallying, retrieval scoring, tier escalation), and
# carriers that exist in the tree.

require "tmpdir"
require_relative "helper"
require_relative "../lib/master/refinements"

class ScriptedReasoningProvider
  attr_reader :calls

  def initialize(*replies, fallback: "generic reply")
    @queue = replies.dup
    @fallback = fallback
    @calls = []
  end

  def chat(system:, history:, tools:)
    @calls << { system: system, history: history }
    text = @queue.shift || @fallback
    text.is_a?(String) ? { text: text, calls: [] } : text
  end
end

class TestReasoning < Minitest::Test
  REPO_ROOT = File.expand_path("..", Master::ROOT)

  def test_registry_resolves_every_cognitive_architecture_item
    expected = %i[best_of_n tree_of_thoughts graph_of_thoughts self_consistency
                  mixture_of_agents reflexion self_refine react deterministic
                  chain_of_verification counterexamples circular_reasoning step_back analogical counterfactual
                  process_supervision adaptive_compute route]
    assert_equal expected, Master::Reasoning.registry.keys
    assert_equal %i[react], Master::Reasoning.carried_strategies.keys
  end

  def test_carried_strategy_names_an_existing_carrier_file
    Master::Reasoning.carried_strategies.each do |name, entry|
      assert_path_exists File.join(REPO_ROOT, entry[:carrier]),
                         "#{name} cites carrier #{entry[:carrier]} which is not in the tree"
    end
  end

  def test_carried_strategy_refuses_native_execution
    provider = ScriptedReasoningProvider.new
    error = assert_raises(ArgumentError) do
      Master::Reasoning.run(:react, provider: provider, task: "x")
    end
    assert_match(%r{carried by MASTER/lib/master/agent.rb}, error.message)
    assert_empty provider.calls
  end

  def test_unknown_strategy_raises
    assert_raises(ArgumentError) do
      Master::Reasoning.run(:no_such_strategy, provider: ScriptedReasoningProvider.new, task: "x")
    end
  end

  def test_runner_enforces_budget_and_records_receipts
    provider = ScriptedReasoningProvider.new("a", "b", "c")
    runner = Master::Reasoning::Runner.new(provider: provider, budget: 2)
    runner.chat(system: "s", label: "one")
    runner.chat(system: "s", label: "two")
    assert_equal 2, runner.calls
    assert_equal 2, runner.steps.size
    assert runner.steps.all? { |s| s.digest.is_a?(String) && s.digest.size == 16 }
    assert_raises(Master::Reasoning::BudgetExceeded) { runner.chat(system: "s") }
  end

  def test_runner_extracts_text_from_provider_hash_and_plain_string
    hash_provider = ScriptedReasoningProvider.new({ text: "from hash", calls: [] })
    string_provider = ScriptedReasoningProvider.new("from string")
    assert_equal "from hash", Master::Reasoning::Runner.new(provider: hash_provider, budget: 1).chat(system: "s")
    assert_equal "from string", Master::Reasoning::Runner.new(provider: string_provider, budget: 1).chat(system: "s")
  end

  def test_self_consistency_majority_vote_and_agreement
    replies = ["FINAL: Berlin", "FINAL:  Berlin ", "FINAL: Berlin", "FINAL: Oslo", "FINAL: Berlin", "FINAL: never consumed"]
    provider = ScriptedReasoningProvider.new(*replies)
    result = Master::Reasoning.run(:self_consistency, provider: provider, task: "capital?")
    assert result.ok?
    assert_equal "berlin", result.answer
    assert_equal 4, result.meta[:votes]
    assert_in_delta 0.8, result.meta[:agreement]
    assert_equal({ "berlin" => 4, "oslo" => 1 }, result.meta[:tally])
    assert_equal 5, provider.calls.size
  end

  def test_tree_of_thoughts_is_bounded_and_keeps_best_path
    provider = ScriptedReasoningProvider.new(*(Array.new(20, "step")), fallback: "step")
    result = Master::Reasoning.run(:tree_of_thoughts, provider: provider,
                                   task: "plan", breadth: 2, depth: 2, keep: 1)
    assert result.ok?
    # depth 1: 2 thoughts + 2 scores, depth 2: 2 + 2, final answer: 1
    assert_equal 9, provider.calls.size
    assert_instance_of String, result.answer
    assert_equal 2, result.meta[:path].size
  end

  def test_graph_of_thoughts_merges_to_one_root_and_records_edges
    provider = ScriptedReasoningProvider.new(fallback: "partial")
    result = Master::Reasoning.run(:graph_of_thoughts, provider: provider,
                                   task: "design", nodes: 4)
    assert result.ok?
    # 4 nodes + merge(2) + merge(2) + merge(2) = 7 calls
    assert_equal 7, provider.calls.size
    assert_equal [[1, 2, "1-1"], [3, 4, "1-2"], ["1-1", "1-2", "2-1"]], result.meta[:edges]
    assert_equal 2, result.meta[:rounds]
  end

  def test_best_of_n_judge_picks_numbered_candidate
    provider = ScriptedReasoningProvider.new("alpha", "beta", "gamma", "2 because it is shortest")
    result = Master::Reasoning.run(:best_of_n, provider: provider, task: "draft", n: 3)
    assert result.ok?
    assert_equal "beta", result.answer
    assert_equal 2, result.meta[:winner_index]
    assert_equal 4, provider.calls.size
  end

  def test_best_of_n_identical_candidates_skip_the_judge
    provider = ScriptedReasoningProvider.new("same", "same", "same")
    result = Master::Reasoning.run(:best_of_n, provider: provider, task: "draft", n: 3)
    assert_equal 3, provider.calls.size
    assert_nil result.meta[:judge_ballot]
    assert_equal "same", result.answer
  end

  def test_mixture_of_agents_aggregates_all_proposers
    provider = ScriptedReasoningProvider.new(fallback: "proposal")
    result = Master::Reasoning.run(:mixture_of_agents, provider: provider,
                                   task: "review", lenses: 3)
    assert result.ok?
    assert_equal 4, provider.calls.size
    assert_equal 3, result.meta[:proposers]
    assert_equal "proposal", result.answer
  end

  def test_reflexion_stores_lesson_then_passes_on_next_trial
    provider = ScriptedReasoningProvider.new("bad attempt", "good attempt")
    evaluator = lambda do |attempt|
      attempt == "bad attempt" ? { pass: false, feedback: "verify the exit status" } : { pass: true, feedback: nil }
    end
    result = Master::Reasoning.run(:reflexion, provider: provider, task: "fix it",
                                   max_trials: 2, evaluator: evaluator)
    assert result.ok?
    assert_equal 2, result.meta[:trials]
    assert_includes result.meta[:reflections], "verify the exit status"
    assert_equal "good attempt", result.answer
  end

  def test_reflexion_fails_when_all_trials_fail
    provider = ScriptedReasoningProvider.new(fallback: "attempt")
    evaluator = ->(_attempt) { { pass: false, feedback: "still wrong" } }
    result = Master::Reasoning.run(:reflexion, provider: provider, task: "x",
                                   max_trials: 3, evaluator: evaluator)
    refute result.ok?
    assert_equal 3, result.meta[:trials]
    assert_equal ["still wrong", "still wrong", "still wrong"], result.meta[:reflections]
  end

  def test_reflexion_memory_persists_across_instances
    Dir.mktmpdir do |dir|
      path = File.join(dir, "memory", "reflections.json")
      provider = ScriptedReasoningProvider.new(fallback: "attempt")
      evaluator = ->(_a) { { pass: false, feedback: "lesson one" } }
      first = Master::Reasoning.run(:reflexion, provider: provider, task: "t",
                                    max_trials: 1, evaluator: evaluator,
                                    store: Master::Reasoning::ReflexionMemory.new(path), key: "task:1")
      assert File.exist?(path), "memory file must be written"
      evaluator2 = ->(_a) { { pass: true, feedback: nil } }
      second = Master::Reasoning.run(:reflexion, provider: ScriptedReasoningProvider.new("fixed"), task: "t",
                                     max_trials: 1, evaluator: evaluator2,
                                     store: Master::Reasoning::ReflexionMemory.new(path), key: "task:1")
      assert_equal ["lesson one"], second.meta[:reflections],
                   "second run must start from the stored failure memory"
      assert_equal "fixed", second.answer
      assert_equal ["lesson one"], first.meta[:reflections]
    end
  end

  def test_self_refine_accepts_early_and_revises_on_defects
    provider = ScriptedReasoningProvider.new(
      "draft v1",           # draft
      "ACCEPT\nfine",       # critique 1: accept immediately
      "draft v2",           # (unused)
      "listing defects"     # (unused)
    )
    result = Master::Reasoning.run(:self_refine, provider: provider, task: "write", max_iters: 3)
    assert result.ok?
    assert result.meta[:accepted]
    assert_equal 2, provider.calls.size, "ACCEPT must exit before revisions"
    assert_equal "draft v1", result.answer

    provider2 = ScriptedReasoningProvider.new(
      "draft v1",           # draft
      "defect: too vague",  # critique 1: revise
      "draft v2",           # revision 1
      "ACCEPT\nok now"      # critique 2: accept
    )
    result2 = Master::Reasoning.run(:self_refine, provider: provider2, task: "write", max_iters: 3)
    assert_equal "draft v2", result2.answer
    assert_equal 4, provider2.calls.size
  end

  def test_deterministic_runs_ruby_and_makes_no_model_calls
    provider = ScriptedReasoningProvider.new(fallback: "must not be called")
    result = Master::Reasoning.run(:deterministic, provider: provider, task: "2+2",
                                   block_call: -> { { ok: true, answer: "4", detail: "ruby addition" } })
    assert result.ok?
    assert_equal "4", result.answer
    assert_equal "ruby execution", result.meta[:evidence]
    assert_empty provider.calls
    failing = Master::Reasoning.run(:deterministic, provider: provider, task: "x",
                                    block_call: -> { { ok: false, answer: "boom" } })
    refute failing.ok?
    assert_raises(ArgumentError) do
      Master::Reasoning.run(:deterministic, provider: provider, task: "x")
    end
  end

  def test_chain_of_verification_passes_when_all_checks_agree
    provider = ScriptedReasoningProvider.new(
      "the draft",                        # draft
      "1. Is A true?\n2. Is B true?\n3. Is C true?", # derive checks
      "Yes", "Yes", "Yes",                # independent verification answers
      "corrected final"                   # (cross-checked revision still runs)
    )
    result = Master::Reasoning.run(:chain_of_verification, provider: provider, task: "q")
    assert_equal :pass, result.verdict
    assert_equal 3, result.meta[:total]
    assert_equal 3, result.meta[:agreement]
    assert_equal "corrected final", result.answer
  end

  def test_chain_of_verification_marks_revised_when_a_check_disagrees
    provider = ScriptedReasoningProvider.new(
      "the draft",
      "1. Is A true?\n2. Is B true?",
      "Yes", "No",
      "revised answer"
    )
    result = Master::Reasoning.run(:chain_of_verification, provider: provider, task: "q")
    assert_equal :revised, result.verdict
    assert_equal 1, result.meta[:agreement]
  end

  def test_counterexamples_are_independently_cross_examined
    candidate = "A four-line file satisfies the file condition but violates the three-line claim."
    provider = ScriptedReasoningProvider.new(candidate, "Yes, the example contradicts the claim.")
    result = Master::Reasoning.run(:counterexamples, provider: provider,
                                   task: "Every file has exactly three lines.")
    assert_equal :revised, result.verdict
    assert_equal candidate, result.answer
    assert result.meta[:counterexample]
    assert_equal 2, provider.calls.size
    verification = provider.calls.last[:history].first[:content]
    assert_includes verification, "Every file has exactly three lines."
    assert_includes verification, candidate
    assert_equal %i[model model], result.steps.map(&:role)
  end

  def test_counterexamples_absence_and_rejection_stay_inconclusive
    absent = Master::Reasoning.run(:counterexamples,
                                   provider: ScriptedReasoningProvider.new("NONE"),
                                   task: "Every file has exactly three lines.")
    assert_equal :inconclusive, absent.verdict
    assert_nil absent.answer
    refute absent.meta[:counterexample]
    assert_includes absent.meta[:reason], "absence unproven"

    provider = ScriptedReasoningProvider.new("A disputed example.", "No, it does not meet the conditions.")
    rejected = Master::Reasoning.run(:counterexamples, provider: provider,
                                     task: "Every file has exactly three lines.")
    assert_equal :inconclusive, rejected.verdict
    assert_nil rejected.answer
    refute rejected.meta[:counterexample]
    assert_equal "A disputed example.", rejected.meta[:candidate]
  end

  def test_circular_reasoning_detects_indirect_and_self_reference_without_a_model
    provider = ScriptedReasoningProvider.new(fallback: "must not be called")
    premises = {
      "The plan is sound" => ["The conclusion follows from the plan"],
      "The conclusion follows from the plan" => ["The plan is sound"],
      "The evidence is complete" => ["The evidence is complete"]
    }
    result = Master::Reasoning.run(:circular_reasoning, provider: provider,
                                   task: "audit the argument", premises: premises)
    refute result.ok?
    assert_nil result.answer
    assert_equal [["The conclusion follows from the plan", "The plan is sound"],
                  ["The evidence is complete"]], result.meta[:cycles]
    assert_equal "deterministic premise graph", result.meta[:evidence]
    assert_empty provider.calls
    assert_empty result.steps
  end

  def test_circular_reasoning_accepts_only_acyclic_complete_premise_graphs
    provider = ScriptedReasoningProvider.new(fallback: "must not be called")
    result = Master::Reasoning.run(:circular_reasoning, provider: provider,
                                   task: "audit the argument",
                                   premises: { "Conclusion" => ["Observation"], "Observation" => [] })
    assert result.ok?
    assert_equal "audit the argument", result.answer
    assert_empty result.meta[:cycles]
    assert_equal "declared premise graph only", result.meta[:scope]
    assert_empty provider.calls

    error = assert_raises(ArgumentError) do
      Master::Reasoning.run(:circular_reasoning, provider: provider,
                            task: "audit the argument", premises: { "Conclusion" => ["Missing premise"] })
    end
    assert_includes error.message, "Missing premise"
  end

  def test_step_back_answers_from_an_abstraction
    provider = ScriptedReasoningProvider.new("the principle of least privilege", "grant only the needed scope")
    result = Master::Reasoning.run(:step_back, provider: provider, task: "how to scope a token?")
    assert result.ok?
    assert_equal 2, provider.calls.size
    assert_equal "the principle of least privilege", result.meta[:abstraction]
    assert_equal "grant only the needed scope", result.answer
    grounded = provider.calls.last[:history].first[:content]
    assert_includes grounded, "the principle of least privilege"
  end

  def test_analogical_retrieval_is_deterministic_and_maps_cases
    provider = ScriptedReasoningProvider.new("transfer the known fix")
    cases = [
      { name: "checkpoint", text: "durable preimage store before a risky write", outcome: "recovered" },
      { name: "ratchet", text: "metric that may fall and never rise", outcome: "held" }
    ]
    result = Master::Reasoning.run(:analogical, provider: provider, task: "risky write needs recovery",
                                   cases: cases)
    assert result.ok?
    assert_equal "checkpoint", result.meta[:retrieved].first[:name]
    assert_operator result.meta[:retrieved].first[:score], :>=, result.meta[:retrieved].last[:score]
    assert_includes provider.calls.last[:history].first[:content], "Case checkpoint"

    empty = Master::Reasoning.run(:analogical, provider: provider, task: "x", cases: [])
    refute empty.ok?
  end

  def test_counterfactual_flags_material_flips
    provider = ScriptedReasoningProvider.new("baseline holds", "the plan no longer holds", "outcome stays the same")
    result = Master::Reasoning.run(:counterfactual, provider: provider, task: "deploy",
                                   assumptions: ["the disk persists", "the network is up"])
    assert result.ok?
    assert_equal 3, provider.calls.size
    assert_equal ["the disk persists"], result.meta[:material_assumptions]
  end

  def test_process_supervision_fails_on_first_defective_step
    provider = ScriptedReasoningProvider.new("OK", "DEFECT step assumes the flag exists", "OK")
    result = Master::Reasoning.run(:process_supervision, provider: provider, task: "trace",
                                   steps: ["step one", "step two", "step three"])
    refute result.ok?
    assert_equal 2, result.meta[:first_defect]
    assert result.meta[:scores].first[:ok]
    refute result.meta[:scores][1][:ok]

    provider2 = ScriptedReasoningProvider.new("OK", "OK")
    passing = Master::Reasoning.run(:process_supervision, provider: provider2, task: "trace",
                                    steps: ["one", "two"])
    assert passing.ok?
    assert_nil passing.meta[:first_defect]
  end

  def test_adaptive_compute_stops_at_first_passing_tier
    provider = ScriptedReasoningProvider.new(fallback: "answer")
    result = Master::Reasoning.run(:adaptive_compute, provider: provider, task: "q",
                                   quality: ->(_a) { 0.9 })
    assert result.ok?
    assert_equal :single, result.meta[:tier]
    refute result.meta[:escalated]
    assert_equal 1, provider.calls.size
  end

  def test_adaptive_compute_escalates_until_threshold_met
    provider = ScriptedReasoningProvider.new(fallback: "FINAL: same")
    scores = [0.2, 0.5, 0.95]
    result = Master::Reasoning.run(:adaptive_compute, provider: provider, task: "q",
                                   quality: ->(_a) { scores.shift })
    assert result.ok?
    assert_equal :best_of_n, result.meta[:tier]
    assert result.meta[:escalated]
    assert_equal %i[single self_consistency best_of_n], result.meta[:ladder].map { |t| t[:tier] }
  end

  def test_adaptive_compute_fails_loudly_when_all_tiers_under_threshold
    provider = ScriptedReasoningProvider.new(fallback: "FINAL: same")
    result = Master::Reasoning.run(:adaptive_compute, provider: provider, task: "q",
                                   quality: ->(_a) { 0.1 })
    refute result.ok?
    assert_equal 3, result.meta[:ladder].size
    assert_includes result.meta[:reason], "all tiers under threshold"
  end

  def test_route_picks_the_best_measured_model
    result = Master::Reasoning.route(nil, scores: { "a:model" => 0.4, "b:model" => 0.8 })
    assert result.ok?
    assert_equal "b:model", result.answer
    assert_equal "measured scores", result.meta[:evidence]

    probed = Master::Reasoning.route(nil, probe: -> { { "x:1" => 1, "x:2" => 5 } })
    assert_equal "x:2", probed.answer

    assert_raises(ArgumentError) { Master::Reasoning.route(nil) }
    assert_raises(ArgumentError) { Master::Reasoning.route(nil, scores: {}) }
  end

  def test_result_ok_predicate_depends_on_verdict_only
    pass = Master::Reasoning::Result.new(strategy: :x, answer: "a", verdict: :pass, steps: [], meta: {})
    revised = Master::Reasoning::Result.new(strategy: :x, answer: "a", verdict: :revised, steps: [], meta: {})
    assert pass.ok?
    refute revised.ok?
  end
end
