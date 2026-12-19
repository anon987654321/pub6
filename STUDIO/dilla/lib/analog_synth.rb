# frozen_string_literal: true

require "fileutils"

# An analogue synthesiser, built rather than borrowed: oscillators, a resonant
# four-pole low-pass ladder, ADSR envelopes, detune and drift. Restored from
# the old engine's lib/analog_synth.rb. Self-contained; renders to a WAV file
# through ffmpeg, or note-by-note into sample buffers.
module Dilla
  module AnalogSynth
    extend self

    RATE = defined?(SAMPLE_RATE) ? SAMPLE_RATE : 44_100

    def wave(shape, phase)
      case shape
      when :saw   then (2.0 * phase) - 1.0
      when :square then phase < 0.5 ? 1.0 : -1.0
      when :triangle then phase < 0.5 ? (4.0 * phase) - 1.0 : 3.0 - (4.0 * phase)
      else Math.sin(2.0 * Math::PI * phase)
      end
    end

    # Four-pole resonant low-pass (Moog ladder, near enough). State lives in
    # the four `z` values, so a filter is a thing with a memory.
    class Ladder
      def initialize(rate: RATE)
        @rate = rate
        @z = [0.0, 0.0, 0.0, 0.0]
      end

      def process(sample, cutoff, resonance)
        stage_hz = cutoff.clamp(20.0, @rate * 0.45)
        f = 1.0 - Math.exp(-2.0 * Math::PI * stage_hz / @rate)
        fb = resonance * 4.0

        input = sample - (fb * @z[3])
        input = Math.tanh(input)

        @z[0] += f * (input - @z[0])
        @z[1] += f * (@z[0] - @z[1])
        @z[2] += f * (@z[1] - @z[2])
        @z[3] += f * (@z[2] - @z[3])
        @z[3]
      end
    end

    Envelope = Struct.new(:attack, :decay, :sustain, :release, keyword_init: true) do
      def at(t, held)
        return 0.0 if t.negative?
        if t < attack
          attack.zero? ? 1.0 : smoothstep(t / attack)
        elsif t < attack + decay
          decay.zero? ? sustain : 1.0 - ((1.0 - sustain) * ((t - attack) / decay))
        elsif t < held
          sustain
        else
          gone = t - held
          return 0.0 if release <= 0 || gone >= release
          remaining = 1.0 - (gone / release)
          sustain * remaining * remaining
        end
      end

      def total(held) = held + release

      # A linear attack corners at the top, and a pad sustains that corner as
      # an audible click in the envelope's slope. Smoothstep starts and ends
      # with zero slope, so the attack arrives without a step.
      def smoothstep(x)
        x = x.clamp(0.0, 1.0)
        x * x * (3.0 - (2.0 * x))
      end
    end

    PATCHES = {
      moog_bass: {
        waves: %i[saw saw saw], detune: [0.0, -7.0, 5.0], octaves: [0, 0, -1],
        cutoff: 220.0, env_amount: 2400.0, resonance: 0.62, drive: 1.25,
        amp: Envelope.new(attack: 0.004, decay: 0.30, sustain: 0.55, release: 0.20),
        filter_env: Envelope.new(attack: 0.002, decay: 0.18, sustain: 0.12, release: 0.15),
      },
      poly_strings: {
        waves: %i[saw saw], detune: [-4.0, 6.0], octaves: [0, 0],
        cutoff: 1500.0, env_amount: 1800.0, resonance: 0.22, drive: 1.0,
        amp: Envelope.new(attack: 0.28, decay: 0.6, sustain: 0.78, release: 0.9),
        filter_env: Envelope.new(attack: 0.55, decay: 1.2, sustain: 0.55, release: 0.8),
      },
      e_piano: {
        waves: %i[triangle square], detune: [0.0, 3.0], octaves: [0, 1],
        cutoff: 900.0, env_amount: 2600.0, resonance: 0.18, drive: 1.1,
        amp: Envelope.new(attack: 0.003, decay: 1.4, sustain: 0.0, release: 0.5),
        filter_env: Envelope.new(attack: 0.001, decay: 0.5, sustain: 0.1, release: 0.4),
      },
      acid: {
        waves: %i[saw square], detune: [0.0, 0.0], octaves: [0, -1],
        cutoff: 180.0, env_amount: 3200.0, resonance: 0.92, drive: 1.6,
        amp: Envelope.new(attack: 0.002, decay: 0.24, sustain: 0.25, release: 0.10),
        filter_env: Envelope.new(attack: 0.001, decay: 0.22, sustain: 0.05, release: 0.10),
      },
      sub: {
        waves: %i[sine triangle], detune: [0.0, 0.0], octaves: [-1, -1],
        cutoff: 220.0, env_amount: 200.0, resonance: 0.1, drive: 1.0,
        amp: Envelope.new(attack: 0.01, decay: 0.4, sustain: 0.7, release: 0.25),
        filter_env: Envelope.new(attack: 0.01, decay: 0.3, sustain: 0.4, release: 0.2),
      },
      warm_pad: {
        waves: %i[saw saw square], detune: [-8.0, 9.0, 0.0], octaves: [0, 0, -1],
        cutoff: 520.0, env_amount: 900.0, resonance: 0.18, drive: 0.88,
        amp: Envelope.new(attack: 0.35, decay: 1.0, sustain: 0.8, release: 1.2),
        filter_env: Envelope.new(attack: 1.5, decay: 1.5, sustain: 0.6, release: 1.0),
      },
      juno_pad: {
        waves: %i[saw saw], detune: [-11.0, 13.0], octaves: [0, 0],
        cutoff: 980.0, env_amount: 700.0, resonance: 0.14, drive: 0.82,
        amp: Envelope.new(attack: 0.55, decay: 0.8, sustain: 0.82, release: 1.6),
        filter_env: Envelope.new(attack: 1.8, decay: 1.2, sustain: 0.7, release: 1.2),
      },
      prophet_pad: {
        waves: %i[saw triangle saw], detune: [-5.0, 0.0, 7.0], octaves: [0, 1, 0],
        cutoff: 640.0, env_amount: 1100.0, resonance: 0.28, drive: 0.9,
        amp: Envelope.new(attack: 0.22, decay: 0.9, sustain: 0.75, release: 1.1),
        filter_env: Envelope.new(attack: 0.9, decay: 1.4, sustain: 0.5, release: 0.9),
      },
    }.freeze

    def render_note!(left, right, patch:, hz:, at:, held:, gain: 1.0, seed: 0)
      spec = PATCHES.fetch(patch) { PATCHES.fetch(:warm_pad) }
      rng = Random.new(seed)
      voice_drift = 2.0**((rng.rand(-4.0..4.0)) / 1200.0)
      phases = spec[:waves].map { rng.rand }

      ladder = Ladder.new
      start = (at * RATE).to_i
      frames = (spec[:amp].total(held) * RATE).to_i
      return if frames < 2 || start >= left.length

      freqs = spec[:waves].each_index.map do |i|
        hz * voice_drift * (2.0**spec[:octaves][i]) * (2.0**(spec[:detune][i] / 1200.0))
      end

      render_frames!(left, right, spec, freqs, phases, ladder, frames, start, held, gain)
    end

    def render_frames!(left, right, spec, freqs, phases, ladder, frames, start, held, gain)
      level = 1.0 / spec[:waves].length
      i = 0
      while i < frames
        dest = start + i
        break if dest >= left.length

        t = i.to_f / RATE
        raw = 0.0
        spec[:waves].each_with_index do |shape, k|
          phases[k] = (phases[k] + (freqs[k] / RATE)) % 1.0
          raw += wave(shape, phases[k]) * level
        end

        cutoff = spec[:cutoff] + (spec[:env_amount] * spec[:filter_env].at(t, held))
        filtered = ladder.process(raw * spec[:drive], cutoff.clamp(30.0, 18_000.0), spec[:resonance])

        amp = spec[:amp].at(t, held) * gain
        left[dest] += filtered * amp * 0.52
        right[dest] += filtered * amp * 0.48
        i += 1
      end
    end

    def render!(notes, dest:, patch:, duration:, seed: 4242)
      return nil if notes.empty?

      frames = (duration * RATE).ceil + RATE
      left = Array.new(frames, 0.0)
      right = Array.new(frames, 0.0)

      notes.each_with_index do |note, i|
        render_note!(left, right, patch:, hz: note[:hz], at: note[:at],
                     held: note[:held], gain: note[:gain] || 1.0, seed: seed + i)
      end

      peak = 0.0
      left.each { |v| peak = v.abs if v.abs > peak }
      right.each { |v| peak = v.abs if v.abs > peak }
      return nil if peak.zero?

      scale = 0.82 / peak
      left.map! { |v| v * scale }
      right.map! { |v| v * scale }
      write!(left, right, dest)
    end

    def write!(left, right, dest)
      FileUtils.mkdir_p(File.dirname(dest))
      inter = Array.new(left.length * 2)
      i = 0
      while i < left.length
        inter[i * 2] = (left[i] * 32_767.0).round.clamp(-32_768, 32_767)
        inter[(i * 2) + 1] = (right[i] * 32_767.0).round.clamp(-32_768, 32_767)
        i += 1
      end
      IO.popen(["ffmpeg", "-y", "-v", "quiet", "-f", "s16le", "-ar", RATE.to_s,
                "-ac", "2", "-i", "-", "-c:a", "pcm_s16le", dest], "wb") do |io|
        io.write(inter.pack("s<*"))
      end
      dest
    end
  end
