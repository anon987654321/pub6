# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../../postpro/motion"

class TestPostproMotionFrameContext < Minitest::Test
  def test_context_records_the_frame_and_freezes_nested_offsets
    context = Postpro::Motion::FrameContext.new(
      index: 12,
      time_seconds: 0.5,
      gate_weave: { x: -0.25, y: 0.75 }
    )

    assert_equal 12, context.index
    assert_in_delta 0.5, context.time_seconds, 1e-12
    assert_equal({ x: -0.25, y: 0.75 }, context.gate_weave)
    assert_predicate context, :frozen?
    assert_predicate context.gate_weave, :frozen?
    assert_raises(FrozenError) { context.gate_weave[:x] = 9.0 }
  end

  def test_contexts_do_not_share_mutable_frame_state
    first = Postpro::Motion::FrameContext.new(
      index: 0, time_seconds: 0.0, gate_weave: { x: 0.1, y: 0.2 }
    )
    second = Postpro::Motion::FrameContext.new(
      index: 1, time_seconds: 1.0 / 24.0, gate_weave: { x: -0.3, y: 0.4 }
    )

    refute_same first, second
    refute_same first.gate_weave, second.gate_weave
    assert_equal({ x: 0.1, y: 0.2 }, first.gate_weave)
    assert_equal({ x: -0.3, y: 0.4 }, second.gate_weave)
    refute_respond_to Postpro::Motion, :gate_weave_offset
    refute_respond_to Postpro::Motion, :gate_weave_offset=
  end

  def test_context_carries_bounded_temporal_flicker_ev
    context = Postpro::Motion::FrameContext.new(
      index: 3,
      time_seconds: 0.125,
      flicker_ev: -0.12
    )

    assert_in_delta(-0.12, context.flicker_ev, 1e-12)
    assert_predicate context, :frozen?
    assert_raises(ArgumentError) do
      Postpro::Motion::FrameContext.new(index: 4, time_seconds: 0.16, flicker_ev: Float::NAN)
    end
    assert_raises(ArgumentError) do
      Postpro::Motion::FrameContext.new(index: 5, time_seconds: 0.20, flicker_ev: 0.251)
    end
  end

  def test_temporal_flicker_walk_is_seeded_bounded_and_varies_over_time
    first = Postpro::Motion.temporal_flicker_walk(seed: 91, sample_rate: 24.0).run(48)
    second = Postpro::Motion.temporal_flicker_walk(seed: 91, sample_rate: 24.0).run(48)

    assert_equal first, second
    refute_equal [first.first] * first.length, first
    assert first.all? { |value| value.finite? && value.abs <= Postpro::Motion::FLICKER_DEPTH_EV * 3.0 }
  end

  def test_context_rejects_invalid_frame_coordinates_and_non_finite_offsets
    assert_raises(ArgumentError) do
      Postpro::Motion::FrameContext.new(index: -1, time_seconds: 0.0)
    end
    assert_raises(ArgumentError) do
      Postpro::Motion::FrameContext.new(index: 0, time_seconds: Float::INFINITY)
    end
    assert_raises(ArgumentError) do
      Postpro::Motion::FrameContext.new(
        index: 0, time_seconds: 0.0, gate_weave: { x: Float::NAN, y: 0.0 }
      )
    end
  end

  def test_decode_with_log_returns_the_frame_count_after_the_pipe_closes
    Dir.mktmpdir(".motion-decode-") do |root|
      graded = File.join(root, "graded")
      Dir.mkdir(graded)
      log = File.open(File.join(root, "decode.log"), "w+b")
      probe = Struct.new(:width, :height, :fps).new(8, 8, 12.0)
      walk = Struct.new(:value) { def next_value = value }
      frames = []
      count = Postpro::Motion.decode_with_log(
        ["sh", "-c", "head -c 512 /dev/zero"], log, probe, graded,
        Postpro::Motion.monotonic + 30,
        { max_frames: 10, max_pixels: 10 * 8 * 8, max_seconds: 30 },
        7, :moving, StringIO.new,
        lambda do |_bytes, _width, _height, target, _seed, _context|
          File.binwrite(target, "graded")
        end,
        256, walk.new(0.1), walk.new(0.2), walk.new(0.0)
      ) { |target| frames << target }

      assert_equal 2, count
      assert_equal 2, frames.length
      assert_equal File.join(graded, "000001.png"), frames.first
      assert_equal File.join(graded, "000002.png"), frames.last
      log.close
    end
  end

  def test_publish_motion_result_links_video_and_sidecar_within_the_deadline
    Dir.mktmpdir(".motion-publish-") do |root|
      input = File.join(root, "input.mp4")
      File.binwrite(input, "source")
      work = File.join(root, "work")
      Dir.mkdir(work)
      temporary_output = File.join(work, "result.mp4")
      File.binwrite(temporary_output, "graded")
      target = File.join(root, "graded.mp4")
      sidecar = "#{target}.json"
      probe = Struct.new(:width, :height, :rate, :duration, :has_audio).new(64, 64, 12.0, 1.0, false)

      Postpro::Motion.publish_motion_result(
        work, input:, target:, sidecar:, temporary_output:, preset: :house, seed: 1, grain: :moving,
        probe:, frames_written: 12, estimate: { seconds: 12.0 },
        limits: { max_seconds: 300, max_temp_bytes: 1 << 30 },
        temporary_bytes: 4096, started: Postpro::Motion.monotonic,
        deadline: Postpro::Motion.monotonic + 60
      )

      assert_equal "graded", File.binread(target)
      metadata = JSON.parse(File.read(sidecar))
      assert_equal 12, metadata.fetch("video").fetch("frame_count")
      assert_equal "house", metadata.fetch("grade").fetch("preset")
    end
  end

  def test_publish_motion_result_refuses_to_link_after_the_deadline
    Dir.mktmpdir(".motion-late-") do |root|
      input = File.join(root, "input.mp4")
      File.binwrite(input, "source")
      work = File.join(root, "work")
      Dir.mkdir(work)
      temporary_output = File.join(work, "result.mp4")
      File.binwrite(temporary_output, "graded")
      target = File.join(root, "graded.mp4")
      probe = Struct.new(:width, :height, :rate, :duration, :has_audio).new(64, 64, 12.0, 1.0, false)

      assert_raises(Postpro::Motion::Unavailable) do
        Postpro::Motion.publish_motion_result(
          work, input:, target:, sidecar: "#{target}.json", temporary_output:, preset: :house,
          seed: 1, grain: :moving, probe:, frames_written: 12, estimate: { seconds: 12.0 },
          limits: { max_seconds: 300, max_temp_bytes: 1 << 30 },
          temporary_bytes: 4096, started: Postpro::Motion.monotonic,
          deadline: Postpro::Motion.monotonic - 1
        )
      end
      refute File.exist?(target), "a late grade must not publish"
    end
  end

  def test_frame_grain_modes_remain_deterministic
    assert_equal 42, Postpro::Motion.seed_for(0, 42, grain: :moving)
    assert_equal 43, Postpro::Motion.seed_for(1, 42, grain: :moving)
    assert_equal 42, Postpro::Motion.seed_for(1, 42, grain: :hold)
    assert_raises(ArgumentError) do
      Postpro::Motion.seed_for(0, 42, grain: :random)
    end
  end
end
