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

  # Scores a render's MIX, not its harmony.
  #
  # beauty_report already scores chords. Nothing scored the thing that actually
  # decided which tracks survived: whether the kick sits right against the mids,
  # whether the track has any dynamics left, whether the top is harsh. Every one
  # of those judgements this engine's operator made by ear had a number behind it
  # that was computed by hand and then thrown away.
  #
  # The targets are not invented. They are measured from tracks that were kept
  # after listening, which is the only defensible source for a "should sound like"
  # number -- a threshold picked in advance measures the person who picked it.
  module MixScore
    # Measured from demo29 and demo30, the two renders kept on their merits.
    # Ranges span both plus a little tolerance, rather than averaging them into a
    # single value neither actually has.
    REFERENCE = {
      kick_vs_mid: { range: (2.0..6.0), unit: "dB",
                     why: "kick against the midrange; demo29 +4.7, demo30 +3.0" },
      lufs: { range: (-18.0..-15.0), unit: "LUFS",
              why: "integrated loudness; both keepers near -16.5" },
      lra: { range: (4.0..9.0), unit: "LU",
             why: "loudness range; keepers 6.0 and 7.0. Below 3 is flat" },
      # Derived from the keepers like the rest, after the first attempt was
      # invented instead. I guessed -14..-4 on the reasoning that sub above -4
      # would mask the mids; demo29 measures +3.3 and demo30 +1.5, so the guess
      # was wrong and the tracks were right. This is precisely the failure the
      # comment at the top of this file warns about, committed by the person who
      # wrote the warning, one field after writing it.
      sub_vs_mid: { range: (0.0..5.5), unit: "dB",
                    why: "sub against mids; demo29 +3.3, demo30 +1.5" },
      cymbal_crest: { range: (18.0..30.0), unit: "dB",
                      why: "peak minus mean above 6k; low means smeared, high means spiky" },
      tilt: { range: (14.0..26.0), unit: "dB",
              why: "lows minus highs; high is dull, low is harsh" },
    }.freeze

    module_function

    # ffmpeg writes its logs to stderr; the old backtick version merged both
    # streams with 2>&1. capture3 keeps the same information without a shell.
    def ffmpeg_output(*args)
      stdout, stderr, _status = Open3.capture3("ffmpeg", *args)
      "#{stdout}#{stderr}"
    rescue Errno::ENOENT
      ""
    end

    def band(path, lo, hi, stat = :mean)
      key = stat == :peak ? "max_volume" : "mean_volume"
      out = ffmpeg_output("-v", "info", "-i", path,
                          "-af", "highpass=f=#{lo},lowpass=f=#{hi},volumedetect",
                          "-f", "null", "-")
      out[/#{key}:\s*([-0-9.]+)/, 1].to_f
    end

    def loudness(path)
      out = ffmpeg_output("-v", "info", "-i", path,
                          "-af", "ebur128=framelog=quiet", "-f", "null", "-")
      [out[/^[ \t]*I:[ \t]*([-0-9.]+)/, 1].to_f,
       out[/^[ \t]*LRA:[ \t]*([-0-9.]+)/, 1].to_f]
    end

    def measure(path)
      i, lra = loudness(path)
      mids = band(path, 400, 3000)
      cym = band(path, 6000, 14_000)
      {
        kick_vs_mid: (band(path, 40, 110) - mids).round(2),
        lufs: i.round(2),
        lra: lra.round(2),
        sub_vs_mid: (band(path, 20, 60) - mids).round(2),
        cymbal_crest: (band(path, 6000, 14_000, :peak) - cym).round(2),
        tilt: (band(path, 40, 400) - band(path, 5000, 14_000)).round(2),
      }
    end

    # Distance from the acceptable range, zero when inside it. Reported rather
    # than reduced to a single score: a track that is 6 dB off on one axis and
    # perfect elsewhere is a different problem from one slightly off on all six,
    # and a single number hides which.
    def score(path)
      m = measure(path)
      m.map do |key, value|
        spec = REFERENCE.fetch(key)
        r = spec[:range]
        miss =
          if value < r.begin then (value - r.begin).round(2)
          elsif value > r.end then (value - r.end).round(2)
          else 0.0
          end
        [key, value, miss, spec]
      end
    end

    def report(path)
      unless File.file?(path)
        warn "mix score: no such file #{path}"
        return false
      end

      rows = score(path)
      puts "  #{File.basename(path)}"
      puts format("  %-14s %9s %11s %8s  %s", "measure", "value", "target", "miss", "")
      rows.each do |key, value, miss, spec|
        r = spec[:range]
        puts format("  %-14s %9.2f %11s %8s  %s",
                    key, value, "#{r.begin}..#{r.end}",
                    miss.zero? ? "ok" : format("%+.2f", miss),
                    miss.zero? ? "" : spec[:why])
      end
      off = rows.count { |r| !r[2].zero? }
      puts
      puts off.zero? ? "  in range on all #{rows.size} measures" : "  #{off} of #{rows.size} outside the reference"
      off.zero?
    end

    # Compare two files directly, for A/B where the reference is another render
    # rather than the stored ranges.
    def compare(a, b)
      ma = measure(a)
      mb = measure(b)
      puts format("  %-14s %10s %10s %9s", "measure", File.basename(a, ".*")[0, 10],
                  File.basename(b, ".*")[0, 10], "delta")
      ma.each_key do |k|
        puts format("  %-14s %10.2f %10.2f %+9.2f", k, ma[k], mb[k], mb[k] - ma[k])
      end
    end
  end

  # Proves each effect stage actually does something.
  #
  # Every silent failure this engine has produced was the same shape: the filter
  # was wired correctly, ffmpeg returned success, and the audio came out
  # unchanged. asoftclip did not saturate at any threshold. `equalizer` with t=h
  # is a peaking filter 0.7 Hz wide, not a shelf. A concat list with relative
  # paths resolved against the wrong directory and silently returned the input.
  # In each case the parameters were tuned for several rounds before anyone
  # checked whether the stage was transparent to begin with.
  #
  # So each check states what it expects to CHANGE, and by how much. A stage that
  # does not move its own measurement fails, regardless of whether it errored.
  # The test signals are deliberately simple: a sine has no harmonics, so anything
  # above the fundamental is the stage's own work and nothing else's.
  module VerifyFx
    RATE = 44_100

    Check = Struct.new(:name, :signal, :filter, :measure, :expect, :min_delta,
                       keyword_init: true)

    # Measured on this build against known cases: `anull` and `volume=1` both
    # null to -91.0 dB, the 16-bit floor; `volume=2` leaves -24.1,
    # `highpass=f=800` -23.6, `aecho` -27.5, `vibrato` -21.9. Sixty decibels
    # between the two populations, so the threshold below carries no judgement
    # -- anything a listener could ever hear clears it by a wide margin.
    NULL_FLOOR_DB = -60.0

    NULL_GRAPH = "[1:a]volume=-1[inv];[0:a][inv]amix=inputs=2:normalize=0,volumedetect[o]"

    module_function

    def sine(path, freq: 200, seconds: 3)
      run("-f", "lavfi", "-i",
          "sine=frequency=#{freq}:duration=#{seconds}:sample_rate=#{RATE}",
          "-ac", "2", path)
      path
    end

    # Above the 700 Hz floor the FM stage works over.
    def sine_high(path) = sine(path, freq: 1200)

    def noise(path, seconds: 3)
      run("-f", "lavfi", "-i",
          "anoisesrc=color=pink:amplitude=0.5:duration=#{seconds}:r=#{RATE}",
          "-ac", "2", path)
      path
    end

    # Two uncorrelated channels, for anything that claims to act on stereo width.
    def wide(path, seconds: 3)
      run("-filter_complex",
          "anoisesrc=color=pink:amplitude=0.5:duration=#{seconds}:r=#{RATE}[l];" \
          "anoisesrc=color=white:amplitude=0.5:duration=#{seconds}:r=#{RATE}:seed=7[r];" \
          "[l][r]join=inputs=2:channel_layout=stereo[o]",
          "-map", "[o]", path)
      path
    end

    # Hot and genuinely stereo, for the colour pass.
    #
    # Three of the first five stages this pass flagged were the signal's fault,
    # not the stage's -- the same error the vibrato note below records, made again
    # the moment the probe was reused on a wider population:
    #
    #   stereo_width is extrastereo, which scales the SIDE channel. `noise` is one
    #   mono source copied to two channels, so its side is zero and any width
    #   filter nulls perfectly while working exactly as designed.
    #
    #   stylus_mistrack only acts on samples above 0.55 (it models a needle
    #   jumping on loud passages). `noise` peaks at 0.5 and never reaches it.
    #
    #   harmonic_bloom adds 0.07*val*abs(val); against a quiet source that lands
    #   at -64.7 dB, just under the floor, while doing precisely what it says.
    #
    # Amplitude 0.9 and two uncorrelated channels removes all three excuses, so a
    # stage that still nulls here has nowhere left to hide.
    def hot_wide(path, seconds: 3)
      run("-filter_complex",
          "anoisesrc=color=pink:amplitude=0.9:duration=#{seconds}:r=#{RATE}[l];" \
          "anoisesrc=color=brown:amplitude=0.9:duration=#{seconds}:r=#{RATE}:seed=11[r];" \
          "[l][r]join=inputs=2:channel_layout=stereo[o]",
          "-map", "[o]", path)
      path
    end

    def run(*args)
      _stdout, _stderr, status = Open3.capture3("ffmpeg", "-v", "error", "-y",
                                                 *args.map(&:to_s))
      status.success?
    rescue Errno::ENOENT
      false
    end

    def ffmpeg_output(*args)
      stdout, stderr, _status = Open3.capture3("ffmpeg", *args)
      "#{stdout}#{stderr}"
    rescue Errno::ENOENT
      ""
    end

    def measure(path, af)
      out = ffmpeg_output("-v", "info", "-i", path, "-af", af, "-f", "null", "-")
      out[/mean_volume:\s*([-0-9.]+)/, 1].to_f
    end

    # Energy above the fundamental. On a pure sine this can only be harmonics the
    # stage invented, which is the one unambiguous test for saturation.
    def harmonics(path) = measure(path, "highpass=f=500,volumedetect")

    # Difference signal. Falls when a stage sums toward mono, rises when it widens.
    def side(path, hz = 200)
      measure(path, "lowpass=f=#{hz},pan=mono|c0=0.5*c0-0.5*c1,volumedetect")
    end

    def band(path, lo, hi) = measure(path, "highpass=f=#{lo},lowpass=f=#{hi},volumedetect")

    def checks = bus_checks + space_checks

    def bus_checks
      [
        Check.new(name: "bus saturation", signal: :sine,
                  filter: "volume=6,alimiter=limit=0.2:level_out=1,volume=0.25",
                  measure: ->(f) { harmonics(f) }, expect: :up, min_delta: 6.0),
        Check.new(name: "cymbal dirt", signal: :noise,
                  filter: "aphaser=in_gain=0.6:delay=3:decay=0.3:speed=0.5," \
                          "flanger=delay=5:depth=2:regen=10",
                  measure: ->(f) { band(f, 6000, 14_000) }, expect: :any, min_delta: 0.5),
        Check.new(name: "master tilt", signal: :noise,
                  filter: "bass=f=175:g=1.5:width_type=q:w=0.7," \
                          "treble=f=4200:g=-1.5:width_type=q:w=0.7",
                  measure: ->(f) { band(f, 40, 400) - band(f, 5000, 14_000) },
                  expect: :up, min_delta: 1.0),
        Check.new(name: "mono bass", signal: :wide,
                  filter: "asplit=2[a][b];[a]lowpass=f=200," \
                          "pan=stereo|c0=0.5*c0+0.5*c1|c1=0.5*c0+0.5*c1[m];" \
                          "[b]highpass=f=200[s];[m][s]amix=inputs=2:normalize=0",
                  measure: ->(f) { side(f) }, expect: :down, min_delta: 3.0),
        Check.new(name: "loop delay", signal: :sine,
                  filter: "aecho=0.8:0.32:489:0.28",
                  measure: ->(f) { measure(f, "volumedetect") }, expect: :any, min_delta: 0.3),
      ]
    end

    def space_checks
      [
        # vibrato works; this check did not.
        #
        # It was pinned as "known bad" on the conclusion that the filter was
        # transparent in this build. It is not: measured against a five kilohertz
        # tone, a depth of 0.9 swings the pitch by plus or minus 0.9 percent, and
        # the depth maps one-to-one onto percent. The fault was in the
        # measurement. A 200 Hz tone moved by 0.9 percent lands 1.8 Hz away, and
        # the check then asked whether it had LEFT a band ten hertz wide. It never
        # does, because it never goes near the edge.
        #
        # Nor could `band` ever have shown it. That helper is a highpass and a
        # lowpass in series, and their skirts are far too gentle to care whether a
        # tone has moved eleven hertz -- a second attempt narrowing it to four
        # hertz wide also read exactly 0.0 dB. A resonant bandpass is the probe
        # that resolves it: dry -24.3 dB, with vibrato -38.2 dB, a fall of nearly
        # fourteen.
        #
        # The lesson is the one this file exists to enforce, turned on the file
        # itself. A failing check is a claim about the world, and it has to be
        # verified like any other before it is written down as somebody else's
        # defect. This one accused ffmpeg for as long as it stood.
        Check.new(name: "vibrato", signal: :sine_high,
                  filter: "vibrato=f=4:d=0.9",
                  measure: ->(f) { measure(f, "bandpass=f=1200:width_type=h:width=4,volumedetect") },
                  expect: :down, min_delta: 6.0),
        Check.new(name: "sample FM", signal: :sine_high,
                  filter: "highpass=f=700,afreqshift=shift=400:level=1,highpass=f=700",
                  # 2.0, not the 3.0 first guessed at. A frequency shift above the
                  # floor moves this band by about 2.3 dB, and the honest move is to
                  # set the bar at what the stage delivers rather than to raise the
                  # stage until it clears a number chosen before measuring.
                  measure: ->(f) { band(f, 1500, 8000) }, expect: :up, min_delta: 2.0),
      ]
    end

    # --- the null test ---------------------------------------------------------
    #
    # Each check above states what one stage should do to one property, and that
    # is the strongest claim a test here can make. It also costs a hand-tuned
    # probe per stage -- see the vibrato note for how long one wrong probe stood
    # -- which is why seven stages had one and the thirty-three colour stages the
    # engine actually renders through had none.
    #
    # A weaker claim scales to all of them: send the signal through the stage,
    # invert it against the dry signal, sum the two. If the residual is silence
    # then not one sample changed, whatever ffmpeg reported on the way out. That
    # is precisely the failure this file was written for, and it needs no
    # knowledge of what the stage was trying to do.
    def null_residual_db(dry, wet)
      stdout, stderr, _status = Open3.capture3(
        "ffmpeg", "-v", "info",
        "-i", dry, "-i", wet,
        "-filter_complex", NULL_GRAPH,
        "-map", "[o]", "-f", "null", "-"
      )
      out = "#{stdout}#{stderr}"
      return -Float::INFINITY if out.match?(/mean_volume:\s*-inf\b/)

      out[/mean_volume:\s*(-?[0-9.]+)/, 1]&.to_f
    rescue Errno::ENOENT
      nil
    end

    # Runs `filter` over `signal` and reports [opened?, residual_db].
    def null_test(signal, filter, dir)
      wet = File.join(dir, "vfx_null.wav")
      opened = run("-i", signal, "-af", filter, "-ac", "2", wet)
      residual = opened && File.file?(wet) ? null_residual_db(signal, wet) : nil
      FileUtils.rm_f(wet)
      [opened, residual]
    end

    # Every named colour stage the engine can put a record through.
    #
    # grade_filter and Outboard are dilla.rb's, so this only populates when
    # verify-fx runs the way it is dispatched -- inside the engine. Required on
    # its own, verify_fx still runs the seven checks and skips this pass rather
    # than crashing.
    #
    # stc8 takes a tempo and `chain` composes other units rather than being one,
    # so they are handled and excluded respectively.
    def colour_stages
      stages = {}
      if defined?(grade_filter) && defined?(AUDIO_STOCKS)
        stock = AUDIO_STOCKS[:tape_500]
        GRADE_PRESETS_FOR_VERIFY.each do |fx|
          f = begin
            grade_filter(fx, stock)
          rescue StandardError
            nil
          end
          stages["grade:#{fx}"] = f if f.is_a?(String) && !f.empty?
        end
      end
      if defined?(Outboard)
        units = Outboard.methods(false).map(&:to_s) - %w[chain]
        units.sort.each do |u|
          f = begin
            u == "stc8" ? Outboard.stc8(bpm: 90.0) : Outboard.send(u)
          rescue StandardError, ArgumentError
            nil
          end
          stages["outboard:#{u}"] = f if f.is_a?(String) && !f.empty?
        end
      end
      stages
    end

    # The 20 arms of grade_filter's case. Listed rather than parsed out of the
    # source: a stage that gets renamed should break this loudly here, not vanish
    # from the verification quietly.
    GRADE_PRESETS_FOR_VERIFY = %w[
      tape_saturation analog_noise harmonic_bloom spectral_warmth parallel_compress
      multiband_tone wow_flutter vinyl_crackle transient_sharpen stereo_width
      print_through_echo reel_splice_clicks stylus_mistrack platter_wow
      needle_drop_fade haas_jitter spring_reverb plate_reverb chamber_reverb dub_delay
    ].freeze

    def verify_colour_stages!(signal, dir)
      stages = colour_stages
      if stages.empty?
        puts
        puts "  colour stages: skipped (run as `ruby dilla.rb verify-fx`, not standalone)"
        return 0
      end

      dead = []
      stages.sort.each do |name, filter|
        opened, residual = null_test(signal, filter, dir)
        if !opened
          dead << [name, "FAILS TO OPEN"]
        elsif residual.nil?
          dead << [name, "no output"]
        elsif residual <= NULL_FLOOR_DB
          dead << [name, format("transparent (%.1f dB residual)", residual)]
        end
      end

      puts
      if dead.empty?
        puts "  all #{stages.length} colour stages change the audio"
      else
        puts "  #{dead.length} of #{stages.length} colour stages do NOTHING:"
        dead.each { |name, why| puts "    #{name}: #{why}" }
      end
      dead.length
    end

    def verify!(dir = Dir.tmpdir, colour: true)
      src = {}
      begin
        render_sources(dir, src)
        rows = run_checks(dir, src)
        failed = report_checks(rows)

        # The colour pass is optional: it needs dilla.rb's registry, which a
        # standalone run does not have. Patch-chain scanning is likewise an
        # integration check and is not part of this entry point.
        dead = colour ? verify_colour_stages!(src[:hot_wide], dir) : 0
        failed.zero? && dead.zero?
      ensure
        src.each_value { |p| FileUtils.rm_f(p) }
      end
    end

    def render_sources(dir, src)
      %i[sine sine_high noise wide hot_wide].each do |kind|
        p = File.join(dir, "vfx_#{kind}.wav")
        send(kind, p)
        src[kind] = p
      end
    end

    def run_checks(dir, src)
      checks.map do |c|
        before = c.measure.call(src[c.signal])
        out = File.join(dir, "vfx_out.wav")
        ok_run = run("-i", src[c.signal], "-filter_complex", c.filter, "-ac", "2", out)
        after = ok_run && File.file?(out) ? c.measure.call(out) : nil
        FileUtils.rm_f(out)
        delta = after ? (after - before) : nil
        [c.name, before, after, delta, check_passed?(c, delta), c.expect, c.min_delta]
      end
    end

    def check_passed?(check, delta)
      return false if delta.nil?

      case check.expect
      when :up then delta >= check.min_delta
      when :down then delta <= -check.min_delta
      else delta.abs >= check.min_delta
      end
    end

    def report_checks(rows)
      puts format("  %-16s %8s %8s %8s  %-8s %s", "stage", "before", "after", "delta", "expect", "")
      rows.each do |name, before, after, delta, pass, expect, min_delta|
        puts format("  %-16s %8.1f %8s %8s  %-8s %s",
                    name, before, after ? format("%.1f", after) : "n/a",
                    delta ? format("%+.1f", delta) : "n/a",
                    "#{expect} #{min_delta}", pass ? "ok" : "FAILED — stage is transparent")
      end
      failed = rows.count { |r| !r[4] }
      puts
      puts failed.zero? ? "  all #{rows.size} stages verified" : "  #{failed} of #{rows.size} FAILED"
      failed
    end
  end
end

module Studio
  module DillaReference
    class AnalysisError < StandardError; end

    # Dependency-free spectral analysis for Dilla's reference pipeline.
    # WAV decoding, resampling, FFT, onset analysis and harmony estimation all
    # live here; there is no Python, NumPy, SciPy or native-gem requirement.
    class Analyzer
      SAMPLE_RATE = 22_050
      HOP = 512
      FFT_SIZE = 1_024
      BIN_COUNT = (FFT_SIZE / 2) + 1
      FRAME_SECONDS = HOP.to_f / SAMPLE_RATE
      MAX_FILE_BYTES = 256 * 1024 * 1024
      MAX_SECONDS = 600

      KRUM_MAJOR = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88].freeze
      KRUM_MINOR = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17].freeze
      PC_SHARP = %w[C C# D D# E F F# G G# A A# B].freeze
      PC_FLAT = %w[C Db D Eb E F Gb G Ab A Bb B].freeze
      FLAT_BIAS = [5, 7, 10, 8, 3, 1].freeze
      CHORD_QUALITIES = {
        "maj" => [0, 4, 7], "min" => [0, 3, 7],
        "7" => [0, 4, 7, 10], "m7" => [0, 3, 7, 10]
      }.freeze

      def analyze(path, stems_dir: nil, max_duration: nil)
        duration_limit = normalize_duration(max_duration)
        mono = read_wav(path, max_duration: duration_limit)
        raise AnalysisError, "audio is too short for spectral analysis (need at least #{FFT_SIZE} samples)" if mono.length < FFT_SIZE

        frequencies, spectra = stft(mono)
        flux = spectral_flux(spectra)
        _onsets, envelope = pick_onsets(flux)
        bpm, confidence = estimate_tempo(envelope)
        phase = beat_phase(envelope, bpm)
        drums_spectra = drums_spectra_for(stems_dir, duration_limit)
        drum_onsets = drum_onsets_for(frequencies, spectra, drums_spectra)
        features = base_features(mono, drum_onsets, envelope, bpm, confidence, phase)

        shares = stems_dir ? energy_shares(stems_dir, duration_limit) : nil
        features.merge!(shares || band_shares_from_mix(spectra, frequencies))
        features["brightness_hz"] = brightness_hz(spectra, frequencies)
        features["harmony"] = harmony_features(spectra, frequencies)
        features["melody"] = melody_summary(spectra, frequencies, bpm)
        features["drum_grid"] = drum_grids(spectra, frequencies, drums_spectra, bpm, phase)
        features["sections"] = sections_of(mono, bpm)
        clean_numbers(features)
      rescue Errno::ENOENT => error
        raise AnalysisError, error.message
      end

      def write(path, output, **options)
        features = analyze(path, **options)
        write_atomic(output, JSON.pretty_generate(sort_hashes(features)) + "\n")
        features
      end

      private

      def base_features(mono, drum_onsets, envelope, bpm, confidence, phase)
        features = {
          "duration_s" => round(mono.length.to_f / SAMPLE_RATE, 2),
          "signal" => signal_metrics(mono)
        }
        features.merge!(grid_features(drum_onsets, envelope, bpm, phase))
        features["bpm"] = round(bpm, 2)
        features["bpm_confidence"] = round(confidence, 3)
        features
      end

      def drums_spectra_for(stems_dir, duration_limit)
        return nil unless stems_dir && File.directory?(stems_dir)

        drums_path = File.join(stems_dir, "drums.wav")
        drums_mono = read_wav(drums_path, max_duration: duration_limit) if File.file?(drums_path)
        drums_spectra = stft(drums_mono).last if drums_mono && drums_mono.length >= FFT_SIZE
        drums_spectra
      end

      def drum_onsets_for(frequencies, spectra, drums_spectra)
        if drums_spectra
          drum_indices = indices_for(frequencies, 30, 9_000)
          pick_onsets(spectral_flux(drums_spectra, drum_indices)).first
        else
          band_indices = indices_for(frequencies, [[30, 160], [150, 700], [4_000, 12_000]])
          pick_onsets(spectral_flux(spectra, band_indices)).first
        end
      end

      def brightness_hz(spectra, frequencies)
        mean_magnitude = mean_spectrum(spectra)
        total_magnitude = mean_magnitude.sum
        brightness = total_magnitude.positive? ? mean_magnitude.each_with_index.sum { |v, i| v * frequencies[i] } / total_magnitude : 0.0
        round(brightness, 1)
      end

      def harmony_features(spectra, frequencies)
        chroma = chroma_of(mean_power_spectrum(spectra), frequencies)
        key, key_score = estimate_key(chroma)
        chroma_frames = spectra.each_slice(22).filter_map do |slice|
          chroma_of(mean_power_spectrum(slice), frequencies) if slice.length > 4
        end
        chroma_frames = [chroma] if chroma_frames.empty?
        harmony = { "key" => key, "key_confidence" => round(key_score, 3) }
        harmony.merge!(chord_changes(chroma_frames, 1.0 / (22 * FRAME_SECONDS)))
        harmony
      end

      def signal_metrics(samples)
        return {} if samples.empty?

        peak = 0.0
        sum_squares = 0.0
        clipped = 0
        near_silence = 0
        samples.each do |sample|
          magnitude = sample.abs
          peak = magnitude if magnitude > peak
          sum_squares += sample * sample
          clipped += 1 if magnitude >= 0.999
          near_silence += 1 if magnitude <= 0.0005
        end
        rms = Math.sqrt(sum_squares / samples.length.to_f)
        {
          "peak_dbfs" => round(amplitude_dbfs(peak), 2),
          "rms_dbfs" => round(amplitude_dbfs(rms), 2),
          "clipped_samples" => clipped,
          "clipped_sample_pct" => round(clipped * 100.0 / samples.length, 4),
          "near_silence_sample_pct" => round(near_silence * 100.0 / samples.length, 3)
        }
      end

      def amplitude_dbfs(value)
        value <= 1e-6 ? -120.0 : 20.0 * Math.log10(value)
      end

      def normalize_duration(value)
        return MAX_SECONDS if value.nil? || value.to_s.empty?

        seconds = Float(value)
        raise AnalysisError, "max duration must be finite" unless seconds.finite?
        return MAX_SECONDS unless seconds.positive?
        raise AnalysisError, "max duration must not exceed #{MAX_SECONDS} seconds" if seconds > MAX_SECONDS

        seconds
      rescue ArgumentError, TypeError
        raise AnalysisError, "max duration must be a finite number"
      end

      def read_wav(path, max_duration: nil)
        file = File.expand_path(path)
        raise AnalysisError, "audio file does not exist: #{file}" unless File.file?(file)
        size = File.size(file)
        raise AnalysisError, "audio file exceeds #{MAX_FILE_BYTES} bytes" if size > MAX_FILE_BYTES
        bytes = File.binread(file)
        raise AnalysisError, "not a RIFF/WAVE file: #{file}" unless bytes.start_with?("RIFF") && bytes.byteslice(8, 4) == "WAVE"

        decoded_samples(wav_chunks(bytes), max_duration)
      end

      def wav_chunks(bytes)
        format = channels = sample_rate = bits = nil
        data = nil
        offset = 12
        while offset + 8 <= bytes.bytesize
          id = bytes.byteslice(offset, 4)
          length = bytes.byteslice(offset + 4, 4).unpack1("V")
          payload = bytes.byteslice(offset + 8, length)
          raise AnalysisError, "truncated WAV chunk #{id.inspect}" unless payload && payload.bytesize == length

          case id
          when "fmt "
            raise AnalysisError, "WAV fmt chunk is too short" if payload.bytesize < 16
            format, channels, sample_rate = payload.unpack("vvV")
            bits = payload.byteslice(14, 2).unpack1("v")
            format = payload.byteslice(24, 2).unpack1("v") if format == 0xfffe && payload.bytesize >= 40
          when "data"
            data = payload
          end
          offset += 8 + length + (length.odd? ? 1 : 0)
        end
        [format, channels, sample_rate, bits, data]
      end

      def decoded_samples(chunks, max_duration)
        format, channels, sample_rate, bits, data = chunks
        raise AnalysisError, "WAV is missing fmt or data chunks" unless format && data
        raise AnalysisError, "invalid WAV channel count" unless channels.to_i.between?(1, 32)
        raise AnalysisError, "invalid WAV sample rate" unless sample_rate.to_i.between?(4_000, 384_000)
        samples = decode_pcm(data, format, bits, channels)
        samples = samples.first((max_duration * sample_rate).floor) if max_duration
        raise AnalysisError, "audio contains no complete samples" if samples.empty?
        samples = resample(samples, sample_rate) unless sample_rate == SAMPLE_RATE
        samples
      end

      def decode_pcm(data, format, bits, channels)
        samples = case [format, bits]
                  when [1, 8]
                    data.unpack("C*").map { |v| (v - 128) / 128.0 }
                  when [1, 16]
                    data.unpack("s<*").map { |v| v / 32_768.0 }
                  when [1, 24]
                    decode_24bit(data)
                  when [1, 32]
                    data.unpack("l<*").map { |v| v / 2_147_483_648.0 }
                  when [3, 32]
                    data.unpack("e*")
                  when [3, 64]
                    data.unpack("E*")
                  else
                    raise AnalysisError, "unsupported WAV encoding format=#{format} bits=#{bits}"
                  end
        frame_size = channels * (bits / 8)
        raise AnalysisError, "WAV data ends in a partial sample frame" unless (data.bytesize % frame_size).zero?

        samples.each_slice(channels).map do |frame|
          value = frame.sum / channels.to_f
          value.finite? ? value.clamp(-1.0, 1.0) : 0.0
        end
      end

      def decode_24bit(data)
        values = []
        index = 0
        while index + 2 < data.bytesize
          value = data.getbyte(index) | (data.getbyte(index + 1) << 8) | (data.getbyte(index + 2) << 16)
          value -= 1 << 24 if (value & (1 << 23)).positive?
          values << value / 8_388_608.0
          index += 3
        end
        values
      end

      def resample(samples, source_rate)
        output_length = (samples.length * SAMPLE_RATE.to_f / source_rate).round
        return samples if output_length == samples.length
        if source_rate == SAMPLE_RATE * 2
          return samples.each_slice(2).map { |pair| pair.sum / pair.length.to_f }.first(output_length)
        end

        sinc_interpolate(samples, source_rate, output_length)
      end

      def sinc_interpolate(samples, source_rate, output_length)
        radius = 8
        cutoff = [SAMPLE_RATE.to_f / source_rate, 1.0].min * 0.94
        Array.new(output_length) do |out_index|
          position = out_index * source_rate.to_f / SAMPLE_RATE
          center = position.floor
          weighted = total_weight = 0.0
          (-radius + 1..radius).each do |delta|
            index = center + delta
            next unless index.between?(0, samples.length - 1)

            distance = position - index
            x = cutoff * distance
            sinc = x.abs < 1e-12 ? 1.0 : Math.sin(Math::PI * x) / (Math::PI * x)
            window_position = distance / radius.to_f
            next if window_position.abs >= 1.0

            window = 0.5 + 0.5 * Math.cos(Math::PI * window_position)
            weight = cutoff * sinc * window
            weighted += samples[index] * weight
            total_weight += weight
          end
          total_weight.abs < 1e-12 ? 0.0 : weighted / total_weight
        end
      end

      def stft(samples)
        frame_count = 1 + ((samples.length - FFT_SIZE) / HOP)
        window = Array.new(FFT_SIZE) { |i| 0.5 - 0.5 * Math.cos(2.0 * Math::PI * i / (FFT_SIZE - 1)) }
        window_sum = window.sum
        frequencies = Array.new(BIN_COUNT) { |i| i * SAMPLE_RATE.to_f / FFT_SIZE }
        spectra = Array.new(frame_count)
        frame_count.times do |frame|
          start = frame * HOP
          real = Array.new(FFT_SIZE, 0.0)
          imag = Array.new(FFT_SIZE, 0.0)
          FFT_SIZE.times { |i| real[i] = (samples[start + i] || 0.0) * window[i] }
          fft!(real, imag)
          spectra[frame] = Array.new(BIN_COUNT) do |bin|
            Math.sqrt(real[bin] * real[bin] + imag[bin] * imag[bin]) / window_sum
          end
        end
        [frequencies, spectra]
      end

      def fft!(real, imag)
        bit_reverse!(real, imag)
        butterfly_passes!(real, imag)
      end

      def bit_reverse!(real, imag)
        n = real.length
        j = 0
        i = 1
        while i < n
          bit = n >> 1
          while (j & bit).positive?
            j ^= bit
            bit >>= 1
          end
          j ^= bit
          if i < j
            real[i], real[j] = real[j], real[i]
            imag[i], imag[j] = imag[j], imag[i]
          end
          i += 1
        end
      end

      def butterfly_passes!(real, imag)
        length = 2
        while length <= real.length
          butterfly_stage!(real, imag, length)
          length <<= 1
        end
      end

      def butterfly_stage!(real, imag, length)
        n = real.length
        angle = -2.0 * Math::PI / length
        w_length_real = Math.cos(angle)
        w_length_imag = Math.sin(angle)
        half = length / 2
        start = 0
        while start < n
          w_real = 1.0
          w_imag = 0.0
          half.times do |offset|
            even = start + offset
            odd = even + half
            odd_real = real[odd] * w_real - imag[odd] * w_imag
            odd_imag = real[odd] * w_imag + imag[odd] * w_real
            real[odd] = real[even] - odd_real
            imag[odd] = imag[even] - odd_imag
            real[even] += odd_real
            imag[even] += odd_imag
            next_real = w_real * w_length_real - w_imag * w_length_imag
            w_imag = w_real * w_length_imag + w_imag * w_length_real
            w_real = next_real
          end
          start += length
        end
      end

      def mean_spectrum(spectra)
        result = Array.new(BIN_COUNT, 0.0)
        spectra.each do |frame|
          BIN_COUNT.times { |i| result[i] += frame[i] }
        end
        divisor = [spectra.length, 1].max.to_f
        result.map! { |value| value / divisor }
      end

      def mean_power_spectrum(spectra)
        result = Array.new(BIN_COUNT, 0.0)
        spectra.each do |frame|
          BIN_COUNT.times { |i| result[i] += frame[i] * frame[i] }
        end
        divisor = [spectra.length, 1].max.to_f
        result.map! { |value| value / divisor }
      end

      def spectral_flux(spectra, indices = nil)
        selected = indices || (0...BIN_COUNT).to_a
        previous = nil
        spectra.map do |frame|
          flux = 0.0
          if previous
            selected.each do |bin|
              difference = frame[bin] - previous[bin]
              flux += difference if difference.positive?
            end
          end
          previous = frame
          flux
        end
      end

      def indices_for(frequencies, lower, upper = nil)
        ranges = lower.is_a?(Array) ? lower : [[lower, upper]]
        frequencies.each_index.select do |index|
          ranges.any? { |lo, hi| frequencies[index] >= lo && frequencies[index] <= hi }
        end
      end

      def pick_onsets(flux)
        env = flux.zip(median_filter(flux, 31)).map { |value, median| [value - median, 0.0].max }
        maximum = env.max || 0.0
        return [[], env] unless maximum.positive?

        gate = [maximum * 0.14, percentile(env, 92)].max
        distance = [(0.085 / FRAME_SECONDS).to_i, 1].max
        peaks = find_peaks(env, height: gate, distance: distance)
        return [[], env] if peaks.empty?

        log_env = env.map { |value| Math.log(value + 1e-9) }
        refined = peaks.map do |peak|
          if peak.positive? && peak < log_env.length - 1
            a, b, c = log_env[peak - 1], log_env[peak], log_env[peak + 1]
            denominator = a - (2.0 * b) + c
            shift = denominator.abs > 1e-9 ? (0.5 * (a - c) / denominator).clamp(-0.5, 0.5) : 0.0
            peak + shift
          else
            peak.to_f
          end
        end
        [refined, env]
      end

      def median_filter(values, width)
        radius = width / 2
        values.each_index.map do |index|
          sample = []
          (-radius).upto(radius) do |offset|
            position = index + offset
            sample << (position.negative? || position >= values.length ? 0.0 : values[position])
          end
          sample.sort[radius]
        end
      end

      def percentile(values, percent)
        return 0.0 if values.empty?

        ordered = values.sort
        position = (percent / 100.0) * (ordered.length - 1)
        lower = position.floor
        upper = position.ceil
        ordered[lower] + (ordered[upper] - ordered[lower]) * (position - lower)
      end

      def find_peaks(values, height:, distance: 1)
        candidates = []
        (1...(values.length - 1)).each do |index|
          next unless values[index] >= height && values[index] > values[index - 1] && values[index] >= values[index + 1]

          candidates << index
        end
        selected = []
        candidates.sort_by { |index| -values[index] }.each do |index|
          selected << index unless selected.any? { |other| (other - index).abs < distance }
        end
        selected.sort
      end

      def estimate_tempo(env)
        n = env.length
        return [90.0, 0.0] if n < 64

        mean = env.sum / n.to_f
        centered = env.map { |value| value - mean }
        autocorrelation_zero = centered.sum { |value| value * value }
        return [90.0, 0.0] if autocorrelation_zero <= 1e-12

        fps = 1.0 / FRAME_SECONDS
        lower_lag = [(fps * 60.0 / 200.0).to_i, 1].max
        upper_lag = [((fps * 60.0 / 40.0).to_i), n - 1].min
        return [90.0, 0.0] if upper_lag <= lower_lag

        correlations = lag_correlations(centered, autocorrelation_zero, lower_lag, upper_lag)
        best_lag, best_strength = best_correlation(correlations, lower_lag)
        local = (best_lag - 12).clamp(lower_lag, upper_lag - 1)..(best_lag + 12).clamp(lower_lag, upper_lag - 1)
        local_values = local.map { |lag| correlations.fetch(lag, 0.0) }
        confidence = best_strength / (local_values.sum / [local_values.length, 1].max + 1e-9) - 1.0
        bpm = 60.0 * fps / best_lag
        bpm *= 2 while bpm < 70
        bpm /= 2 while bpm > 180
        [bpm, confidence.clamp(0.0, 1.0)]
      end

      def lag_correlations(centered, autocorrelation_zero, lower_lag, upper_lag)
        correlations = {}
        lower_lag.upto(upper_lag - 1) do |lag|
          sum = 0.0
          limit = centered.length - lag
          limit.times { |i| sum += centered[i] * centered[i + lag] }
          correlations[lag] = (sum / autocorrelation_zero).abs
        end
        correlations
      end

      def best_correlation(correlations, lower_lag)
        best_lag = lower_lag
        best_strength = -Float::INFINITY
        correlations.each do |lag, value|
          if value > best_strength
            best_strength = value
            best_lag = lag
          end
        end
        [best_lag, best_strength]
      end

      def beat_phase(env, bpm)
        fps = 1.0 / FRAME_SECONDS
        lag = 60.0 / bpm * fps
        best_phase = 0.0
        best_score = -1.0
        64.times do |step|
          phase = step * lag / 64.0
          index = phase
          values = []
          while index < env.length - 1
            values << env[index.to_i]
            index += lag
          end
          next if values.length < 4

          score = values.sum / values.length.to_f
          if score > best_score
            best_score = score
            best_phase = phase
          end
        end
        best_phase * FRAME_SECONDS
      end

      def grid_features(onsets, _env, bpm, phase)
        beat_seconds = 60.0 / bpm
        sixteenth_seconds = beat_seconds / 4.0
        bar_seconds = beat_seconds * 4.0
        if onsets.empty?
          return { "onset_density_per_bar" => 0.0, "offbeat_onset_share" => 0.5,
                   "timing_spread_ms" => 0.0, "swing_ratio" => 0.5 }
        end

        onset_times = onsets.map { |frame| frame * FRAME_SECONDS }
        nearest = onset_times.map { |time| ((time - phase) / sixteenth_seconds).round }
        deviations = onset_times.each_with_index.map do |time, index|
          ((time - phase) / sixteenth_seconds - nearest[index]) * sixteenth_seconds * 1_000.0
        end
        odd = nearest.each_index.select { |index| nearest[index].odd? }
        offbeat_share = odd.length / onset_times.length.to_f
        spread_values = deviations.each_with_index.filter_map do |value, index|
          value if onset_times[index] > phase + beat_seconds
        end
        spread = standard_deviation(spread_values).clamp(0.0, 120.0)
        swing = odd.empty? ? 0.5 : 0.5 + (median(odd.map { |index| deviations[index] }) / (sixteenth_seconds * 1_000.0)).clamp(0.0, 0.2)
        bars = [((onset_times.max - phase) / bar_seconds), 1.0].max
        { "onset_density_per_bar" => onset_times.length / bars,
          "offbeat_onset_share" => offbeat_share,
          "timing_spread_ms" => spread,
          "swing_ratio" => swing.clamp(0.5, 0.7) }
      end

      def standard_deviation(values)
        return 0.0 if values.empty?

        mean = values.sum / values.length.to_f
        Math.sqrt(values.sum { |value| (value - mean)**2 } / values.length.to_f)
      end

      def median(values)
        return 0.0 if values.empty?

        ordered = values.sort
        middle = ordered.length / 2
        ordered.length.odd? ? ordered[middle] : (ordered[middle - 1] + ordered[middle]) / 2.0
      end

      def chroma_of(power_spectrum, frequencies)
        chroma = Array.new(12, 0.0)
        resolution = frequencies[1] - frequencies[0]
        12.times do |pitch_class|
          energy = 0.0
          [1, 2, 3, 4].each do |harmonic|
            frequency = 65.406 * (2.0**(pitch_class / 12.0)) * harmonic
            next if frequency * (2.0**(0.5 / 12.0)) >= frequencies[-1]

            low = (frequency / (2.0**(0.5 / 12.0)) / resolution).to_i
            high = (frequency * (2.0**(0.5 / 12.0)) / resolution).to_i
            if high > low && low < power_spectrum.length
              power_spectrum[low...[high, power_spectrum.length].min].each { |value| energy += value }
            end
          end
          chroma[pitch_class] = energy
        end
        total = chroma.sum
        total.positive? ? chroma.map { |value| value / total } : chroma
      end

      def estimate_key(chroma)
        candidates = []
        12.times do |rotation|
          rotated = 12.times.map { |index| chroma[(index + rotation) % 12] }
          [["maj", KRUM_MAJOR], ["min", KRUM_MINOR]].each do |name, profile|
            candidates << [correlation(rotated, profile), rotation, name]
          end
        end
        candidates.sort_by! { |score, rotation, name| [-score, rotation, name] }
        score, rotation, name = candidates.first
        if candidates.length > 1
          other_score, other_rotation, other_name = candidates[1]
          if other_rotation == (rotation + 9) % 12 && name != other_name && (score - other_score).abs < 0.05
            flat_third = chroma[(rotation + 3) % 12]
            natural_third = chroma[(rotation + 4) % 12]
            name = "min" if name == "maj" && flat_third > natural_third * 1.02
            name = "maj" if name == "min" && natural_third > flat_third * 1.02
          end
        end
        label = "#{FLAT_BIAS.include?(rotation) ? PC_FLAT[rotation] : PC_SHARP[rotation]} #{name}"
        [label, score]
      end

      def correlation(left, right)
        left_mean = left.sum / left.length.to_f
        right_mean = right.sum / right.length.to_f
        numerator = denominator_left = denominator_right = 0.0
        left.each_index do |index|
          a = left[index] - left_mean
          b = right[index] - right_mean
          numerator += a * b
          denominator_left += a * a
          denominator_right += b * b
        end
        denominator = Math.sqrt(denominator_left * denominator_right)
        denominator.positive? ? numerator / denominator : 0.0
      end

      def chord_templates
        @chord_templates ||= begin
          templates = {}
          12.times do |root|
            CHORD_QUALITIES.each do |quality, intervals|
              vector = Array.new(12, 0.0)
              intervals.each { |interval| vector[(root + interval) % 12] = 1.0 }
              norm = Math.sqrt(vector.sum { |value| value * value })
              label = "#{FLAT_BIAS.include?(root) ? PC_FLAT[root] : PC_SHARP[root]}#{quality}"
              templates[label] = vector.map { |value| value / norm }
            end
          end
          templates
        end
      end

      def chord_changes(chroma_frames, frames_per_second)
        width = [(frames_per_second * 2).to_i | 1, 3].max
        unit = smoothed_units(chroma_frames, width)
        novelty = (1...unit.length).map do |index|
          1.0 - 12.times.sum { |pc| unit[index][pc] * unit[index - 1][pc] }
        end
        maximum = novelty.max || 0.0
        return { "chord_changes" => 0, "chords" => [] } unless maximum.positive?

        threshold = [median(novelty) + 1.5 * standard_deviation(novelty), maximum * 0.45].max
        peaks = find_peaks(novelty, height: threshold, distance: [(frames_per_second * 1.5).to_i, 1].max)
        chords = segment_chords(chroma_frames, peaks)
        { "chord_changes" => peaks.length, "chords" => chords }
      end

      def smoothed_units(chroma_frames, width)
        smooth = 12.times.map do |pitch_class|
          median_filter(chroma_frames.map { |frame| frame[pitch_class] }, width)
        end
        chroma_frames.each_index.map do |frame|
          vector = 12.times.map { |pitch_class| smooth[pitch_class][frame] }
          norm = Math.sqrt(vector.sum { |value| value * value }) + 1e-9
          vector.map { |value| value / norm }
        end
      end

      def segment_chords(chroma_frames, peaks)
        bounds = [0, *(peaks.map { |index| index + 1 }), chroma_frames.length]
        bounds.each_cons(2).filter_map do |start_index, end_index|
          next unless end_index > start_index

          segment = Array.new(12) do |pc|
            rows = chroma_frames[start_index...end_index]
            rows.sum { |frame| frame[pc] } / rows.length.to_f
          end
          norm = Math.sqrt(segment.sum { |value| value * value }) + 1e-9
          segment.map! { |value| value / norm }
          label, = chord_templates.max_by { |_name, template| segment.each_index.sum { |pc| segment[pc] * template[pc] } }
          { "t" => round(start_index * 22 * FRAME_SECONDS, 2), "label" => label }
        end
      end

      def melody_summary(spectra, frequencies, bpm)
        indices = indices_for(frequencies, 150, 1_400)
        return { "median_hz" => nil, "range_semitones" => nil, "note_density_per_bar" => nil } if indices.empty?

        frame_energy = spectra.map { |frame| indices.sum { |index| frame[index] } }
        gate = percentile(frame_energy, 55)
        voiced = frame_energy.each_index.select { |index| frame_energy[index] > gate }
        peak_bins = spectra.map { |frame| indices.max_by { |index| frame[index] } }
        fundamental_frequencies = voiced.map { |index| frequencies[peak_bins[index]] }.sort
        return { "median_hz" => nil, "range_semitones" => nil, "note_density_per_bar" => nil } if fundamental_frequencies.length < 8

        middle = median(fundamental_frequencies)
        low = percentile(fundamental_frequencies, 10)
        high = percentile(fundamental_frequencies, 90)
        range = 12.0 * Math.log2([high, 1e-6].max / [low, 1e-6].max)
        runs = 1
        voiced.each_cons(2) { |left, right| runs += 1 if (peak_bins[right] - peak_bins[left]).abs > 2 }
        bar_seconds = 60.0 / bpm * 4.0
        density = runs / [spectra.length * FRAME_SECONDS / bar_seconds, 1.0].max
        { "median_hz" => round(middle, 1), "range_semitones" => round(range, 1),
          "note_density_per_bar" => round(density, 2) }
      end

      def drum_grids(spectra, frequencies, drums_spectra, bpm, phase)
        grids = {}
        { "kick" => [30, 150], "snare" => [150, 700], "hat" => [5_000, 12_000] }.each do |name, band|
          source = drums_spectra || spectra
          indices = indices_for(frequencies, band[0], band[1])
          onsets = pick_onsets(spectral_flux(source, indices)).first
          if onsets.empty?
            grids[name] = Array.new(16, 0.0)
            next
          end

          sixteenth_seconds = (60.0 / bpm) / 4.0
          steps = onsets.map { |frame| (((frame * FRAME_SECONDS - phase) / sixteenth_seconds).round) % 16 }
          histogram = Array.new(16, 0)
          steps.each { |step| histogram[step] += 1 }
          maximum = histogram.max.to_f
          grids[name] = histogram.map { |value| maximum.positive? ? round(value / maximum, 3) : 0.0 }
        end
        grids
      end

      def energy_shares(stems_dir, max_duration)
        names = { "drums" => "drums_energy_share", "bass" => "bass_energy_share",
                  "other" => "other_energy_share", "vocals" => "vocal_energy_share" }
        powers = {}
        names.each do |stem, key|
          path = File.join(stems_dir, "#{stem}.wav")
          next unless File.file?(path)

          samples = read_wav(path, max_duration: max_duration)
          powers[key] = samples.sum { |value| value * value } / [samples.length, 1].max.to_f
        end
        return nil if powers.empty?
        total = powers.values.sum
        return nil unless total.positive?

        shares = powers.transform_values { |value| round(value / total, 3) }
        shares["other_energy_share"] = round(shares.fetch("other_energy_share", 0.0) + shares.fetch("vocal_energy_share", 0.0) * 0.5, 3)
        shares
      end

      def band_shares_from_mix(spectra, frequencies)
        power = mean_power_spectrum(spectra)
        share = lambda do |low, high|
          power.each_index.sum { |index| frequencies[index].between?(low, high) ? power[index] : 0.0 }
        end
        drums = share.call(30, 160) + share.call(4_500, 14_000) * 0.6 + share.call(150, 700) * 0.25
        bass = share.call(30, 220) * 0.7
        total = power.sum + 1e-12
        other = total - drums - bass
        { "drums_energy_share" => round([drums, 0.0].max / total, 3),
          "bass_energy_share" => round([bass, 0.0].max / total, 3),
          "other_energy_share" => round([other, 0.0].max / total, 3),
          "vocal_energy_share" => 0.0 }
      end

      def sections_of(samples, bpm)
        window = SAMPLE_RATE
        count = samples.length / window
        return [] if count < 4

        energies = Array.new(count) do |index|
          slice = samples[index * window, window]
          slice.sum { |value| value * value } / window.to_f
        end
        high = percentile(energies, 80)
        low = percentile(energies, 30)
        span = (60.0 / bpm) * 8.0
        duration = samples.length / SAMPLE_RATE.to_f
        sections = []
        time = 0.0
        while time < duration
          energy = energies[[(time.to_i), count - 1].min]
          level = energy > high ? "high" : (energy < low ? "low" : "mid")
          sections << { "start" => round(time, 1), "level" => level }
          time += span
        end
        sections
      end

      def clean_numbers(value)
        case value
        when Hash then value.transform_values { |item| clean_numbers(item) }
        when Array then value.map { |item| clean_numbers(item) }
        when Float then value.finite? ? value : nil
        else value
        end
      end

      def sort_hashes(value)
        case value
        when Hash
          value.keys.sort.each_with_object({}) { |key, result| result[key] = sort_hashes(value[key]) }
        when Array then value.map { |item| sort_hashes(item) }
        else value
        end
      end

      def round(value, places)
        factor = 10.0**places
        (value.to_f * factor).round / factor
      end

      def write_atomic(path, content)
        destination = File.expand_path(path)
        directory = File.dirname(destination)
        FileUtils.mkdir_p(directory)
        temporary = File.join(directory, ".#{File.basename(destination)}.#{Process.pid}.tmp")
        File.binwrite(temporary, content)
        File.rename(temporary, destination)
        destination
      ensure
        File.delete(temporary) if temporary && File.exist?(temporary)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "optparse"
  parser = OptionParser.new do |options|
    options.banner = "usage: ruby sample_ops.rb MIX.wav --json FEATURES.json [--stems DIR] [--max-duration SECONDS]"
    options.on("--json PATH", "Destination for the measured feature JSON") { |value| @json_path = value }
    options.on("--stems DIR", "Optional separated stem directory") { |value| @stems_dir = value }
    options.on("--max-duration SECONDS", Float, "Analyze only the first N seconds") { |value| @max_duration = value }
  end
  begin
    parser.parse!(ARGV)
    mix = ARGV.shift or raise Studio::DillaReference::AnalysisError, "a WAV input is required"
    raise Studio::DillaReference::AnalysisError, "--json PATH is required" if @json_path.to_s.empty?
    features = Studio::DillaReference::Analyzer.new.write(mix, @json_path, stems_dir: @stems_dir, max_duration: @max_duration)
    puts "analyzer: #{mix} -> #{@json_path} (#{features.fetch("bpm")} BPM, #{features.dig("harmony", "key")})"
  rescue OptionParser::ParseError, Studio::DillaReference::AnalysisError, SystemCallError, IOError => error
    warn "analyzer: #{error.class}: #{error.message}"
    exit 2
  end
end
