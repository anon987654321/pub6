# frozen_string_literal: true

require "open3"
require "json"
require "fileutils"
require "tmpdir"
require "tempfile"
require "digest"
require "time"

# The sidecar grade version hashes the entrypoint and lib/, so it needs those
# paths whether this file is loaded by postpro.rb or on its own.
POSTPRO_ENTRY = File.expand_path("postpro.rb", __dir__) unless defined?(POSTPRO_ENTRY)
POSTPRO_DIR = __dir__ unless defined?(POSTPRO_DIR)
require_relative "lib/pipeline"

# Video is the same grade as a still, with one Ruby process for the whole
# sequence. Frames cross ffmpeg as raw RGB bytes; libvips grades each frame
# in-process. Only the finished frames are spooled to disk, under a byte cap.
#
# This is for the short clips returned by the image tools, not a feature-film
# transcode. Do not substitute an ffmpeg filter look: the film curves, halation
# and stock-specific grain would become a second source of truth and drift from
# stills. Temporal grain is explicit: moving derives a seed from base + frame
# index; held grain uses the base seed. Both modes are deterministic.
module Postpro
  module Motion
    class Unavailable < StandardError; end

    # Immutable values for one decoded frame. Temporal effects receive this
    # explicitly; no render may borrow another render's frame state.
    FrameContext = Struct.new(:index, :time_seconds, :gate_weave, :flicker_ev, keyword_init: true) do
      MAX_FLICKER_EV = 0.25

      def initialize(index:, time_seconds:, gate_weave: nil, flicker_ev: nil)
        frame_index = Integer(index)
        timestamp = Float(time_seconds)
        raise ArgumentError, "frame index must be non-negative" if frame_index.negative?
        raise ArgumentError, "frame timestamp must be finite and non-negative" unless timestamp.finite? && timestamp >= 0

        offsets = if gate_weave
                    raise ArgumentError, "gate-weave offsets must be a Hash" unless gate_weave.is_a?(Hash)

                    {
                      x: Float(gate_weave.fetch(:x)),
                      y: Float(gate_weave.fetch(:y))
                    }.tap do |values|
                      raise ArgumentError, "gate-weave offsets must be finite" unless values.values.all?(&:finite?)
                    end.freeze
                  end
        exposure = if flicker_ev.nil?
                     nil
                   else
                     Float(flicker_ev).tap do |stops|
                       unless stops.finite? && stops.abs <= MAX_FLICKER_EV
                         raise ArgumentError, "flicker exposure must be finite and within +/-#{MAX_FLICKER_EV} EV"
                       end
                     end
                   end
        super(index: frame_index, time_seconds: timestamp, gate_weave: offsets, flicker_ev: exposure)
        freeze
      end
    end

    Probe = Struct.new(:width, :height, :fps, :frames, :duration, :has_audio, :rate, keyword_init: true)

    MAX_FRAME_PIXELS = 33_554_432
    DEFAULT_MAX_FRAMES = 600
    DEFAULT_MAX_PIXELS = 500_000_000
    DEFAULT_MAX_SECONDS = 300
    DEFAULT_MAX_TEMP_BYTES = 1_000_000_000
    DEFAULT_SECONDS_PER_FRAME = 1.0

    def self.available?
      system("ffmpeg", "-version", out: File::NULL, err: File::NULL) &&
        system("ffprobe", "-version", out: File::NULL, err: File::NULL)
    end

    # Use stream metadata, not the filename. VFR is refused because converting
    # it to a constant-rate image sequence would silently alter frame timing.
    def self.probe(path, deadline: nil)
      deadline ||= monotonic + 30
      raise Unavailable, "video input is not a readable file: #{path}" unless File.file?(path)
      raise Unavailable, "ffmpeg and ffprobe are not on PATH" unless available?

      document = probe_document(path, deadline)
      video = first_video_stream(document, path)
      rate, fps, duration = probe_timing(document, video)
      if rotated_stream?(video)
        raise Unavailable,
              "video has display rotation metadata; normalise orientation before grading so frame dimensions remain stable"
      end
      frames = probe_frame_count(video, fps, duration)
      unless frames.positive? && fps.positive?
        raise Unavailable, "ffprobe did not report a usable frame count and frame rate"
      end

      width, height = probe_dimensions(video)

      Probe.new(
        width:, height:, fps:, frames:, duration:,
        has_audio: document.fetch("streams", []).any? { |stream| stream["codec_type"] == "audio" },
        rate:
      )
    rescue JSON::ParserError => e
      raise Unavailable, "ffprobe returned invalid JSON: #{e.message}"
    end

    def self.probe_document(path, deadline)
      output, status = capture_command(
        ["ffprobe", "-v", "error", "-print_format", "json",
         "-show_streams", "-show_format", path.to_s],
        deadline:,
      )
      raise Unavailable, "ffprobe could not read #{path}: #{output.lines.last.to_s.strip}" unless status.success?

      JSON.parse(output)
    end

    def self.first_video_stream(document, path)
      video = document.fetch("streams", []).find { |stream| stream["codec_type"] == "video" }
      raise Unavailable, "#{path} carries no video stream" unless video

      video
    end

    def self.probe_timing(document, video)
      nominal_rate = video["r_frame_rate"].to_s
      average_rate = video["avg_frame_rate"].to_s
      # Nominal and average rates can differ for legitimate constant-rate streams.
      # Actual presentation timestamps below are the authority for variable timing.
      rate = parse_fps(average_rate).positive? ? average_rate : nominal_rate
      fps = parse_fps(rate)
      stream_duration = video["duration"].to_f
      format_duration = document.dig("format", "duration").to_f
      duration = stream_duration.positive? ? stream_duration : format_duration
      [rate, fps, duration]
    end

    def self.probe_frame_count(video, fps, duration)
      frames = video["nb_frames"].to_s.to_i
      frames = (duration * fps).ceil if frames <= 0 && duration.positive? && fps.positive?
      frames
    end

    def self.probe_dimensions(video)
      width = video["width"].to_i
      height = video["height"].to_i
      raise Unavailable, "video has invalid dimensions #{width}x#{height}" unless width.positive? && height.positive?
      raise Unavailable, "frame is too large (#{width}x#{height})" if width * height > MAX_FRAME_PIXELS
      if width.odd? || height.odd?
        raise Unavailable,
              "MP4 yuv420p output requires even dimensions (#{width}x#{height}); resize explicitly before grading"
      end

      [width, height]
    end

    def self.rotated_stream?(stream)
      values = [stream.dig("tags", "rotate")]
      values.concat(
        Array(stream["side_data_list"]).select { |item| item["side_data_type"].to_s.match?(/display matrix/i) }
                                       .map { |item| item["rotation"] },
      )
      values.compact.filter_map { |value| Float(value, exception: false) }.any? do |degrees|
        remainder = degrees.abs % 360
        remainder > 0.01 && (360 - remainder) > 0.01
      end
    end

    # Keep rational rates exact: 24000/1001 is not 24, and accumulating that
    # difference over a long clip creates visible drift.
    def self.parse_fps(rate)
      return 0.0 if rate.to_s.empty?

      numerator, denominator = rate.split("/", 2).map(&:to_f)
      return numerator if denominator.nil?
      return 0.0 if denominator.zero?

      numerator / denominator
    end

    def self.estimate(probe, seconds_per_frame: DEFAULT_SECONDS_PER_FRAME)
      frames = probe.frames.positive? ? probe.frames : (probe.duration * probe.fps).ceil
      { frames:, seconds: (frames * seconds_per_frame).ceil }
    end

    # Moving grain behaves like different silver crystals on each exposure, but
    # the seed is a pure function of frame number, so the same clip is repeatable.
    # Held grain is a deliberate scanned-print / fixed-texture alternative.
    def self.seed_for(frame_index, base_seed, grain: :moving)
      case grain
      when :moving then base_seed + frame_index
      when :hold then base_seed
      else raise ArgumentError, "grain must be :moving or :hold"
      end
    end

    def self.grade(input, output, preset:, seed: 1, grain: :moving, io: $stdout, &grade_frame)
      raise ArgumentError, "a frame-grading block is required" unless grade_frame
      raise Unavailable, "grain must be :moving or :hold" unless %i[moving hold].include?(grain.to_sym)

      input, target, sidecar = validate_motion_paths(input, output)
      grain = grain.to_sym
      limits = limits_from_env
      started = monotonic
      deadline = started + limits[:max_seconds]
      probe, estimate = plan_motion_run(input, limits, deadline)
      verify_constant_rate!(input, probe, deadline:, max_frames: limits[:max_frames])
      FileUtils.mkdir_p(File.dirname(target))
      announce_motion_run(io, probe, estimate, limits, seed, grain)

      frames_written = 0

      Dir.mktmpdir(".postpro-motion-", File.dirname(target)) do |work|
        frames_written, temporary_bytes, temporary_output =
          produce_graded_video(work, input, probe, deadline, limits, seed, grain, io, grade_frame, estimate)
        publish_motion_result(
          work, input:, target:, sidecar:, temporary_output:, preset:, seed:, grain:, probe:,
          frames_written:, estimate:, limits:, temporary_bytes:, started:, deadline:
        )
      end
      io.puts "motion: wrote #{target} frames=#{frames_written} elapsed=#{(monotonic - started).round(2)}s"
      target
    end

    def self.validate_motion_paths(input, output)
      raise Unavailable, "video input is not a readable file: #{input}" unless File.file?(input.to_s)

      input = File.realpath(input.to_s)
      target = File.expand_path(output.to_s)
      unless File.extname(target).downcase == ".mp4"
        raise Unavailable, "video output must use .mp4 so its codec/container contract is explicit"
      end
      raise Unavailable, "refusing to replace the input video" if input == target
      raise Unavailable, "refusing to replace an output symlink" if File.symlink?(target)
      sidecar = "#{target}.json"
      if [target, sidecar].any? { |path| File.exist?(path) || File.symlink?(path) }
        raise Unavailable, "refusing to replace an existing video or sidecar; choose a new output path"
      end

      [input, target, sidecar]
    end

    def self.plan_motion_run(input, limits, deadline)
      probe = probe(input, deadline:)
      estimate = estimate(probe, seconds_per_frame: limits[:seconds_per_frame])
      if estimate[:frames] > limits[:max_frames]
        raise Unavailable, "estimate #{estimate[:frames]} frames exceeds the #{limits[:max_frames]}-frame budget"
      end
      total_pixels = probe.width * probe.height * estimate[:frames]
      if total_pixels > limits[:max_pixels]
        raise Unavailable, "estimate exceeds the #{limits[:max_pixels]}-pixel processing budget"
      end
      if estimate[:seconds] > limits[:max_seconds]
        raise Unavailable, "estimate #{estimate[:seconds]}s exceeds the #{limits[:max_seconds]}s runtime budget"
      end

      [probe, estimate]
    end

    def self.announce_motion_run(io, probe, estimate, limits, seed, grain)
      io.puts "motion: #{probe.width}x#{probe.height} #{probe.rate}fps #{estimate[:frames]} frames" \
              "#{probe.has_audio ? ' + audio' : ''}; estimated #{estimate[:seconds]}s, " \
              "runtime cap #{limits[:max_seconds]}s"
      io.puts "motion: seed=#{seed} grain=#{grain}"
    end

    def self.produce_graded_video(work, input, probe, deadline, limits, seed, grain, io, grade_frame, estimate)
      graded = File.join(work, "graded")
      FileUtils.mkdir_p(graded)
      frames_written, temporary_bytes = write_graded_frames(
        input, probe, graded, deadline, limits, seed, grain, io, grade_frame
      )
      verify_frame_yield!(frames_written, estimate)
      temporary_output = File.join(work, "result.mp4")
      assemble_result_video(graded, input, temporary_output, probe, deadline)
      [frames_written, temporary_bytes, temporary_output]
    end

    def self.write_graded_frames(input, probe, graded, deadline, limits, seed, grain, io, grade_frame)
      temporary_bytes = 0
      frames_written = stream_and_grade(
        input, probe, graded, deadline, limits, seed, grain, io, grade_frame
      ) do |frame_path|
        temporary_bytes += File.size(frame_path)
        if temporary_bytes > limits[:max_temp_bytes]
          raise Unavailable, "graded frames exceed the #{limits[:max_temp_bytes]}-byte temporary-storage budget"
        end
      end
      [frames_written, temporary_bytes]
    end

    def self.verify_frame_yield!(frames_written, estimate)
      raise Unavailable, "ffmpeg produced no video frames" if frames_written.zero?
      if frames_written != estimate[:frames]
        raise Unavailable,
              "metadata estimated #{estimate[:frames]} frames but ffmpeg decoded #{frames_written}; refusing to alter timing"
      end
    end

    def self.assemble_result_video(graded, input, temporary_output, probe, deadline)
      assemble(graded, input, temporary_output, probe, deadline)
      unless File.file?(temporary_output) && File.size(temporary_output).positive?
        raise Unavailable, "ffmpeg produced no output video"
      end
    end

    def self.publish_motion_result(work, input:, target:, sidecar:, temporary_output:, preset:, seed:, grain:, probe:,
                                   frames_written:, estimate:, limits:, temporary_bytes:, started:, deadline:)
      temporary_sidecar = File.join(work, "result.mp4.json")
      metadata = motion_metadata(
        input:, target:, temporary_output:, preset:, seed:, grain:, probe:,
        frames_written:, estimate:, limits:, temporary_bytes:, started:
      )
      File.open(temporary_sidecar, "wb") do |file|
        file.write(JSON.pretty_generate(metadata))
        file.write("\n")
        file.flush
        file.fsync
      end
      raise Unavailable, "video grading exceeded its runtime budget before publication" if monotonic > deadline

      # The work directory is a sibling of the destination, so links are
      # atomic and cannot silently replace a path that appeared during grading.
      published_video = false
      begin
        File.link(temporary_output, target)
        published_video = true
        File.link(temporary_sidecar, sidecar)
      rescue SystemCallError => e
        FileUtils.rm_f(target) if published_video
        raise Unavailable, "could not publish output without replacing another file: #{e.message}"
      rescue StandardError
        FileUtils.rm_f(target) if published_video
        raise
      end
    end

    def self.motion_metadata(input:, target:, temporary_output:, preset:, seed:, grain:, probe:,
                             frames_written:, estimate:, limits:, temporary_bytes:, started:)
      {
        format: 1,
        tool: "postpro",
        source: { basename: File.basename(input), sha256: Digest::SHA256.file(input).hexdigest },
        output: { basename: File.basename(target), sha256: Digest::SHA256.file(temporary_output).hexdigest },
        grade: { preset: preset.to_s, seed:, grain: grain.to_s },
        grade_version: grade_version,
        video: {
          width: probe.width, height: probe.height, frame_rate: probe.rate,
          frame_count: frames_written, duration_seconds: probe.duration,
          audio_copied: probe.has_audio, codec: "libx264", pixel_format: "yuv420p"
        },
        runtime: {
          estimate_seconds: estimate[:seconds], elapsed_seconds: (monotonic - started).round(3),
          limit_seconds: limits[:max_seconds], graded_frame_bytes: temporary_bytes,
          temp_byte_limit: limits[:max_temp_bytes]
        },
        created_at: Time.now.utc.iso8601,
      }
    end

  end
