# frozen_string_literal: true

require_relative "helper"
require "date"
require_relative "../lib/master/standing_intents"

class TestStandingIntents < Minitest::Test
  def test_seed_ledger_loads_and_stays_pending_before_the_trigger
    data = Master::StandingIntents.load
    refute_empty data["intents"]
    states = Master::StandingIntents.evaluate(data: data, now: Date.new(2026, 12, 19), counts: ->(_s, _k) { 0 })
    assert states.all? { |_id, state| state == "pending" }
  end

  def test_count_trigger_fires_at_the_threshold
    states = evaluate_seed(counts: 10)
    assert_equal ["due"], states.map(&:last)
  end

  def test_below_the_threshold_stays_pending
    states = evaluate_seed(counts: 9)
    assert_equal ["pending"], states.map(&:last)
  end

  def test_expiry_marks_a_pending_intent_expired
    states = evaluate_intent(expiry: "2026-12-18", now: Date.new(2026, 12, 19))
    assert_equal ["expired"], states.map(&:last)
  end

  def test_expiry_on_the_day_is_not_yet_expired
    states = evaluate_intent(expiry: "2026-12-19", now: Date.new(2026, 12, 19))
    assert_equal ["due"], states.map(&:last)
  end

  def test_done_intents_stay_done_past_expiry
    states = evaluate_intent(expiry: "2026-12-18", state: "done", now: Date.new(2026, 12, 19))
    assert_equal ["done"], states.map(&:last)
  end

  def test_cooldown_rests_a_recently_fired_intent
    states = evaluate_intent(last_fired: "2026-12-15", cooldown_days: 7, now: Date.new(2026, 12, 19))
    assert_equal ["pending"], states.map(&:last)
  end

  def test_cooldown_passes_and_the_intent_fires_again
    states = evaluate_intent(last_fired: "2026-12-10", cooldown_days: 7, now: Date.new(2026, 12, 19))
    assert_equal ["due"], states.map(&:last)
  end

  def test_unknown_state_is_refused
    data = valid_document
    data["intents"].first["state"] = "maybe"
    error = assert_raises(Master::StandingIntents::Error) { Master::StandingIntents.validate_document!(data) }
    assert_match(/unknown state/, error.message)
  end

  def test_duplicate_ids_are_refused
    data = valid_document
    data["intents"] << Marshal.load(Marshal.dump(data["intents"].first))
    error = assert_raises(Master::StandingIntents::Error) { Master::StandingIntents.validate_document!(data) }
    assert_match(/duplicate ids/, error.message)
  end

  def test_unknown_trigger_kind_is_refused
    data = valid_document
    data["intents"].first["trigger"] = { "kind" => "vibes" }
    error = assert_raises(Master::StandingIntents::Error) { Master::StandingIntents.validate_document!(data) }
    assert_match(/unknown trigger kind/, error.message)
  end

  def test_non_mapping_document_is_refused
    error = assert_raises(Master::StandingIntents::Error) { Master::StandingIntents.validate_document!(nil) }
    assert_match(/expected a mapping/, error.message)
  end

  def test_unimplemented_trigger_kind_refuses_instead_of_staying_pending
    data = valid_document
    data["trigger_kinds"] << "event"
    data["intents"].first["trigger"] = { "kind" => "event" }
    error = assert_raises(Master::StandingIntents::Error) do
      Master::StandingIntents.evaluate(data: data, now: Date.new(2026, 12, 19), counts: ->(_s, _k) { 10 })
    end
    assert_match(/no evaluator for trigger kind/, error.message)
  end

  def test_non_array_intents_is_refused
    data = valid_document
    data["intents"] = "not-a-sequence"
    error = assert_raises(Master::StandingIntents::Error) { Master::StandingIntents.validate_document!(data) }
    assert_match(/must be sequences/, error.message)
  end

  private

  def evaluate_seed(counts:)
    data = Master::StandingIntents.load
    Master::StandingIntents.evaluate(data: data, now: Date.new(2026, 12, 19), counts: ->(_s, _k) { counts })
  end

  def evaluate_intent(now:, counts: ->(_s, _k) { 10 }, **overrides)
    data = valid_document
    intent = data["intents"].first
    overrides.each { |field, value| intent[field.to_s] = value }
    Master::StandingIntents.evaluate(data: data, now: now, counts: counts)
  end

  def valid_document
    {
      "schema" => 1,
      "states" => %w[pending due done expired cancelled],
      "trigger_kinds" => %w[time count],
      "intents" => [{
        "id" => "fixture-intent",
        "obligation" => "Do the fixture thing.",
        "trigger" => { "kind" => "time", "at" => "2026-12-01" },
        "expiry" => nil,
        "cooldown_days" => nil,
        "state" => "pending",
        "source" => "fixture",
      }],
    }
  end
end
