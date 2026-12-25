# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../contact_sheet"
require "fileutils"
require "tmpdir"

class TestContactSheet < Minitest::Test
  def sitting(path, dhash: nil, preset: "house", original: nil)
    { "path" => path, "dhash" => dhash,
      "recipe" => { "preset" => preset, "direction" => "varied" },
      "capture_original" => original }
  end

  # A deterministic mock council: records every call, answers round one
  # with observations, round two with scripted votes.
  def mock_council(votes:)
    calls = []
    critic = lambda do |phase, role, payload|
      calls << [phase, role, payload.keys]
      case phase
      when :observe then "observed by #{role}"
      when :vote then { "selection" => votes.fetch(role), "reason" => "cites the sheet" }
      end
    end
    [critic, calls]
  end

  def test_redundant_frames_are_rejected_before_the_council_speaks
    kept, redundant = Studio::Lora::ContactSheet.reject_redundant(
      [sitting("/tmp/a.png", dhash: "00000000000000ff"),
       sitting("/tmp/b.png", dhash: "00000000000000f8"),
       sitting("/tmp/c.png", dhash: "f0f0f0f0f0f0f000")], 5
    )

    assert_equal ["/tmp/a.png", "/tmp/c.png"], kept.map { |row| row["path"] }
    assert_equal ["/tmp/b.png"], redundant.map { |row| row["path"] }
  end

  def test_developed_takes_pair_with_their_own_originals
    pairs = Studio::Lora::ContactSheet.original_pairs(
      [sitting("/tmp/a.png", original: "/tmp/raw/a.jpg"),
       sitting("/tmp/b.png")]
    )

    assert_equal "/tmp/raw/a.jpg", pairs.first.fetch("original")
    assert_equal "paired", pairs.first.fetch("original_state")
    assert_equal "missing", pairs.last.fetch("original_state")
  end

  def test_silver_grades_verify_from_recipes_and_missing_are_recorded
    grades = Studio::Lora::ContactSheet.verify_grades(
      [sitting("/tmp/a.png", preset: "silver_presence"),
       sitting("/tmp/b.png", preset: "house")]
    )

    assert_equal %w[silver_presence], grades.fetch("verified")
    assert_equal %w[silver_depth chromatic_restraint], grades.fetch("missing")
  end

  def test_ballots_are_reciprocal_and_see_the_peers_observations
    votes = { "architect" => "/tmp/a.png", "critic" => "/tmp/a.png", "editor" => "/tmp/a.png" }
    council, calls = mock_council(votes: votes)
    sittings = [sitting("/tmp/a.png", dhash: "00000000000000ff", original: "/tmp/raw/a.jpg")]
    sheet = Studio::Lora::ContactSheet.review(sittings: sittings, critic: council)

    observe_calls = calls.select { |phase, _, _| phase == :observe }
    vote_calls = calls.select { |phase, _, _| phase == :vote }
    assert_equal %w[architect critic editor], observe_calls.map { |_, role, _| role }
    assert_equal %w[architect critic editor], vote_calls.map { |_, role, _| role }
    vote_calls.each do |_, role, payload|
      expected = (%w[architect critic editor] - [role]).sort
      assert_equal expected, payload.sort,
                   "#{role} must see exactly the other two roles' observations"
    end
    assert_equal "observed by architect", sheet.dig("ballots", "architect", "observation")
    assert_equal "/tmp/a.png", sheet.fetch("recommendation")
    assert_equal "AWAITING_OPERATOR", sheet.fetch("review")
  end

  def test_disagreement_leaves_the_selection_with_the_operator
    votes = { "architect" => "/tmp/a.png", "critic" => "/tmp/c.png", "editor" => "/tmp/a.png" }
    council, = mock_council(votes: votes)
    sittings = [sitting("/tmp/a.png", dhash: "00000000000000ff"),
                sitting("/tmp/c.png", dhash: "f0f0f0f0f0f0f000")]
    sheet = Studio::Lora::ContactSheet.review(sittings: sittings, critic: council)

    assert_nil sheet.fetch("recommendation"), "a split council cannot pre-select for the operator"
    assert_equal "/tmp/a.png", sheet.dig("ballots", "architect", "selection")
    assert_equal "/tmp/c.png", sheet.dig("ballots", "critic", "selection")
    assert_equal "AWAITING_OPERATOR", sheet.fetch("review")
  end

  def test_a_recommendation_must_name_a_frame_on_the_sheet
    votes = { "architect" => "/tmp/gone.png", "critic" => "/tmp/gone.png", "editor" => "/tmp/gone.png" }
    council, = mock_council(votes: votes)
    sheet = Studio::Lora::ContactSheet.review(
      sittings: [sitting("/tmp/a.png", dhash: "00000000000000ff")], critic: council
    )

    assert_nil sheet.fetch("recommendation")
  end

  def test_review_without_paths_is_refused
    assert_raises(ArgumentError) do
      Studio::Lora::ContactSheet.review(sittings: [{ "dhash" => "00" }], critic: ->(*) { nil })
    end
  end
end
