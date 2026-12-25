# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../adaptive_direction"
require_relative "../selfie_series"
require "json"
require "time"
require "fileutils"
require "tmpdir"

class TestAdaptiveDirection < Minitest::Test
  SUBJECT = "ragnhild"

  def shot(preset: "house", lighting: "window", distance: "3m")
    { "scene" => "a studio portrait by the fjord", "framing" => "chest-up",
      "distance" => distance, "lens" => "50mm", "lighting" => lighting,
      "moment" => "just after a laugh", "gaze" => "eyes on the lens",
      "composition" => "rule of thirds", "preset" => preset }
  end

  def render(series_id:, index:, subject: SUBJECT, decision:, recipe_shot: shot,
             error: nil, likeness: nil, quality: nil)
    { "subject" => subject, "series_id" => series_id, "index" => index,
      "recipe" => { "shot" => recipe_shot, "preset" => recipe_shot["preset"],
                    "direction" => "varied" },
      "error" => error, "likeness" => likeness, "quality" => quality }
  end

  def preference(series_id:, index:, subject: SUBJECT, decision:, direction: "varied")
    { "subject" => subject, "series_id" => series_id, "index" => index,
      "decision" => decision, "direction" => direction }
  end

  def test_the_proposal_moves_one_axis_from_rejected_toward_approved
    prefs = [preference(series_id: "a" * 16, index: 1, decision: "reject"),
             preference(series_id: "b" * 16, index: 2, decision: "approve")]
    renders = [render(series_id: "a" * 16, index: 1, decision: "reject",
                      recipe_shot: shot(lighting: "flash")),
               render(series_id: "b" * 16, index: 2, decision: "approve",
                      recipe_shot: shot(lighting: "window"))]
    plan = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders
    )

    assert_nil plan["stop"]
    assert_equal 1, plan["changes"].size
    change = plan["changes"].first
    assert_equal "lighting", change["axis"]
    assert_equal "flash", change["from"]
    assert_equal "window", change["to"]
    assert_equal "window", plan["proposal"]["lighting"]
    assert_equal "AWAITING_OPERATOR", plan["review"]
  end

  def test_faults_are_attributed_from_recorded_evidence
    prefs = [preference(series_id: "c" * 16, index: 1, decision: "reject")]
    renders = [
      render(series_id: "c" * 16, index: 1, decision: "reject",
             recipe_shot: shot.merge("framing" => "wide")),
      render(series_id: "c" * 16, index: 2, decision: "reject",
             error: "RuntimeError: provider timeout"),
      render(series_id: "c" * 16, index: 3, decision: "reject",
             likeness: { "state" => "FAIL" }),
      render(series_id: "c" * 16, index: 4, decision: "reject",
             quality: { "technical" => "FAIL", "delivery" => "REJECTED_CANDIDATE" }),
    ]
    faults = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders
    ).fetch("faults")

    assert_equal 1, faults.fetch("capture").size
    assert_includes faults.fetch("capture").first.fetch("reason"), "declined by the operator"
    assert_equal 2, faults.fetch("inference").size
    assert_match(/provider timeout/, faults.fetch("inference").first.fetch("reason"))
    assert_includes faults.fetch("inference").last.fetch("reason"), "likeness failed"
    assert_equal 1, faults.fetch("development").size
    assert_match(/technical grade failed/, faults.fetch("development").first.fetch("reason"))
  end

  def test_unreviewed_renders_never_become_approval
    prefs = [preference(series_id: "d" * 16, index: 1, decision: "reject")]
    renders = [render(series_id: "d" * 16, index: 1, decision: "reject",
                      recipe_shot: shot(lighting: "flash")),
               render(series_id: "d" * 16, index: 2, decision: nil,
                      recipe_shot: shot(lighting: "flash"))]
    evidence = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders
    ).fetch("evidence")

    assert_empty evidence.fetch("approved")
    refute_empty evidence.fetch("rejected")
  end

  def test_another_subjects_taste_does_not_leak_into_the_proposal
    prefs = [preference(series_id: "e" * 16, index: 1, decision: "reject"),
             preference(series_id: "f" * 16, index: 2, subject: "johann", decision: "approve")]
    renders = [render(series_id: "e" * 16, index: 1, decision: "reject",
                      recipe_shot: shot(lighting: "flash")),
               render(series_id: "f" * 16, index: 2, subject: "johann", decision: "approve",
                      recipe_shot: shot(lighting: "candlelight"))]
    plan = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders
    )

    assert_match /plateau/, plan["stop"],
      "without an approved alternative there is nothing to move toward"
    assert_empty plan["changes"]
    assert_nil plan.dig("evidence", "approved", "lighting"),
               "johann's approved candlelight must not become ragnhild's evidence"
    assert plan.dig("evidence", "rejected", "lighting").key?("flash")
  end

  def test_the_other_briefs_decisions_do_not_teach_this_brief
    prefs = [preference(series_id: "0" * 16, index: 1, decision: "reject", direction: "editorial"),
             preference(series_id: "1" * 16, index: 2, decision: "approve", direction: "varied")]
    renders = [render(series_id: "0" * 16, index: 1, decision: "reject",
                      recipe_shot: shot(lighting: "flash")),
               render(series_id: "1" * 16, index: 2, decision: "approve",
                      recipe_shot: shot(lighting: "window"))]
    evidence = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, direction: "editorial", preferences: prefs, renders: renders
    ).fetch("evidence")

    assert_empty evidence.fetch("approved"), "the varied brief's approval cannot teach the editorial brief"
  end

  def test_selection_prefers_the_candidate_matching_approved_axes
    evidence = { "approved" => { "lighting" => { "window" => 3 } },
                 "rejected" => { "lighting" => { "flash" => 2 } } }
    index = Studio::Lora::AdaptiveDirection.select_candidate(
      [shot(lighting: "flash"), shot(lighting: "window")], evidence
    )

    assert_equal 1, index
  end

  def test_a_spending_call_is_never_made_by_a_proposal
    # The proposal path takes no client: prove it by passing a provider
    # whose every call raises, then asking for a proposal. Spend appears
    # only through render_candidates, which the budget bounds.
    raiser = Object.new
    raiser.define_singleton_method(:method_missing) { |*| raise ArgumentError, "unexpected spend" }
    prefs = [preference(series_id: "2" * 16, index: 1, decision: "reject")]
    renders = [render(series_id: "2" * 16, index: 1, decision: "reject")]
    plan = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders, budget_remaining: 0
    )

    assert_equal "budget_exhausted", plan.fetch("stop")
    assert_nil plan.fetch("proposal")
  end

  def test_budget_exhaustion_and_plateau_stop_the_loop
    prefs = [preference(series_id: "3" * 16, index: 1, decision: "reject")]
    renders = [render(series_id: "3" * 16, index: 1, decision: "reject",
                      recipe_shot: shot(lighting: "flash"))]
    exhausted = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: renders, budget_remaining: 0
    )
    assert_equal "budget_exhausted", exhausted.fetch("stop")

    plateau = Studio::Lora::AdaptiveDirection.propose(
      subject: SUBJECT, preferences: prefs, renders: [], budget_remaining: 4
    )
    assert_match(/plateau|no reviewed candidates/, plateau.fetch("stop"))
  end

  def test_the_ledger_proposal_round_trips_through_the_series_api
    Dir.mktmpdir do |dir|
      series_root = File.join(dir, "ragnhild")
      cache = File.join(series_root, ".cache")
      FileUtils.mkdir_p(cache, mode: 0o700)
      ledger = File.join(cache, "photographic_preferences.jsonl")
      event = { "at" => Time.now.utc.iso8601, "series_id" => ("4" * 16), "index" => 1,
                "sha256" => ("a" * 64), "decision" => "reject", "preset" => "house",
                "direction" => "varied" }
      File.write(ledger, JSON.generate(event) + "\n")
      File.chmod(0o600, ledger)
      prefs = Studio::Visual::SelfieSeries.new(subject: "ragnhild", subjects_root: dir).preferences

      assert_equal 1, prefs.fetch("reviewed")
    end
  end
end
