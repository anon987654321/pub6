# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

module Dilla
  # Common audio sample operations backed by ffmpeg (and demucs for Demux).
  module SampleOps
    MAX_SOURCE_BYTES = 2 * 1024 * 1024 * 1024 # 2 GiB
    FFMPEG = "ffmpeg"
    FFPROBE = "ffprobe"

    # Extract a segment from +source+ into +dest+, starting at +start_sec+
    # seconds and running +length_sec+ seconds. A nil or zero +length_sec+
    # runs to the end of the source. Channels and sample rate are preserved
    # (no resampling or downmix). Returns +dest+.
    def self.crop(source, dest, start_sec, length_sec)
      raise ArgumentError, "source must be a path" if source.nil? || source.to_s.empty?
      source = source.to_s
      raise ArgumentError, "source file not found: #{source}" unless File.exist?(source)
      raise ArgumentError, "source is a symlink; refusing: #{source}" if File.symlink?(source)
      raise ArgumentError, "source is not a regular file: #{source}" unless File.file?(source)
      raise ArgumentError, "source too large (#{File.size(source)} bytes; max #{MAX_SOURCE_BYTES})" if File.size(source) > MAX_SOURCE_BYTES

      raise ArgumentError, "dest must be a path" if dest.nil? || dest.to_s.empty?
      dest = dest.to_s
      raise ArgumentError, "start_sec must be a number >= 0" unless start_sec.is_a?(Numeric) && start_sec >= 0

      if length_sec.nil? || length_sec == 0
        length_arg = nil
      else
        raise ArgumentError, "length_sec must be a number >= 0" unless length_sec.is_a?(Numeric) && length_sec >= 0
        length_arg = length_sec
      end

      ensure_ffmpeg!
      args = [FFMPEG, "-y", "-v", "error", "-ss", start_sec.to_s, "-i", source]
      args.concat(["-t", length_arg.to_s]) if length_arg
      args.concat(["-vn", "-c:a", "copy", dest])

      _out, err, status = Open3.capture3(*args)
      unless status.success?
        raise StandardError, "ffmpeg crop failed for #{source}: #{err.lines.last&.strip || err.strip}"
      end
      dest
    end

    # Produce an audio file of exactly +bars+ bars at +bpm+ by looping +source+
    # with an equal-power crossfade of +crossfade_ms+ milliseconds between
    # repeats. Returns [dest, info] where info holds :bars, :bpm, :duration_s
    # and :samples.
    #
    # Approach note: ffmpeg's aloop/acrossfade filter_complex can loop audio,
    # but landing on an exact total duration (bars * 4 * 60 / bpm seconds)
    # with a clean tail is fragile across ffmpeg versions. We instead decode
    # the source to raw s16le PCM in Ruby, tile it with an equal-power
    # (sin/cos) crossfade between repeats, clamp to the target length, and
    # encode back to wav with ffmpeg. The produced length is exact to the
    # sample.
    def self.loop_up(source, dest, bars:, bpm:, crossfade_ms: 10)
      source, dest, bars = validate_loop!(source, dest, bars, bpm)
      crossfade_ms = crossfade_ms.to_f

      ensure_ffmpeg!
      rate, channels, pcm = decode_pcm(source)
      pcm_samples = pcm.unpack("s<*")
      source_frames = pcm_samples.length / channels
      raise StandardError, "source has no audio: #{source}" if source_frames.zero?

      target_frames = target_frames_for(rate, bars, bpm)
      out_samples, peak = tile_pcm(pcm_samples, channels, source_frames, target_frames, crossfade_ms, rate)
      encode_pcm(dest, rate, channels, normalise_pcm(out_samples, peak))

      info = {
        bars: bars,
        bpm: bpm,
        duration_s: target_frames.to_f / rate,
        samples: target_frames * channels
      }
      [dest, info]
    end

    def self.validate_loop!(source, dest, bars, bpm)
      raise ArgumentError, "source must be a path" if source.nil? || source.to_s.empty?
      source = source.to_s
      raise ArgumentError, "source file not found: #{source}" unless File.exist?(source)
      raise ArgumentError, "source is a symlink; refusing: #{source}" if File.symlink?(source)
      raise ArgumentError, "source is not a regular file: #{source}" unless File.file?(source)

      raise ArgumentError, "dest must be a path" if dest.nil? || dest.to_s.empty?
      raise ArgumentError, "bars must be a number > 0" unless bars.is_a?(Numeric) && bars > 0
      raise ArgumentError, "bpm must be a number > 0" unless bpm.is_a?(Numeric) && bpm > 0
      [source, dest.to_s, bars.to_i]
    end

    def self.target_frames_for(rate, bars, bpm)
      bar_frames = rate * 4.0 * 60.0 / bpm
      target_frames = (bar_frames * bars).round
      target_frames.zero? ? 1 : target_frames
    end

    def self.tile_pcm(pcm_samples, channels, source_frames, target_frames, crossfade_ms, rate)
      cf = [(crossfade_ms / 1000.0 * rate).round, 0].max
      cf = [cf, source_frames / 2].min
      step = [source_frames - cf, 1].max
      n_copies = (target_frames - 1) / step + 1

      out_samples = Array.new(target_frames * channels)
      peak = 0.0
      n_copies.times do |j|
        start = j * step
        break if start >= target_frames

        copy_peak = copy_frames!(pcm_samples, channels, out_samples, start,
                                 source_frames, target_frames, cf, n_copies, j)
        peak = copy_peak if copy_peak > peak
      end
      [out_samples, peak]
    end

    def self.copy_frames!(pcm_samples, channels, out_samples, start, source_frames, target_frames, cf, n_copies, j)
      fin = [start + source_frames, target_frames].min
      last_copy = (j == n_copies - 1)
      not_truncated = (fin == start + source_frames)
      tail_begin = (not_truncated && !last_copy) ? [start, fin - cf].max : fin
      head_end = j.zero? ? start : [start + cf, fin].min

      peak = 0.0
      (start...fin).each do |idx|
        gain = crossfade_gain(idx, start, cf, head_end, tail_begin)
        frame_base = idx * channels
        copy_base = (idx - start) * channels
        channels.times do |c|
          v = pcm_samples[copy_base + c] * gain
          peak = v.abs if v.abs > peak
          out_samples[frame_base + c] = v
        end
      end
      peak
    end

    def self.crossfade_gain(idx, start, cf, head_end, tail_begin)
      if idx < head_end
        t = cf.zero? ? 0.0 : (idx - start).to_f / cf
        Math.sin(Math::PI * 0.5 * t)
      elsif idx >= tail_begin
        t = cf.zero? ? 0.0 : (idx - tail_begin).to_f / cf
        Math.cos(Math::PI * 0.5 * t)
      else
        1.0
      end
    end

    def self.normalise_pcm(out_samples, peak)
      scale = peak.zero? ? 1.0 : (1.0 / peak)
      out_samples.map do |v|
        [[(v * 32767.0 * scale).round, -32768].max, 32767].min
      end.pack("s<*")
    end

    def self.decode_pcm(source)
      out, err, status = Open3.capture3(
        FFPROBE, "-v", "error", "-select_streams", "a:0",
        "-show_entries", "stream=sample_rate,channels", "-of", "csv=p=0", source
      )
      unless status.success?
        raise StandardError, "ffprobe failed for #{source}: #{err.lines.last&.strip || err.strip}"
      end
      rate_s, channels_s = out.strip.split(",", 2)
      rate = rate_s.to_i
      channels = channels_s.to_i
      raise StandardError, "could not probe sample rate/channels for #{source}" if rate.zero? || channels.zero?

      pcm, err, status = Open3.capture3(
        FFMPEG, "-v", "error", "-i", source,
        "-f", "s16le", "-acodec", "pcm_s16le",
        "-ar", rate.to_s, "-ac", channels.to_s, "-"
      )
      unless status.success?
        raise StandardError, "ffmpeg decode failed for #{source}: #{err.lines.last&.strip || err.strip}"
      end
      [rate, channels, pcm]
    end

    def self.encode_pcm(dest, rate, channels, bytes)
      tmp = Tempfile.new(["dilla_pcm", ".raw"])
      begin
        tmp.binmode
        tmp.write(bytes)
        tmp.close
        _out, err, status = Open3.capture3(
          FFMPEG, "-y", "-v", "error",
          "-f", "s16le", "-ar", rate.to_s, "-ac", channels.to_s,
          "-i", tmp.path, "-c:a", "pcm_s16le", dest
        )
        unless status.success?
          raise StandardError, "ffmpeg encode failed for #{dest}: #{err.lines.last&.strip || err.strip}"
        end
      ensure
        tmp.close if tmp && !tmp.closed?
        File.unlink(tmp.path) if tmp && File.exist?(tmp.path)
      end
      nil
    end

    def self.ensure_ffmpeg!
      return if system(FFMPEG, "-version", out: File::NULL, err: File::NULL)
      raise StandardError, "ffmpeg not found on PATH; install ffmpeg to use Dilla::SampleOps"
    end
    private_class_method :ensure_ffmpeg!, :decode_pcm, :encode_pcm
  end

  module Demux
    DEFAULT_BINARY = "/Users/mac/.local/bin/demucs"
    DEFAULT_TIMEOUT = 3600
    AUDIO_EXTS = %w[wav flac mp3 m4a aac].freeze

    # Run the demucs CLI on +input+ into +out_dir+ and return a hash of
    # output stem paths (stem name => path). Prefers `demucs` on PATH, falls
    # back to /Users/mac/.local/bin/demucs. Models are not downloaded here;
    # a missing model surfaces demucs' own error as a StandardError.
    def self.separate(input, out_dir, model: "htdemucs", two_stems: nil, shifts: 1, overlap: 0.25, float32: false)
      raise ArgumentError, "input must be a path" if input.nil? || input.to_s.empty?
      input = input.to_s
      raise ArgumentError, "input file not found: #{input}" unless File.exist?(input)
      raise ArgumentError, "input is a symlink; refusing: #{input}" if File.symlink?(input)
      raise ArgumentError, "out_dir must be a path" if out_dir.nil? || out_dir.to_s.empty?
      out_dir = out_dir.to_s
      FileUtils.mkdir_p(out_dir)

      cmd = [demucs_binary, "-n", model.to_s, "-o", out_dir,
             "--shifts", shifts.to_s, "--overlap", overlap.to_s]
      cmd.concat(["--two-stems", "vocals"]) if two_stems == "vocals"
      cmd << "--float32" if float32
      cmd << input

      _stdout, stderr, status = capture3_with_timeout(*cmd, timeout: DEFAULT_TIMEOUT)
      unless status.success?
        detail = stderr.lines.last&.strip || stderr.strip
        raise StandardError, "demucs failed (exit #{status.exitstatus}) on #{input}: #{detail}"
      end

      paths = {}
      AUDIO_EXTS.each do |ext|
        Dir.glob(File.join(out_dir, "**", "*.#{ext}"), File::FNM_CASEFOLD).sort.each do |path|
          paths[File.basename(path, File.extname(path))] = path
        end
      end
      paths
    end

    def self.demucs_binary
      return "demucs" if system("command -v demucs > /dev/null 2>&1")
      return DEFAULT_BINARY if File.exist?(DEFAULT_BINARY)
      raise StandardError, "demucs binary not found on PATH or at #{DEFAULT_BINARY}"
    end

    def self.capture3_with_timeout(*cmd, timeout:)
      stdin, stdout, stderr, wait_thr = Open3.popen3(*cmd)
      stdin.close
      out_thread = Thread.new { stdout.read }
      err_thread = Thread.new { stderr.read }
      begin
        unless wait_thr.join(timeout)
          begin
            Process.kill(:TERM, wait_thr.pid)
          rescue Errno::ESRCH
            nil
          end
          wait_thr.join
          raise StandardError, "demucs timed out after #{timeout}s: #{cmd.join(" ")}"
        end
      ensure
        [out_thread, err_thread].each(&:join)
        stdout.close
        stderr.close
      end
      [out_thread.value, err_thread.value, wait_thr.value]
    end
    private_class_method :demucs_binary, :capture3_with_timeout
  end
end
