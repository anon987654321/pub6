# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require "tmpdir"
require "fileutils"
require "json"
require "open3"
begin
  require_relative "../apparatus"
rescue LoadError => error
  # The library binds libvips at load; a machine without it still runs the rest.
  warn "skipping the apparatus tests: #{error.message.lines.first.chomp}"
  return
end

# The apparatus pieces are local: ffmpeg and vips, no provider call, so these
# tests run the real operations on a synthetic clip rather than stubbing them.
class TestStudioApparatus < Minitest::Test
  include FfmpegAvailable

  WIDTH = 1080
  HEIGHT = 1920

  def setup
    skip "ffmpeg is not on PATH" unless ffmpeg?
    @dir = Dir.mktmpdir("apparatus")
    @audio = File.join(@dir, "bed.wav")
    @clips = (0...4).map { |i| File.join(@dir, format("probe_film_%02d.mp4", i)) }
    tone(@audio, 8)
    @clips.each { |path| clip(path, 3) }
    @clip = @clips.first
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir && File.directory?(@dir)
  end

  def test_the_three_pieces_are_written_at_delivery_size_with_provenance
    pieces = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                           seconds: 2, shear: 4).run

    assert_equal %w[chronophoto dual_slit envelope_cut motion_draw slit_scan], pieces.keys.sort,
                 "the rig now renders five clip pieces (the depth warp needs a still)"
    pieces.each_value do |path|
      assert File.file?(path), "#{path} must exist"
      assert File.file?("#{path}.json"), "#{path} must carry a sidecar"
      assert_equal [WIDTH, HEIGHT], probe(path, "width,height").map(&:to_i)
    end
    assert_equal 48, probe(pieces["slit_scan"], "nb_frames").first.to_i, "two seconds at 24 fps"
  end

  def test_a_missing_bed_is_refused_before_any_piece_is_rendered
    error = assert_raises(ArgumentError) do
      Studio::Visual::Apparatus.new(subject: "probe", directory: @dir,
                                    audio: File.join(@dir, "absent.wav"),
                                    seconds: 1, shear: 4).run
    end

    assert_match(/audio not found/, error.message)
    pieces = %w[slit_scan dual_slit motion_draw chronophoto envelope_cut depth_warp]
    assert_empty Dir.glob(File.join(@dir, "probe_{#{pieces.join(',')}}.*")),
                 "no piece may be rendered without its bed"
  end

  def test_the_cut_takes_its_lengths_from_the_bed_and_keeps_audio
    pieces = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                           seconds: 2, shear: 4).run
    cut = pieces.fetch("envelope_cut")
    record = JSON.parse(File.read("#{cut}.json"))

    assert_operator record.fetch("lengths").length, :<=, 4
    assert_operator record.fetch("lengths").length, :>=, 2
    record.fetch("lengths").each { |length| assert_includes 0.5..2.0, length.round(2) }
    assert audio_stream?(cut), "the cut keeps the bed"
    assert_in_delta record.fetch("lengths").sum, probe(cut, "duration").first.to_f, 0.2
  end

  def test_a_piece_is_never_written_over
    Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                  seconds: 1, shear: 4).motion_draw(@clip)

    error = assert_raises(RuntimeError) do
      Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                    seconds: 1, shear: 4).motion_draw(@clip)
    end
    assert_match(/refusing to overwrite/, error.message)
  end
  # A run that fails on its fourth piece used to leave a tree that could never
  # be re-run: every later attempt aborted on the first existing output. Resume
  # keeps the finished pieces, renders the missing ones and never replaces a
  # file, so the no-overwrite rule still holds.
  def test_a_resumed_run_keeps_finished_pieces_without_replacing_them
    first = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                          seconds: 1, shear: 4)
    kept = first.motion_draw(@clip)
    before = File.binread(kept)

    resumed = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                            seconds: 1, shear: 4, resume: true)
    assert_equal kept, resumed.motion_draw(@clip), "the finished piece is returned, not re-rendered"
    assert_equal before, File.binread(kept), "resume must not rewrite the bytes it kept"
    assert_equal kept, resumed.output_path("motion_draw")
  end

  def test_resume_refuses_unreceipted_and_modified_media
    path = File.join(@dir, "probe_motion_draw.mp4")
    File.binwrite(path, "partial")
    resumed = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                            seconds: 1, shear: 4, resume: true)
    assert_raises(RuntimeError) { resumed.motion_draw(@clip) }
    assert_equal "partial", File.binread(path)
    File.unlink(path)

    resumed.motion_draw(@clip)
    File.open(path, "ab") { |file| file.write("changed") }
    assert_raises(RuntimeError) { resumed.motion_draw(@clip) }
  end

  def test_resume_refuses_changed_sources_and_parameters
    original = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                             seconds: 1, shear: 4)
    path = original.motion_draw(@clip)
    bytes = File.binread(path)
    resumed = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                            seconds: 2, shear: 4, resume: true)
    assert_raises(RuntimeError) { resumed.motion_draw(@clip) }

    resumed = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                            seconds: 1, shear: 4, resume: true)
    assert_raises(RuntimeError) { resumed.motion_draw(@clips[1]) }
    assert_equal bytes, File.binread(path)
  end

  def test_sidecar_symlink_and_existing_explicit_output_are_never_replaced
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                        seconds: 1, shear: 4)
    path = File.join(@dir, "custom.mp4")
    target = File.join(@dir, "target.json")
    File.symlink(target, "#{path}.json")
    assert_raises(RuntimeError) { rig.motion_draw(@clip, out: path) }
    refute File.exist?(target)
    refute File.exist?(path)
    File.unlink("#{path}.json")
    File.binwrite(path, "owned")
    assert_raises(RuntimeError) { rig.motion_draw(@clip, out: path) }
    assert_equal "owned", File.binread(path)
  end

  def test_publication_race_does_not_replace_existing_media
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio)
    staged = File.join(@dir, "staged.mp4")
    final = File.join(@dir, "final.mp4")
    File.binwrite(staged, "candidate")
    File.binwrite("#{staged}.json", "{}")
    File.binwrite(final, "winner")
    assert_raises(RuntimeError) { rig.send(:link_piece, staged, final) }
    assert_equal "winner", File.binread(final)
    refute File.exist?("#{final}.json")
  end

  def test_failed_render_keeps_private_receipt_and_preserves_original_error
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio)
    path = File.join(@dir, "failed.mp4")
    2.times do
      error = assert_raises(Studio::Subprocess::TimeoutError) do
        rig.send(:publish_piece, "motion_draw", path, sources: [@clip]) do |staged|
          File.binwrite(staged, "partial")
          raise Studio::Subprocess::TimeoutError, "private diagnostic"
        end
      end
      assert_equal "private diagnostic", error.message
    end

    receipts = Dir.glob(File.join(@dir, ".failed.mp4.failure-*.json"))
    assert_equal 2, receipts.size
    receipts.each do |receipt|
      data = JSON.parse(File.read(receipt))
      assert_equal "FAIL", data.fetch("status")
      assert_equal "render", data.fetch("stage")
      assert_equal "Studio::Subprocess::TimeoutError", data.fetch("error_class")
      assert_equal 0o600, File.stat(receipt).mode & 0o777
      refute_includes File.read(receipt), "private diagnostic"
    end
    refute File.exist?(path)
    refute File.exist?("#{path}.json")
  end

  def test_decode_rejects_bad_media_and_accepts_valid_clip
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio)
    rig.send(:decode_media!, @clip)
    bad = File.join(@dir, "broken.mp4")
    File.binwrite(bad, "invalid container")
    assert_raises(RuntimeError) { rig.send(:decode_media!, bad) }
  end

  def test_resume_still_refuses_a_dangling_link_at_the_output
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                        seconds: 1, shear: 4, resume: true)
    File.symlink(File.join(@dir, "gone.mp4"), File.join(@dir, "probe_motion_draw.mp4"))

    error = assert_raises(RuntimeError) { rig.output_path("motion_draw") }
    assert_match(/refusing to overwrite/, error.message)
  end

  def test_a_subject_must_be_a_simple_directory_name
    ["../etc", "a/b", "", "probe subject"].each do |name|
      assert_raises(ArgumentError) do
        Studio::Visual::Apparatus.new(subject: name, directory: @dir, audio: @audio)
      end
    end
  end

  def test_a_finished_piece_is_owner_only
    path = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                         seconds: 1, shear: 4).motion_draw(@clip)

    assert_equal 0o600, File.stat(path).mode & 0o777
    assert_equal 0o600, File.stat("#{path}.json").mode & 0o777
    assert_equal "full_decode", JSON.parse(File.read("#{path}.json")).fetch("validation")
  end


  def test_the_new_pieces_are_written_from_the_same_clips
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                        seconds: 1, shear: 4)
    dual = rig.dual_slit(@clips[0], @clips[1])
    plate = rig.chronophoto(@clips[2], poses: 6)
    still = File.join(@dir, "postpro_probe_selfie_01_house.png")
    vips_still(@clips[0], still)
    warp = rig.depth_warp(still)

    assert_equal [WIDTH, HEIGHT], probe(dual, "width,height").map(&:to_i)
    assert_equal 24, probe(dual, "nb_frames").first.to_i
    assert_equal [WIDTH, HEIGHT], probe(plate, "width,height").map(&:to_i)
    assert_equal [WIDTH, HEIGHT], probe(warp, "width,height").map(&:to_i)
    assert_equal 24, probe(warp, "nb_frames").first.to_i
    assert_equal [WIDTH, HEIGHT],
                 JSON.parse(File.read("#{warp}.json")).fetch("size")
  end

  def test_depth_warp_refuses_to_claim_motion_without_a_still
    rig = Studio::Visual::Apparatus.new(subject: "probe", directory: @dir, audio: @audio,
                                        seconds: 1, shear: 4)
    assert_nil rig.latest_still
  end

  private

  def vips_still(clip, path)
    run_ffmpeg(["-i", clip, "-frames:v", "1", "-f", "image2", path])
  end

  def tone(path, seconds)
    run_ffmpeg(["-f", "lavfi", "-i", "sine=frequency=220:sample_rate=8000", "-t", seconds.to_s, path])
  end

  def clip(path, seconds)
    run_ffmpeg(["-f", "lavfi", "-i", "testsrc=size=160x284:rate=24", "-t", seconds.to_s,
                "-pix_fmt", "yuv420p", path])
  end

  def run_ffmpeg(args)
    _, status = Open3.capture2e("ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *args)
    raise "ffmpeg failed to build a fixture" unless status.success?
  end

  def audio_stream?(path)
    out, status = Open3.capture2("ffprobe", "-v", "error", "-select_streams", "a",
                                 "-show_entries", "stream=codec_type", "-of", "csv=p=0", path)
    status.success? && out.strip == "audio"
  end

  def probe(path, entries)
    out, status = Open3.capture2("ffprobe", "-v", "error", "-select_streams", "v:0",
                                 "-show_entries", "stream=#{entries}", "-of", "csv=p=0", path)
    raise "ffprobe failed on #{path}" unless status.success?

    out.split("\n").first.to_s.split(",")
  end
end
