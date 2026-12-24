# frozen_string_literal: true

# The pocket battery: the performance engine's micro-timing is the reason a
# Dilla render leans — kicks late, snares early, hats under, and MPC swing
# sliding the off-16th toward the triplet. These are counted, not felt.
require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"

class TestDillaGroove < Minitest::Test
  def groove(swing: 54.0, profile: {}, performer: {})
    Dilla::Groove.new(bpm: 90, swing: swing, profile: profile, performer: performer)
  end

  # DILLA rig key hit_microtiming: the lane nudges are the documented pocket —
  # the kick leans late, the snare leans early, hats and ghosts sit around it.
  # The sequencer drives nudge with string lanes and converts to a symbol only
  # at the Event, so the strings are the real contract.
  def test_the_pocket_nudges_kick_late_and_snare_early
    g = groove

    assert_operator g.nudge("kick"), :>, 0.0, "the kick leans late"
    assert_operator g.nudge("snare"), :<, 0.0, "the snare leans early"
    assert_operator g.nudge("hat"), :<, 0.0, "hats sit under the pocket"
    assert_operator g.nudge("ghost"), :>, 0.0, "ghosts lean late"
    assert_operator g.nudge("ghost").abs, :<, g.nudge("kick").abs,
                 "ghosts lean less than the kick"
    assert_operator g.nudge("ride"), :==, 0.0, "an unprofiled lane stays on the grid"
  end

  # The profile owns the pocket, the performer scales it: an override is
  # respected and a positive kick_bias leans the kick further late.
  def test_profile_overrides_and_performer_bias_scale_the_nudge
    g = groove(profile: { "nudge" => { "kick" => 5.0 } }, performer: { "kick_bias" => 1.0 })

    assert_in_delta 10.0, g.nudge("kick"), 1e-9,
                    "5.0 * (1 + 1.0): the profile's own nudge, scaled by the performer"
    assert_operator groove.nudge(:kick), :>, groove(performer: { "kick_bias" => 0.5 }).nudge(:kick) - 1e-9
  end

  # DILLA swing is MPC swing: 50 percent is the straight grid, 66 percent is
  # the triplet slide, everything between is monotone, and past 66 it clamps.
  # A profile may give a lane its own MPC percentage. The hat can lean further
  # than the snare without moving the kick, and an unlisted lane keeps the
  # piece's global swing.
  def test_swing_can_differ_by_lane
    profile = { "swing_by_lane" => { "hat" => 60.0, "snare" => 52.0 } }
    g = groove(swing: 54.0, profile: profile)

    assert_operator g.swing_delay_s("hat"), :>, g.swing_delay_s("snare"),
                    "the hat's 60 percent leans further than the snare's 52"
    assert_in_delta g.swing_delay_s, g.swing_delay_s("kick"), 1e-9,
                    "an unlisted lane keeps the global swing"
    assert_in_delta g.swing_delay_s("hat"), g.swing_delay_s(:hat), 1e-9,
                    "the lane may arrive as a string or a symbol"
  end

  def test_mpc_swing_slides_the_off_sixteenth_to_the_triplet
    straight = groove(swing: 50.0)
    triplet = groove(swing: 66.0)
    pocket = groove(swing: 54.0)

    assert_equal 0.0, straight.swing_delay_s, "50 percent does not move the grid"
    assert_operator pocket.swing_delay_s, :>, 0.0,
                    "54 percent leans off the grid"
    assert_operator pocket.swing_delay_s, :<, triplet.swing_delay_s,
                    "the document: 54 is the pocket between straight and triplet"
    assert_in_delta((2.0 / 3.0 - 0.5) * triplet.eighth_s, triplet.swing_delay_s, 1e-9,
                    "66 percent is the triplet position")
    assert_operator groove(swing: 90.0).swing_delay_s, :==, triplet.swing_delay_s,
                    "the extreme clamps at the triplet, it cannot over-lean"
    assert_operator groove(swing: 20.0).swing_delay_s, :==, 0.0,
                    "past the straight side there is nothing to un-lean"
  end

  def sequencer(profile = {})
    Dilla::Sequencer.new(progress: {}, groove: groove(profile: profile), drums: {},
                         rig: {}, rng: Dilla::Rng.new(91), performer: {})
  end

  def test_rendered_event_clock_keeps_the_lane_offsets
    engine = sequencer("spread_ms" => 0.0, "swing_by_lane" => { "hat" => 60.0 })
    { "kick" => 16, "snare" => -11, "hats" => -5 }.each do |lane, ms|
      event = engine.send(:drum_hit, 0, 2, lane, 0.75)
      assert_in_delta 2 * groove.sixteenth_s + ms / 1000.0, event.time, 1e-8
    end
    hat = engine.send(:drum_hit, 0, 3, "hats", 0.75)
    assert_in_delta 3 * groove.sixteenth_s + groove(swing: 60).swing_delay_s("hat") - 0.005, hat.time, 1e-8
  end

  def test_ghosts_lead_the_parent_and_never_precede_zero
    engine = sequencer("ghost_notes" => true)
    %i[snare hats kick].each do |lane|
      originals = Array.new(100) { |i| Dilla::Event.new(i.to_f, 0.0, lane, nil, 0.8, nil) }
      events = originals.dup
      engine.send(:append_ghost_notes, events)
      assert_equal originals, events.first(100)
      ghosts = events.drop(100)
      if lane == :kick
        assert_empty ghosts
        next
      end
      refute_empty ghosts
      ghosts.each do |hit|
        assert_equal(lane == :snare ? :ghost : :hats, hit.lane)
        assert_operator hit.time, :>=, 0
        assert_operator hit.vel, :<, 0.8
        next if hit.time.zero?

        assert_includes 0.10..0.22, (hit.time.ceil - hit.time) / groove.sixteenth_s
      end
    end
  end