end

require "tempfile"
require_relative "../../dilla/lib/analog_synth"

module Postpro
  module Motion
    FLICKER_RATE_HZ = 8.0
    FLICKER_DEPTH_EV = 0.055
    FLICKER_SEED_XOR = 0x46384C4B

    # A separate, bounded exposure walk models lamp/transport instability.
    # It is not projector shutter cadence and never changes frame timing.
    def self.temporal_flicker_walk(seed:, sample_rate:)
      fps = Float(sample_rate)
      raise ArgumentError, "flicker sample rate must be finite and positive" unless fps.finite? && fps.positive?

      AnalogCore::StochasticWalk.new(
        rate_hz: [FLICKER_RATE_HZ, fps * 0.40].min,
        depth: FLICKER_DEPTH_EV,
        rng: Random.new(Integer(seed) ^ FLICKER_SEED_XOR),
        sample_rate: fps
      )
    end

    def self.stream_and_grade(input, probe, graded, deadline, limits, seed, grain, io, grade_frame, &)
      frame_bytes = probe.width * probe.height * 3
      count = 0
      # Gate weave is a temporal registration error. Use one bounded,
      # seeded low-frequency walk per axis across the clip, not an unrelated
      # random jump on every frame. Grain retains its separate frame seed.
      weave_x, weave_y = gate_weave_walks(seed, probe.fps)
      flicker_walk = temporal_flicker_walk(seed:, sample_rate: probe.fps)
      command = decode_command(input)

      Tempfile.create(["postpro-motion-decode-", ".log"]) do |log|
        count = decode_with_log(
          command, log, probe, graded, deadline, limits, seed, grain, io,
          grade_frame, frame_bytes, weave_x, weave_y, flicker_walk, &
        )
      end
      count
    end

    def self.decode_command(input)
      [
        "ffmpeg", "-nostdin", "-v", "error", "-i", input,
        "-map", "0:v:0", "-an", "-sn", "-dn", "-fps_mode", "passthrough",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"
      ]
    end

    def self.gate_weave_walks(seed, fps)
      [
        AnalogCore::StochasticWalk.new(
          rate_hz: [0.35, fps * 0.40].min, depth: 0.5,
          rng: Random.new(Integer(seed) ^ 0x475758), sample_rate: fps
        ),
        AnalogCore::StochasticWalk.new(
          rate_hz: [0.47, fps * 0.40].min, depth: 0.5,
          rng: Random.new(Integer(seed) ^ 0x475759), sample_rate: fps
        ),
      ]
    end

    def self.decode_with_log(command, log, probe, graded, deadline, limits, seed, grain, io,
                             grade_frame, frame_bytes, weave_x, weave_y, flicker_walk, &)
      pid = nil
      count = nil
      begin
        IO.popen(command, "rb", err: log, pgroup: true) do |pipe|
          pid = pipe.pid
          begin
            count = decode_pipe_loop(
              pipe, probe, graded, deadline, limits, seed, grain, io,
              grade_frame, frame_bytes, weave_x, weave_y, flicker_walk, &
            )
          rescue StandardError
            terminate_child(pid, group: true)
            raise
          end
        end
        status = $?
      rescue StandardError => e
        raise e if e.is_a?(Unavailable)

        detail = decode_failure_detail(log)
        raise Unavailable, "ffmpeg frame decode failed: #{detail.empty? ? e.message : detail}"
      end
      unless status&.success?
        raise Unavailable, "ffmpeg frame decode failed: #{decode_failure_detail(log)}"
      end
      count
    end

    def self.decode_pipe_loop(pipe, probe, graded, deadline, limits, seed, grain, io,
                              grade_frame, frame_bytes, weave_x, weave_y, flicker_walk, &)
      count = 0
      loop do
        bytes = read_frame(pipe, frame_bytes, deadline)
        break unless bytes

        count += 1
        check_decode_budgets(count, probe, limits)

        target = File.join(graded, format("%06d.png", count))
        frame_seed = seed_for(count - 1, seed, grain:)
        frame_context = FrameContext.new(
          index: count - 1,
          time_seconds: (count - 1).to_f / probe.fps,
          gate_weave: { x: weave_x.next_value, y: weave_y.next_value },
          flicker_ev: flicker_walk.next_value
        )
        render_decoded_frame(target, count, bytes, probe, frame_seed, frame_context, grade_frame)
        yield target
        io.puts "motion: frame #{count}" if (count % 25).zero?
        if monotonic > deadline
          raise Unavailable, "video grading exceeded the #{limits[:max_seconds]}s runtime budget"
        end
      end
      count
    end

    def self.check_decode_budgets(count, probe, limits)
      if count > limits[:max_frames]
        raise Unavailable, "decoded frames exceed the #{limits[:max_frames]}-frame budget"
      end
      if count * probe.width * probe.height > limits[:max_pixels]
        raise Unavailable, "decoded frames exceed the #{limits[:max_pixels]}-pixel processing budget"
      end
    end

    def self.render_decoded_frame(target, count, bytes, probe, frame_seed, frame_context, grade_frame)
      begin
        grade_frame.call(
          bytes, probe.width, probe.height, target, frame_seed, frame_context
        )
      rescue StandardError => e
        raise Unavailable, "grading frame #{count} failed: #{e.class}: #{e.message}"
      end
      unless File.file?(target) && File.size(target).positive?
        raise Unavailable, "frame #{count} did not produce a readable output"
      end
    end

    def self.decode_failure_detail(log)
      log.rewind
      log.read.lines.last(3).join(" ").strip
    end

    def self.read_frame(pipe, frame_bytes, deadline)
      buffer = String.new(capacity: frame_bytes, encoding: Encoding::BINARY)
      while buffer.bytesize < frame_bytes
        remaining = deadline - monotonic
        raise Unavailable, "video grading exceeded its runtime budget while decoding" unless remaining.positive?

        IO.select([pipe], nil, nil, [remaining, 0.25].min)
        chunk = pipe.read_nonblock([frame_bytes - buffer.bytesize, 1_048_576].min, exception: false)
        next if chunk == :wait_readable
        return if chunk.nil? && buffer.empty?
        raise Unavailable, "ffmpeg ended in the middle of a frame" if chunk.nil?

        buffer << chunk
      end
      buffer
    rescue Errno::EINTR
      retry
    end

    def self.assemble(graded, source, output, probe, deadline)
      args = [
        "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-framerate", probe.rate, "-i", File.join(graded, "%06d.png")
      ]
      if probe.has_audio
        # Keep every decoded video frame. -shortest would truncate the image
        # sequence when a source's audio stream ends early. Bound muxing to the
        # sequence's rational duration instead, while copying audio packets.
        args.concat([
          "-i", source, "-map", "0:v:0", "-map", "1:a?",
          "-c:a", "copy", "-t", format("%.9f", probe.frames.to_f / probe.fps)
        ])
      else
        args.concat(["-map", "0:v:0"])
      end
      args.concat([
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "16",
        "-metadata", "creation_time=1970-01-01T00:00:00Z",
        "-movflags", "+faststart", output
      ])
      run_command(args, deadline:)
    end

    def self.verify_constant_rate!(input, probe, deadline:, max_frames:)
      # Ask ffprobe for frames explicitly and stop after one frame beyond the
      # budget; a dishonest or missing nb_frames field must not trigger an
      # unbounded timestamp dump before the decoder gets its own frame cap.
      output, status = capture_command(
        ["ffprobe", "-v", "error", "-select_streams", "v:0",
         "-read_intervals", "%+##{max_frames + 1}", "-show_frames",
         "-show_entries", "frame=best_effort_timestamp_time", "-of", "json", input],
        deadline:,
      )
      raise Unavailable, "ffprobe could not read video frame timestamps" unless status.success?

      timestamps = parse_frame_timestamps(output)
      if timestamps.length > max_frames
        raise Unavailable, "frame timestamp count exceeds the #{max_frames}-frame budget"
      end
      unless timestamps.length == probe.frames
        raise Unavailable,
              "frame timestamp count #{timestamps.length} differs from metadata count " +
              "#{probe.frames}; refusing ambiguous timing"
      end

      expected = 1.0 / probe.fps
      tolerance = [0.001, expected * 0.02].max
      intervals = timestamps.each_cons(2).map { |a, b| b - a }
      if intervals.any? { |interval| interval <= 0 || (interval - expected).abs > tolerance }
        raise Unavailable, "variable frame timing detected; normalise it explicitly before grading"
      end
      true
    end

    # JSON keeps frame timestamps separate from side-data diagnostics.
    # ffprobe's CSV writer can append H.264 SEI text to the first timestamp
    # line, making Float(line) silently drop a legitimate frame.
    def self.parse_frame_timestamps(output)
      document = JSON.parse(output)
      raise Unavailable, "ffprobe frame timestamp output is not an object" unless document.is_a?(Hash)

      frames = document["frames"]
      raise Unavailable, "ffprobe returned no frame timestamps" unless frames.is_a?(Array) && !frames.empty?

      frames.each_with_index.map do |frame, index|
        unless frame.is_a?(Hash)
          raise Unavailable, "ffprobe frame #{index} timestamp record is not an object"
        end

        timestamp = Float(frame["best_effort_timestamp_time"], exception: false)
        unless timestamp&.finite?
          raise Unavailable, "ffprobe frame #{index} has a missing or non-finite timestamp"
        end

        timestamp
      end
    rescue JSON::ParserError => e
      raise Unavailable, "ffprobe returned invalid frame timestamp JSON: #{e.message}"
    end

    def self.run_command(args, deadline:)
      output, status = capture_command(args, deadline:)
      unless status.success?
        raise Unavailable, "ffmpeg assembly failed: #{output.lines.last(3).join(' ').strip}"
      end

      true
    end

    # A bounded child process whose stdout/stderr land in a temp log, not an
    # unbounded pipe or a shell. Used for ffprobe output and the final mux.
    def self.capture_command(args, deadline:)
      Tempfile.create(["postpro-motion-command-", ".log"]) do |log|
        pid = Process.spawn(*args, in: File::NULL, out: log, err: [:child, :out], pgroup: true)
        status = nil
        loop do
          waited, candidate = Process.waitpid2(pid, Process::WNOHANG)
          if waited
            status = candidate
            break
          end
          expire_command(pid, log, args) if monotonic >= deadline
          sleep 0.05
        end
        log.rewind
        [log.read, status]
      end
    rescue Errno::ENOENT => e
      raise Unavailable, "#{File.basename(args.first)} is unavailable: #{e.message}"
    end

    def self.expire_command(pid, log, args)
      terminate_child(pid, group: true)
      begin
        Process.waitpid(pid)
      rescue Errno::ECHILD
        nil
      end
      log.rewind
      raise Unavailable,
            "#{File.basename(args.first)} exceeded the video runtime budget: " \
            "#{log.read.lines.last(3).join(' ').strip}"
    end

    def self.limits_from_env
      {
        max_frames: integer_setting("POSTPRO_VIDEO_MAX_FRAMES", DEFAULT_MAX_FRAMES, 1, 10_000),
        max_pixels: integer_setting("POSTPRO_VIDEO_MAX_PIXELS", DEFAULT_MAX_PIXELS, 1_000_000, 2_000_000_000),
        max_seconds: integer_setting("POSTPRO_VIDEO_MAX_SECONDS", DEFAULT_MAX_SECONDS, 5, 3_600),
        max_temp_bytes: integer_setting(
          "POSTPRO_VIDEO_MAX_TEMP_BYTES", DEFAULT_MAX_TEMP_BYTES, 16_000_000, 10_000_000_000
        ),
        seconds_per_frame: float_setting("POSTPRO_VIDEO_SECONDS_PER_FRAME", DEFAULT_SECONDS_PER_FRAME, 0.01, 60.0),
      }
    end

    def self.integer_setting(name, default, minimum, maximum)
      value = Integer(ENV.fetch(name, default.to_s), exception: false)
      raise Unavailable, "#{name} must be between #{minimum} and #{maximum}" unless value&.between?(minimum, maximum)

      value
    end

    def self.float_setting(name, default, minimum, maximum)
      value = Float(ENV.fetch(name, default.to_s), exception: false)
      raise Unavailable, "#{name} must be between #{minimum} and #{maximum}" unless value&.between?(minimum, maximum)

      value
    end

    def self.terminate_child(pid, group: false)
      target = group ? -pid : pid

      Process.kill("TERM", target)
      sleep 0.1
      Process.kill("KILL", target)
      true
    rescue Errno::ESRCH, Errno::EPERM
      # macOS answers EPERM, not ESRCH, when the group holds only an exited,
      # unreaped child. Either way there is nothing left to stop.
      false
    end

    def self.monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end

