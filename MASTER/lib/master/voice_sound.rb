# frozen_string_literal: true

require "yaml"
require "tmpdir"
require_relative "production_host"
require_relative "process_runner"

module Master

  class Voice
    module BootSound
      # The startup sound's signal chain after the voices: the pad's lowpass sweep, the room, the tape, the
      # master fades and the fixed-gain normalisation, plus the bit crush and sample-and-hold of the bells.
      # Every stage takes channels of floats and returns new ones, so the render reads as a pipeline.
      module Dsp
        RATE = 22_050
        TAU = Math::PI * 2

        module_function

        def raised_cosine(phase)
          return 0.0 unless phase.positive?
          return 1.0 if phase >= 1

          0.5 - (0.5 * Math.cos(Math::PI * phase))
        end

        # A one-pole lowpass whose cutoff opens exponentially from from_hz to to_hz over sweep_ms, then
        # settles linearly to settle_hz over settle_ms.
        def lowpass_sweep(samples, filter)
          state = 0.0
          samples.each_with_index.map do |sample, i|
            coefficient = 1 - Math.exp(-TAU * cutoff(filter, i.to_f / RATE) / RATE)
            state += coefficient * (sample - state)
          end
        end

        def cutoff(filter, seconds)
          from = filter.fetch("from_hz").to_f
          to = filter.fetch("to_hz").to_f
          sweep = filter.fetch("sweep_ms") / 1000.0
          return from * ((to / from)**(seconds / sweep)) if seconds < sweep

          settled = [(seconds - sweep) * 1000.0 / filter.fetch("settle_ms"), 1.0].min
          to - ((to - filter.fetch("settle_hz")) * settled)
        end

        # A Schroeder room: damped combs in parallel, then allpasses in series. Left and right use different
        # delay lengths, which is where the width comes from.
        def room(stereo, room)
          stereo.zip(%w[left right]).map do |channel, side|
            wet = allpasses(combs(channel, room, delays: room.fetch("combs_#{side}")), room.fetch("allpasses_#{side}"))
            channel.each_with_index.map { |dry, i| (dry * room.fetch("dry")) + (wet[i] * room.fetch("wet")) }
          end
        end

        def combs(channel, room, delays:)
          out = Array.new(channel.size, 0.0)
          delays.each { |delay| comb_into(out, channel, room:, delay:) }
          out.map { |sample| sample / delays.size }
        end

        def comb_into(out, channel, room:, delay:)
          buffer = Array.new(delay, 0.0)
          damping = room.fetch("damping")
          damped = 0.0

          channel.each_with_index do |sample, i|
            delayed = buffer[i % delay]
            damped = (delayed * (1 - damping)) + (damped * damping)
            buffer[i % delay] = sample + (room.fetch("feedback") * damped)
            out[i] += delayed
          end
        end

        def allpasses(channel, delays)
          delays.reduce(channel) do |signal, delay|
            buffer = Array.new(delay, 0.0)

            signal.each_with_index.map do |sample, i|
              out = (-0.5 * sample) + buffer[i % delay]
              buffer[i % delay] = sample + (0.5 * out)
              out
            end
          end
        end

        # Soft saturation and a lowpassed hiss that fades in with the pad. The noise is seeded, so the render
        # stays deterministic.
        def tape(stereo, tape, swell:)
          hiss = hiss_source(tape)
          drive = tape.fetch("drive")

          stereo.map do |channel|
            channel.each_with_index.map do |sample, i|
              (Math.tanh(drive * sample) / drive) + (hiss.call * raised_cosine(i.to_f / RATE / swell))
            end
          end
        end

        # One smoothed noise stream that runs on through both channels, as the hiss always has.
        def hiss_source(tape)
          random = ::Random.new(tape.fetch("seed"))
          smoothing = tape.fetch("hiss_smoothing")
          level = 10**(tape.fetch("hiss_dbfs") / 20.0)
          noise = 0.0
          -> { (noise += smoothing * (((random.rand * 2) - 1) - noise)) * level }
        end

        # A raised-cosine fade over everything at both ends, so not even the room or the hiss starts hard.
        def master(stereo, master)
          frames = stereo.first.size
          fade_in = master.fetch("fade_in_ms") * RATE / 1000.0
          tail = master.fetch("tail_ms") * RATE / 1000.0

          stereo.map do |channel|
            channel.each_with_index.map do |sample, i|
              sample * raised_cosine(i / fade_in) * raised_cosine((frames - i) / tail)
            end
          end
        end

        # One fixed gain from the measured peak, so the render stays deterministic.
        def normalise(stereo, ceiling_dbfs)
          peak = stereo.flatten.map(&:abs).max
          return stereo unless peak.positive?

          gain = (10**(ceiling_dbfs / 20.0)) / peak
          stereo.map { |channel| channel.map { |sample| (sample * gain).clamp(-1.0, 1.0) } }
        end

        # Apply a per-sample expression, replacing each sample with its result.
        # The expression receives the sample as `s` and the index as `i`.
        def aeval(samples, expression)
          samples.each_with_index.map { |s, i| eval_with_guard(expression, s, i) }
        end

        # Evaluate a restricted per-sample expression: numbers, `s`, `i`, the
        # operators + - * / ** and parentheses. Anything outside that grammar
        # returns the original sample. No Ruby is executed.
        def eval_with_guard(expression, s, i)
          Parser.new(expression, s, i).parse
        rescue StandardError, ScriptError
          s
        end

        # Tiny recursive-descent parser for the arithmetic subset above.
        class Parser
          def initialize(expression, s, i)
            @s = s
            @i = i
            tokenise(expression)
            @pos = 0
          end

          def parse
            value = additive
            fail "trailing input" unless at_end?
            value
          end

          private

          def tokenise(text)
            @tokens = []
            scanner = Scanner.new(text)
            while (token = scanner.next)
              @tokens << token
            end
          end

          def peek
            @tokens[@pos]
          end

          def at_end?
            @pos >= @tokens.size
          end

          def take
            token = @tokens[@pos]
            @pos += 1 if token
            token
          end

          def additive
            value = multiplicative
            loop do
              token = peek
              break unless token == "+" || token == "-"
              @pos += 1
              rhs = multiplicative
              value = token == "+" ? value + rhs : value - rhs
            end
            value
          end

          def multiplicative
            value = power
            loop do
              token = peek
              break unless token == "*" || token == "/" || token == "%"
              @pos += 1
              rhs = power
              value = case token
                       when "*" then value * rhs
                       when "/" then value / rhs
                       else value % rhs
                       end
            end
            value
          end

          def power
            value = unary
            if peek == "**"
              @pos += 1
              value = value ** unary
            end
            value
          end

          def unary
            token = peek
            if token == "-"
              @pos += 1
              -unary
            elsif token == "+"
              @pos += 1
              unary
            else
              primary
            end
          end

          def primary
            token = take
            case token
            when nil then fail "unexpected end"
            when "(" then
              value = additive
              fail "unclosed parenthesis" unless take == ")"
              value
            when "s" then @s
            when "i" then @i
            else
              begin
                Float(token)
              rescue ArgumentError
                fail "unknown token #{token.inspect}"
              end
            end
          end
        end

        # Lexer that keeps numbers and operators separate.
        class Scanner
          OPERATORS = %w[** + - * / % ( ) s i].freeze

          def initialize(text)
            @text = text
            @pos = 0
          end

          def next
            skip_whitespace
            return nil if @pos >= @text.size

            char = @text[@pos]
            if digit?(char) || (char == "." && digit?(@text[@pos + 1]))
              start = @pos
              @pos += 1 while @pos < @text.size && (digit?(@text[@pos]) || @text[@pos] == ".")
              @text[start...@pos]
            elsif @text[@pos, 2] == "**"
              @pos += 2
              "**"
            elsif OPERATORS.include?(char)
              @pos += 1
              char
            else
              fail "unexpected character #{char.inspect}"
            end
          end

          private

          def skip_whitespace
            @pos += 1 while @pos < @text.size && @text[@pos] =~ /\s/
          end

          def digit?(char)
            char =~ /\A[0-9]\z/
          end
        end

        # Bit crusher: reduce each sample to `bits` bits of resolution, then
        # hold each output for `rate` samples (sample-and-hold on the same
        # clock). Lower bits and lower rate both add grit.
        def acrusher(samples, bits, rate)
          levels = (2**(bits - 1)).to_f
          held = 0.0
          samples.each_with_index.map do |sample, i|
            if (i % rate).zero?
              q = (sample * levels).round
              q = levels - 1 if q >= levels
              q = -levels + 1 if q <= -levels
              held = q / levels
            end
            held
          end
        end

        # Resample by dropping or duplicating frames. from_rate/to_rate is the
        # playback-speed ratio; 1.0 is unchanged, 2.0 plays twice as fast.
        def asetrate(samples, from_rate, to_rate)
          ratio = from_rate.to_f / to_rate.to_f
          out = []
          i = 0.0
          while i < samples.size
            out << samples[i.round]
            i += ratio
          end
          out
        end

        # Change tempo without changing pitch: resample at `tempo` ratio, so
        # tempo 0.5 stretches (more samples) and tempo 2.0 compresses (fewer
        # samples). Overlap-free, no resynthesis, deterministic.
        def atempo(samples, tempo)
          ratio = tempo.to_f
          out = []
          i = 0.0
          while i < samples.size
            out << samples[i.round]
            i += ratio
          end
          out
        end

        # Frequency modulation: each sample shifts the carrier phase by
        # `index` times the sample value, so the output is a carrier whose
        # instantaneous frequency follows the input. Deterministic and
        # sample-exact; `rate` is the sample rate in Hz.
        def fm_modulate(samples, carrier_hz, index, rate)
          phase = 0.0
          step = TAU * carrier_hz / rate
          samples.each_with_index.map do |sample, i|
            phase += step + index * sample
            Math.sin(phase)
          end
        end

        def crush(sample, bits)
          levels = (2**(bits - 1)).to_f
          (sample * levels).round / levels
        end

        # Sample-and-hold: every `every` samples the value is taken and kept, a lower rate on the same clock.
        def hold(samples, every)
          held = 0.0
          samples.each_with_index.map { |sample, i| (i % every).zero? ? (held = sample) : held }
        end
      end
    end
  end

  class Voice
    # The original Lysbue score and signal chain.
    # Render only on explicit request, off production, with no network or cache.
    module BootSound
      RATE = Dsp::RATE
      TAU = Dsp::TAU
      SCORE = File.expand_path("../../data/voice_sound.yml", __dir__)

      module_function

      def config = YAML.safe_load_file(SCORE).fetch("boot_sound")

      def surface_settings(settings, surface) = settings.fetch("surfaces").fetch(surface.to_s)

      def render_file(path, surface: :cli, env: ENV)
        raise ArgumentError, "voice rendering prohibited on production" if ProductionHost.detected?(env: env)
        raise ArgumentError, "surface must be cli or web" unless %i[cli web].include?(surface)

        bytes = wav(render(config, surface:))
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(bytes) }
        bytes.bytesize
      end

      def play(env: ENV, runner: ProcessRunner)
        return false if ProductionHost.detected?(env: env)
        return false if env["MASTER_TTS"] == "0" || env["MASTER_BOOT_SOUND"] == "0"

        player = %w[afplay ffplay].filter_map do |name|
          env.fetch("PATH", "").split(File::PATH_SEPARATOR).filter_map do |dir|
            path = File.expand_path(name, dir)
            path if File.file?(path) && File.executable?(path)
          end.first
        end.first
        return false unless player

        Dir.mktmpdir("master-chime-") do |dir|
          file = File.join(dir, "lysbue.wav")
          render_file(file, env: env)
          argv = File.basename(player) == "afplay" ? [player, file] :
            [player, "-nodisp", "-autoexit", "-loglevel", "error", file]
          _, code = runner.capture(argv, cwd: dir, timeout: 15)
          code.zero?
        end
      end

      # [left, right], scaled so the louder channel peaks at the surface's ceiling_dbfs.
      def render(settings, surface: :cli)
        shape = surface_settings(settings, surface)
        pad = notes_for(settings, shape:, layer: "pad")
        stereo = mix(settings, pad:, bells: notes_for(settings, shape:, layer: "bells"),
                               frames: (shape.fetch("seconds") * RATE).round)

        stereo = Dsp.room(stereo, settings.fetch("room"))
        stereo = Dsp.tape(stereo, settings.fetch("tape"), swell: pad.first.fetch("attack_ms") / 1000.0)
        Dsp.normalise(Dsp.master(stereo, settings.fetch("master")), shape.fetch("ceiling_dbfs"))
      end

      # The pad goes through the lowpass sweep; the bells bypass it.
      def mix(settings, pad:, bells:, frames:)
        swept = bus(pad, frames).map { |channel| Dsp.lowpass_sweep(channel, settings.fetch("filter")) }
        swept.zip(bus(bells, frames)).map { |one, other| one.zip(other).map(&:sum) }
      end

      # A layer's notes over its defaults, with the surface's overrides between the two: a surface key
      # named "<layer>_<field>" sets that field, and one named after the layer keeps only that many notes.
      def notes_for(settings, shape:, layer:)
        defaults = settings.fetch(layer)
        base = defaults.except("notes").merge(surface_overrides(shape, layer))
        notes = defaults.fetch("notes").map { |note| base.merge(note) }
        notes.first(shape.fetch(layer, notes.size))
      end

      def surface_overrides(shape, layer)
        prefix = "#{layer}_"
        shape.filter_map { |key, value| [key.delete_prefix(prefix), value] if key.start_with?(prefix) }.to_h
      end

      def bus(notes, frames)
        out = [Array.new(frames, 0.0), Array.new(frames, 0.0)]

        notes.each_with_index do |note, order|
          note.fetch("copies", [{}]).each do |copy|
            voiced = note.merge(copy)
            pan_into(out, voice(voiced, frames:, order:), pan: voiced.fetch("pan", 0.5))
          end
        end
        out
      end

      # Equal-power pan, 0 hard left and 1 hard right.
      def pan_into(out, mono, pan:)
        left = Math.cos(pan * Math::PI / 2)
        right = Math.sin(pan * Math::PI / 2)
        mono.each_with_index do |sample, i|
          out[0][i] += sample * left
          out[1][i] += sample * right
        end
      end

      # One two-operator FM voice over the whole render, silent before its onset. The phases accumulate,
      # so the wow bends the pitch without a glitch.
      def voice(note, frames:, order: 0)
        out = oscillate(plan(note, order), frames)
        note["crush"] ? crushed(out, note) : out
      end

      def oscillate(plan, frames)
        out = Array.new(frames, 0.0)
        carrier = modulator = 0.0

        (plan[:start]...frames).each do |i|
          step = frequency(plan, i.to_f / RATE) / RATE
          carrier += step
          modulator += step * plan[:ratio]
          out[i] = sample(plan, (i - plan[:start]).to_f / RATE, carrier:, modulator:)
        end
        out
      end

      def crushed(samples, note)
        Dsp.hold(samples.map { |sample| Dsp.crush(sample, note.fetch("crush_bits")) }, note.fetch("hold", 1))
      end

      def sample(plan, seconds, carrier:, modulator:)
        tone = Math.sin((TAU * carrier) + (index_at(plan, seconds) * Math.sin(TAU * modulator)))
        tone * envelope(plan, seconds) * plan[:gain]
      end

      def plan(note, order)
        onset = (note.fetch("at_ms") + note.fetch("shift_ms", 0)) / 1000.0
        release_at = note["release_at_ms"] ? (note["release_at_ms"] / 1000.0) - onset : 0.0
        { start: (onset * RATE).round, onset:, order:, note:, release_at:,
          freq: midi_hz(note.fetch("midi")) * cents(note.fetch("detune_cents", 0)),
          ratio: note.fetch("ratio"), gain: note.fetch("gain"), wow: note["wow"] }
      end

      def midi_hz(midi) = 440.0 * (2.0**((midi - 69) / 12.0))

      def cents(amount) = 2.0**(amount / 1200.0)

      def frequency(plan, absolute)
        wow = plan[:wow]
        return plan[:freq] unless wow

        plan[:freq] * cents(wow.fetch("cents") * Math.sin((TAU * wow.fetch("hz") * absolute) + plan[:order]))
      end

      # A raised-cosine rise over attack_ms, a hold, then an exponential release with a time constant of
      # release_ms from release_at_ms; without release_at_ms the release starts at the onset, as a bell's does.
      def envelope(plan, seconds)
        note = plan[:note]
        rise = Dsp.raised_cosine(seconds * 1000.0 / note.fetch("attack_ms"))
        after = seconds - plan[:release_at]
        after.positive? ? rise * Math.exp(-after * 1000.0 / note.fetch("release_ms")) : rise
      end

      # The modulation index, which sets the brightness. With index_peak it swells from index_from to the
      # peak over index_ms and falls to index_to over index_fall_ms, as a brass note does; without it, it
      # decays from index_from toward index_to with a time constant of index_ms, as a bell does.
      def index_at(plan, seconds)
        note = plan[:note]
        span = note.fetch("index_ms") / 1000.0
        return brass_index(note, seconds:, span:) if note["index_peak"]

        to = note.fetch("index_to")
        to + ((note.fetch("index_from") - to) * Math.exp(-seconds / span))
      end

      def brass_index(note, seconds:, span:)
        from = note.fetch("index_from")
        peak = note.fetch("index_peak")
        fall = Dsp.raised_cosine((seconds - span) * 1000.0 / note.fetch("index_fall_ms"))
        from + ((peak - from) * Dsp.raised_cosine(seconds / span)) - ((peak - note.fetch("index_to")) * fall)
      end

      def wav(channels)
        count = channels.size

        pcm = channels.first.each_index.flat_map { |i| channels.map { |ch| (ch[i] * 32_767).round } }.pack("s<*")
        header = ["RIFF", 36 + pcm.bytesize, "WAVE", "fmt ", 16, 1, count, RATE, RATE * 2 * count, 2 * count, 16,
                  "data", pcm.bytesize]
        header.pack("a4Va4a4VvvVVvva4V") + pcm
      end
    end
  end
end