end

class TestDillaCorrelatedDynamics < Minitest::Test
  # The same lane and phrase share a velocity lean; adjacent phrases move
  # gradually instead of jumping. Random timing must not destroy the pocket.
  def test_velocity_drift_is_shared_within_a_phrase_and_gradual_between_phrases
    a = Dilla.velocity_drift("kick", 0)
    b = Dilla.velocity_drift("kick", 1)
    assert_in_delta a, b, 1e-9, "both bars belong to the same two-bar phrase"

    c = Dilla.velocity_drift("kick", 2)
    assert_in_delta a, c, 0.01, "the next phrase leans only slightly differently"
    assert_operator c, :<, 0.05
    assert_operator c, :>, -0.05
  end

  def test_lanes_do_not_share_one_velocity_wave
    refute_in_delta Dilla.velocity_drift("kick", 0), Dilla.velocity_drift("snare", 0), 0.005
  end

  def test_closed_hat_at_an_open_hat_onset_is_masked
    events = [
      Dilla::Event.new(0.0, 0.0, :open_hat, nil, 0.6, nil),
      Dilla::Event.new(0.1, 0.0, :hats, nil, 0.5, nil),
      Dilla::Event.new(0.5, 0.0, :hats, nil, 0.5, nil)
    ]
    kept = Dilla.suppress_hat_overlap(events, 0.4)

    assert_equal [0.0, 0.5], kept.map(&:time)
    assert_equal :open_hat, kept.first.lane
  end

  def test_the_next_hat_in_the_pattern_survives
    events = [Dilla::Event.new(0.0, 0.0, :open_hat, nil, 0.6, nil),
              Dilla::Event.new(0.6, 0.0, :hats, nil, 0.5, nil)]
    assert_equal 2, Dilla.suppress_hat_overlap(events, 0.4).size
  end

  # The atmospheric study pocket is a softer relative of the classic one: the
  # snare leans less early, the kick less late, the spread is wider (more
  # breathing) and nothing is degraded. Its numbers are authored, not measured,
  # and the profile must say so.
  def test_the_afta_breath_pocket_is_softer_than_the_classic_one
    pockets = Dilla.catalogue.fetch("groove_profiles")
    soft = pockets.fetch("afta_breath")
    classic = pockets.fetch("dilla_classic")

    assert_operator soft.dig("nudge", "snare").abs, :<, classic.dig("nudge", "snare").abs
    assert_operator soft.dig("nudge", "kick"), :<, classic.dig("nudge", "kick")
    assert_operator soft.fetch("spread_ms"), :>=, classic.fetch("spread_ms")
    assert_equal false, soft.fetch("degrade")
    assert_match(/not measurements|no imitation/, soft.fetch("comment"))
  end
end
