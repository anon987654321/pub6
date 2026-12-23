# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"
require_relative "../../repligen/test/minitest_helper"
require_relative "../dilla_v2"

class TestDillaV2 < Minitest::Test
  def test_exact_id_and_one_based_number_select_the_same_progression
    first = DillaV2::DATA.fetch("progressions").first
    assert_same first, DillaV2.select_progression("1")
    assert_same first, DillaV2.select_progression(first.fetch("id"))
    %w[typo 0 -1 1junk 99999].each do |id|
      assert_raises(ArgumentError) { DillaV2.select_progression(id) }
    end
  end

  def test_cli_refuses_invalid_inputs_without_a_wav
    Dir.mktmpdir do |dir|
      [
        ["--progression", "typo"], ["--bars", "0"], ["--bars", "129"],
        ["--bpm", "0"], ["--bpm", "201"], ["--kit", "comment"],
        ["--drums", "comment"], ["--groove", "comment"], ["surplus"]
      ].each do |args|
        _, error, status = cli(*args, "--out", File.join(dir, "take.wav"))
        assert_equal 3, status.exitstatus
        assert_includes error, "REFUSED"
      end
      assert_empty Dir.children(dir)
    end
  end

  def test_existing_regular_and_dangling_link_destinations_are_untouched
    Dir.mktmpdir do |dir|
      file = File.join(dir, "existing.wav")
      missing = File.join(dir, "missing.wav")
      link = File.join(dir, "link.wav")
      File.binwrite(file, "original")
      File.symlink(missing, link)
      [file, link].each do |path|
        _, error, status = cli("--out", path)
        assert_equal 3, status.exitstatus
        assert_includes error, "File exists"
      end
      assert_equal "original", File.binread(file)
      assert_equal missing, File.readlink(link)
      refute_path_exists missing
    end
  end

  def test_publication_never_clobbers_a_concurrent_writer
    Dir.mktmpdir do |dir|
      path = File.join(dir, "take.wav")
      assert_raises(Errno::EEXIST) do
        DillaV2.write_new_wav(path) do
          File.binwrite(path, "winner")
          "loser"
        end
      end
      assert_equal "winner", File.binread(path)
      assert_equal ["take.wav"], Dir.children(dir)
    end
  end

  def test_cli_renders_a_complete_stereo_wav
    Dir.mktmpdir do |dir|
      path = File.join(dir, "take.wav")
      output, error, status = cli("--progression", "1", "--bars", "1", "--out", path)
      assert status.success?, error
      assert_includes output, DillaV2.select_progression("1").fetch("id")
      wav = File.binread(path)
      assert_equal "RIFF", wav.byteslice(0, 4)
      assert_equal "WAVE", wav.byteslice(8, 4)
      assert_equal [1, 2, 44_100], wav.byteslice(20, 8).unpack("vvV")
      assert_equal wav.bytesize - 44, wav.byteslice(40, 4).unpack1("V")
      assert_equal ["take.wav"], Dir.children(dir)
    end
  end

  # The bass once computed its envelope and rendered without it, so each note
  # started at full level and stopped on a click.
  def test_bass_notes_rise_and_die_with_their_envelope
    renderer = DillaV2::Renderer.new(DillaV2.select_progression("1"),
                                     { bars: 1, seed: 1, drums: "dilla_shadow_full", groove: "dilla_shadow", kit: "kit_dust" })
    music = DillaV2::Buffer.new(1.0)
    renderer.instance_variable_set(:@music, music)
    renderer.send(:bass, 0, 36, 1.0)
    count = (0.55 * DillaV2::SR).to_i
    peak = ->(from, to) { music.left[from...to].map(&:abs).max }

    assert_operator peak.call(count - 20, count), :<, 0.02 * peak.call(0, count)
    assert_operator peak.call(count * 3 / 4, count), :<, 0.5 * peak.call(0, count / 4)
  end

  private

  def cli(*args)
    Open3.capture3(RbConfig.ruby, File.expand_path("../dilla_v2.rb", __dir__), *args)
  end
end
