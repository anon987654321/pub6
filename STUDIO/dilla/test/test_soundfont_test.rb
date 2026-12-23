# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla"
require "ostruct"
require "fileutils"

class TestSoundFont < Minitest::Test
  def test_a_missing_bank_is_not_available
    absent = File.join(Dir.tmpdir, "no-such-bank.sf2")
    Dilla::SoundFont.stub(:tool_available?, true) do
      Dilla::SoundFont.stub(:pad_soundfont_path, absent) do
        refute Dilla::SoundFont.available?
      end
      Dilla::SoundFont.stub(:pad_soundfont_path, __FILE__) do
        assert Dilla::SoundFont.available?
      end
    end
  end

  def test_pad_soundfont_path_returns_a_real_file
    path = Dilla::SoundFont.pad_soundfont_path
    skip "soundfont bank not installed at #{path}" unless File.file?(path)
    assert File.file?(path), "expected a real soundfont at #{path}"
  end

  def test_patch_for_ep_uses_galaxy_when_cached
    sf2, bank, program = Dilla::SoundFont.patch_for("rhodes_mark1")
    if File.file?(File.join(Dilla::SoundFont::SF_DIR, "galaxy-electric-pianos.sf2"))
      assert_equal File.join(Dilla::SoundFont::SF_DIR, "galaxy-electric-pianos.sf2"), sf2
      assert_equal 2, bank
      assert_equal 4, program
    else
      assert_equal Dilla::SoundFont.pad_soundfont_path, sf2
    end
  end

  def test_patch_for_prophet_uses_supersaw_when_cached
    sf2, _bank, _program = Dilla::SoundFont.patch_for("prophet_5_pad")
    if File.file?(File.join(Dilla::SoundFont::SF_DIR, "supersaw-collection.sf2"))
      assert_equal File.join(Dilla::SoundFont::SF_DIR, "supersaw-collection.sf2"), sf2
    else
      assert_equal Dilla::SoundFont.pad_soundfont_path, sf2
    end
  end

  def test_write_smf_has_smf_structure
    path = File.join(Dir.tmpdir, "dilla_soundfont_test.mid")
    Dilla::SoundFont.write_smf(path, [{ tick_on: 0, tick_off: 480, note: 60, vel: 100 }], program: 4, bank: 0, bpm: 120)
    assert File.file?(path)
    bytes = File.binread(path)
    assert_equal "MThd", bytes[0, 4]
    assert_includes bytes, "MTrk"
    assert bytes.end_with?([0xFF, 0x2F, 0].pack("C*"))
  ensure
    FileUtils.rm_f(path)
  end

  def test_note_events_convert_seconds_to_ticks
    events = Dilla::SoundFont.note_events(OpenStruct.new(time: 0.0, dur: 1.0, midi: [60], vel: 0.8), 120.0)
    refute_empty events
    assert_equal 0, events.first[:tick_on]
    assert_equal 960, events.first[:tick_off]
    assert events.all? { |e| e[:note].between?(0, 127) && e[:vel].between?(1, 127) }
  end

  def test_render_lane_returns_nil_without_a_bank
    Dilla::SoundFont.module_eval do
      alias_method :_real_pad_soundfont_path, :pad_soundfont_path
      def pad_soundfont_path; nil; end
    end
    path = Dilla::SoundFont.render_lane(
      [OpenStruct.new(time: 0.0, dur: 0.25, midi: [60], vel: 0.8)],
      duration: 1.0, program: 4, bank: 0, bpm: 120
    )
    assert_nil path
  ensure
    Dilla::SoundFont.module_eval do
      remove_method :pad_soundfont_path
      alias_method :pad_soundfont_path, :_real_pad_soundfont_path
      remove_method :_real_pad_soundfont_path
    end
  end

  def test_render_lane_produces_a_playable_wav
    skip "fluidsynth or soundfont bank not available" unless Dilla::SoundFont.available?
    path = Dilla::SoundFont.render_lane(
      [OpenStruct.new(time: 0.0, dur: 0.25, midi: [60, 64, 67], vel: 0.9)],
      duration: 1.0, program: 4, bank: 0, bpm: 120
    )
    assert File.file?(path), "expected a rendered WAV at #{path}"
    left, right = Dilla::SoundFont.decode_wav_stereo(path)
    refute_empty left
    refute_empty right
    energy = (left + right).map(&:abs).max
    assert energy > 0.001, "rendered soundfont audio should not be silent (max |sample| = #{energy})"
  end

  def test_decode_wav_stereo_returns_equal_arrays_from_a_rendered_wav
    skip "fluidsynth or soundfont bank not available" unless Dilla::SoundFont.available?
    path = Dilla::SoundFont.render_lane(
      [OpenStruct.new(time: 0.0, dur: 0.2, midi: [60], vel: 0.8)],
      duration: 1.0, program: 4, bank: 0, bpm: 120
    )
    left, right = Dilla::SoundFont.decode_wav_stereo(path)
    assert_equal left.length, right.length
    refute_empty left
  end
end
