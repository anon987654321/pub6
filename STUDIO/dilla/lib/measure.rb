# frozen_string_literal: true

# Mix scoring and effect-stage verification for Dilla renders.
#
# This file is deliberately self-contained: it does not require dilla.rb. The
# seven core effect checks and the null-test helpers run on their own. The
# optional colour-stage pass below is populated only when dilla.rb's
# `grade_filter` and `Outboard` are already defined (i.e. when verify-fx runs
# inside the engine), and is skipped rather than crashing when they are not.

require "fileutils"
require "open3"
require "tmpdir"

module Dilla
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