end

# Domain-neutral, seeded motion for analog processes.
#
# A two-pole, mean-reverting filtered-noise process. Unlike a looping LFO it
# has no period; unlike an unconstrained random walk it cannot drift without
# bound. rate_hz is the low-pass corner, depth is expressed in the caller's
# units, and one instance advances one sample at a time. The same source can
# describe tape-speed variation in audio samples and gate movement in video
# frames without pretending those domains share pixel/sample scales.
module AnalogCore
  class StochasticWalk
    LIMIT_SIGMA = 3.0
    MAX_WARM_UP = 2_000_000

    def initialize(rate_hz:, depth:, rng:, sample_rate: 44_100)
      @rate = Float(rate_hz)
      @depth = Float(depth)
      @sample_rate = Float(sample_rate)
      @rng = rng

      unless @rate.finite? && @depth.finite? && @sample_rate.finite? &&
             @rate >= 0.0 && @depth >= 0.0 && @sample_rate.positive? &&
             @sample_rate <= 768_000.0 && @rate < @sample_rate / 2.0
        raise ArgumentError, "rate, depth or sample rate is outside the supported range"
      end
      raise ArgumentError, "rng must respond to rand" unless @rng.respond_to?(:rand)

      @alpha = @rate.zero? ? 0.0 : 1.0 - Math.exp(-2.0 * Math::PI * @rate / @sample_rate)
      @state_a = 0.0
      @state_b = 0.0
      @normalizer = normalization
      warm_up unless @alpha.zero?
    rescue TypeError, RangeError => e
      raise ArgumentError, "invalid stochastic-walk parameters: #{e.message}"
    end

    def next_value
      return 0.0 if @alpha.zero? || @depth.zero?

      step
      (@state_b * @normalizer).clamp(-LIMIT_SIGMA, LIMIT_SIGMA) * @depth
    end

    def run(length)
      count = Integer(length)
      raise ArgumentError, "length must not be negative" if count.negative?

      Array.new(count) { next_value }
    rescue TypeError, ArgumentError => e
      raise e if e.message == "length must not be negative"

      raise ArgumentError, "length must be a nonnegative integer"
    end

    private

    def step
      noise = @rng.rand * 2.0 - 1.0
      @state_a += @alpha * (noise - @state_a)
      @state_b += @alpha * (@state_a - @state_b)
    end

    # For two cascaded one-pole filters driven by uniform [-1, 1] noise,
    # this is the exact stationary variance of the discrete process.
    def normalization
      return 0.0 if @alpha.zero?

      pole = 1.0 - @alpha
      variance = (@alpha**4 * (1.0 + pole**2)) /
                 (3.0 * (1.0 - pole**2)**3)
      1.0 / Math.sqrt(variance)
    end

    # Start near stationarity rather than fading in from zero. Refuse pathological
    # sub-Hz/sample-rate combinations that would require unbounded setup work.
    def warm_up
      samples = (8.0 / @alpha).ceil
      raise ArgumentError, "rate is too low for this sample rate" if samples > MAX_WARM_UP

      samples.times { step }
    end
  end
end
