# frozen_string_literal: true

require "test_helper"

class PlaylistBergenManifestTest < ActiveSupport::TestCase
  test "loads youtube tracks from manifest" do
    tracks = Brgen::PlaylistBergenManifest.youtube_tracks

    assert_operator tracks.size, :>=, 10
    dilla = tracks.find { |t| t[:title] == "Microphone Master" }
    assert_equal "9EGHwkDix78", dilla[:id]
    assert_equal "J Dilla", dilla[:artist]
  end

  test "preserves all 35 selected archive tracks and their original order" do
    tracks = Brgen::PlaylistBergenManifest.curated_tracks
    expected_files = %w[
      j_dilla-players_second_version.mp3 johann-amiga.mp3 johann-playlist_bergen_1.mp3
      johann-rauingar.mp3 haisam_and_johann-pb1.mp3 mike_t_and_johann-alt_kan_skje.mp3
      jan_hakim_and_johann-stailings_a.mp3 jan_hakim_and_johann-stailings_b.mp3
      johann-lofi.mp3 angelo_reira_and_johann-sandviken_hotell_a.mp3
      angelo_reira_and_johann-sandviken_hotell_b.mp3 whyppedcream-hemmelig_3.mp3
      whyppedcream-hemmelig_2.mp3 whyppedcream-hemmelig_1.mp3 whyppedcream-medium.mp3
      whyppedcream-heavy.mp3 whyppedcream-regular.mp3 whyppedcream-light.mp3
      chase_swayze-concrete_street.mp3 chase_swayze-greenery.mp3 chase_swayze-shit_is_real.mp3
      chase_swayze-scott_free.mp3 chase_swayze-living_daylights.mp3 chase_swayze-chilly.mp3
      chase_swayze-revenge.mp3 chase_swayze-ants.mp3 chase_swayze-underated.mp3
      chase_swayze-jimmy_johnson.mp3 chase_swayze-eleven.mp3 chase_swayze-unobtanium.mp3
      chase_swayze-sardines.mp3 chase_swayze-cinnamonsistagirl.mp3 chase_swayze-hannah.mp3
      chase_swayze-ijustwannafucku.mp3 chase_swayze-strange.mp3
    ]

    assert_equal 35, tracks.size
    assert_equal (1..35).to_a, tracks.map { |row| row["ordinal"] }
    assert_equal expected_files, tracks.map { |row| row["source_file"] }
    assert_equal "J Dilla", tracks.first["artist"]
    assert_equal "Players (Second Version)", tracks.first["title"]
    assert_equal "Strange", tracks.last["title"]
  end

  test "loads the operator's whyp.it uploads with the token the embed needs" do
    tracks = Brgen::PlaylistBergenManifest.whyp_tracks

    assert_equal 12, tracks.size
    assert tracks.all? { |t| t[:whyp_id].present? && t[:whyp_token].present? }
    assert_equal tracks.size, tracks.map { |t| t[:id] }.uniq.size, "each whyp row has its own queue id"
    assert_includes tracks.map { |t| t[:title] }, "PLAYLIST BERGEN #1"
  end
end
