# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require "json"
require "open3"

# dilla.html carries its techno knowledge in TECHNO_STYLES: one grid per subgenre
# with the tempo window the records sit in. This test evaluates that table from the
# page and holds each grid to the rules a techno programmer would check by ear:
# where the kick, clap, open hat and bass sit, and when swing is allowed.
class TestTechnoGrids < Minitest::Test
  HTML = File.expand_path("../dilla.html", __dir__)
  BEATS = [0, 4, 8, 12].freeze
  OFFBEATS = [2, 6, 10, 14].freeze
  BACKBEAT = [4, 12].freeze
  # Subgenre => the tempo window it keeps (BPM).
  WINDOWS = {
    "techno-detroit" => 126..138, "techno-berlin" => 130..140, "techno-rolling" => 138..148,
    "techno-dub" => 116..126, "techno-minimal" => 122..130, "techno-acid" => 124..134,
    "techno-schranz" => 148..162
  }.freeze
  # Kicks between the beats belong to these two only.
  KICKS_BETWEEN = %w[techno-rolling techno-schranz].freeze
  # Swing is the groove only in these.
  SWUNG = %w[techno-dub techno-minimal].freeze
  # These swap the clap for rims or a snare.
  CLAPLESS = %w[techno-dub techno-minimal techno-schranz].freeze

  def source = @source ||= File.read(HTML, encoding: "UTF-8")

  def styles
    @styles ||= begin
      block = source[/const TECHNO_STYLES=\[.*?\n\];/m] or flunk "TECHNO_STYLES is missing from dilla.html"
      out, status = Open3.capture2("node", "-e", "#{block}\nconsole.log(JSON.stringify(TECHNO_STYLES));")
      assert status.success?, "node could not evaluate TECHNO_STYLES"
      JSON.parse(out).to_h { |style| [style.fetch("id"), style] }
    end
  end

  def lane(id, name) = styles.fetch(id).fetch("grid").fetch(name)

  def test_every_subgenre_is_present_with_a_window
    assert_equal WINDOWS.keys.sort, styles.keys.sort
    WINDOWS.each do |id, window|
      low, high = styles[id]["bpm"]
      assert window.cover?(low) && window.cover?(high), "#{id} tempo #{low}-#{high} leaves #{window}"
    end
  end

  def test_each_grid_has_sixteen_steps_in_all_five_lanes
    styles.each_key do |id|
      %w[k s c h o].each do |name|
        row = lane(id, name)
        assert_equal 16, row.size, "#{id} #{name}"
        assert row.all? { |hit| hit.between?(0, 1) }, "#{id} #{name} velocity out of range"
      end
    end
  end

  def test_the_kick_lands_on_all_four_beats
    styles.each_key do |id|
      BEATS.each { |step| assert_operator lane(id, "k")[step], :>=, 0.85, "#{id} kick missing at step #{step}" }
    end
  end

  def test_only_rolling_and_schranz_kick_between_the_beats
    styles.each_key do |id|
      between = (0..15).to_a - BEATS
      loud = between.select { |step| lane(id, "k")[step] > 0.3 }
      if KICKS_BETWEEN.include?(id)
        refute_empty loud, "#{id} should roll between the beats"
      else
        assert_empty loud, "#{id} has kicks at #{loud}"
      end
    end
  end

  def test_the_open_hat_sits_on_the_offbeat_and_nowhere_else_loud
    styles.each_key do |id|
      row = lane(id, "o")
      stray = (0..15).to_a - OFFBEATS
      assert stray.all? { |step| row[step] <= 0.4 }, "#{id} open hat lands off the offbeat"
    end
    %w[techno-detroit techno-berlin techno-acid].each do |id|
      assert OFFBEATS.all? { |step| lane(id, "o")[step] >= 0.6 }, "#{id} open hat should ride every offbeat"
    end
  end

  def test_beats_two_and_four_carry_a_clap_or_a_snare_except_where_rims_take_over
    styles.each_key do |id|
      back = BACKBEAT.map { |step| [lane(id, "c")[step], lane(id, "s")[step]].max }
      if CLAPLESS.include?(id)
        assert lane(id, "c").all?(&:zero?), "#{id} should hold no clap" unless id == "techno-schranz"
      else
        assert back.all? { |hit| hit >= 0.8 }, "#{id} backbeat is weak: #{back}"
      end
    end
    assert BACKBEAT.all? { |step| lane("techno-schranz", "s")[step] >= 0.8 }, "schranz hammers a snare on 2 and 4"
  end

  def test_hats_play_sixteenths_and_accent_the_a_of_the_beat
    (styles.keys - %w[techno-schranz techno-dub]).each do |id|
      row = lane(id, "h")
      accented = [3, 7, 11, 15].map { |step| row[step] }
      plain = [1, 5, 9, 13].map { |step| row[step] }
      next if id == "techno-rolling"

      assert_operator accented.sum, :>=, plain.sum, "#{id} should accent the a of each beat"
    end
    assert_operator lane("techno-rolling", "h").count { |hit| hit > 0 }, :==, 16, "rolling plays every sixteenth"
  end

  def test_the_bass_answers_the_open_hat
    %w[techno-detroit techno-berlin techno-acid techno-rolling].each do |id|
      steps = styles[id]["bass"].map(&:first)
      assert (OFFBEATS - steps).empty?, "#{id} bass should sit on every offbeat; it misses #{OFFBEATS - steps}"
      assert (BEATS & steps).empty?, "#{id} bass must leave the beats to the kick"
    end
  end

  def test_swing_belongs_to_dub_and_minimal_only
    styles.each do |id, style|
      if SWUNG.include?(id)
        assert_operator style["swing"], :>, 0, "#{id} needs its shuffle"
      else
        assert_equal 0, style["swing"], "#{id} is machine straight"
      end
    end
  end

  def test_the_page_wires_every_grid_into_the_menu_and_the_desk
    assert_includes source, "...TECHNO_STYLES.map(style=>({n:style.n"
    assert_includes source, "...TECHNO_STYLES.map(style=>style.id)]", "isTechno must know the new grids"
    assert_includes source, "swing:TECHNO_SWING[style.d]??0", "styleDesk must keep dub and minimal swing"
    assert_includes source, "(TECHNO_SWING[pat_.d]??0)", "Generate must keep dub and minimal swing"
  end

  def test_the_909_voices_are_built_from_squares_and_a_banded_clap
    assert_includes source, "[205.3,304.4,369.6,522.7,540,800]", "the 909 hat is six square oscillators"
    assert_includes source, "const clapEnvelope=", "the 909 clap is bursts then a tail"
  end
end