# This wrapper deliberately uses the same in-process chain as a one-shot still.
# Re-entering postpro.rb for every frame was the defect that made the previous
# video attempt roughly an hour per minute of 1080p.
def postpro_video_grade_frame(bytes, width, height, target, preset_name, frame_seed, frame_context = nil)
  $postpro_seed = frame_seed
  image = Vips::Image.new_from_memory(bytes, width, height, 3, :uchar)
                      .copy(interpretation: :srgb).copy_memory
  processed = preset(image, preset_name, frame_context:)
  processed = anchor_tones(processed)
  processed = apply_finishing_grain(processed, preset_name, grained: nil)
  rgb_bands(processed).write_to_file(target, compression: 6)
end

def postpro_video_mode
  source = argv_flag("--video")
  output = argv_flag("--output")
  preset_name = (argv_flag("--preset") || "portrait").to_sym
  if (message = video_mode_error(source, output, preset_name))
    PostproBootstrap.dmesg(message)
    return 2
  end

  Postpro::Constitution.verify_distinct_source!(input_path: source, output_path: output)
  grain = ARGV.include?("--grain-hold") ? :hold : :moving
  seed = Integer(ENV.fetch("POSTPRO_SEED", "0"), exception: false) || 0
  run_video_grade(source, output, preset_name, grain, seed)
  0
rescue Postpro::Motion::Unavailable, ArgumentError, IOError, SystemCallError => e
  PostproBootstrap.dmesg("ERROR video: #{e.message}")
  1
end

def video_mode_error(source, output, preset_name)
  unless source && File.file?(source)
    return "ERROR --video needs a readable input file"
  end
  unless output && !output.start_with?("--")
    return "ERROR --video needs --output FILE.mp4"
  end
  unless PRESETS.key?(preset_name)
    return "ERROR --video unknown preset #{preset_name.inspect}; valid: #{PRESETS.keys.join(', ')}"
  end

  nil
end

def run_video_grade(source, output, preset_name, grain, seed)
  Postpro::Motion.grade(
    source, output, preset: preset_name, seed:, grain:
  ) do |bytes, width, height, target, frame_seed, frame_context|
    postpro_video_grade_frame(
      bytes, width, height, target, preset_name, frame_seed, frame_context
    )
  end
end
