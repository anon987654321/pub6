#!/usr/bin/env ruby
# frozen_string_literal: true

# A compact, clean-room beat engine for the dilla catalogue. It reads the
# existing progression, drum-pattern and kit data, but replaces the renderer:
# a four-note Rhodes voicing that voice-leads, a filtered bass, a sparse pad
# and lead, a synthetic drum kit with a real sidechain, and a short stereo
# delay instead of the old sample-flip chain.

require "json"
require "optparse"
require "tempfile"

module DillaV2
  SR = 44_100
  ROOT = File.expand_path(__dir__)
  DATA = JSON.parse(File.read(File.join(ROOT, "data/dilla.json")))
  NOTES = {
    "C" => 0, "C#" => 1, "Db" => 1, "D" => 2, "D#" => 3, "Eb" => 3,
    "E" => 4, "F" => 5, "F#" => 6, "Gb" => 6, "G" => 7, "G#" => 8,
    "Ab" => 8, "A" => 9, "A#" => 10, "Bb" => 10, "B" => 11
  }.freeze

  def self.hz(midi)
    440.0 * (2.0**((midi - 69) / 12.0))
  end

  def self.catalogue_entry(group, id)
    value = DATA.fetch(group)[id]
    return value if value.is_a?(Hash)

    raise ArgumentError, "unknown #{group} entry #{id.inspect}"
  end

  def self.saw(phase)
    2.0 * ((phase / (2.0 * Math::PI)) % 1.0) - 1.0
  end

  def self.parse_chord(symbol)
    root_text, bass_text = symbol.to_s.split("/", 2)
    match = root_text.match(/\A([A-G][#b]?)(.*)\z/)
    raise ArgumentError, "unreadable chord #{symbol.inspect}" unless match

    root = NOTES.fetch(match[1])
    quality = match[2].to_s
    intervals = extended_intervals(base_intervals(quality), quality)
    bass = bass_text ? NOTES.fetch(bass_text.strip) : root
    { root: root, intervals: intervals, bass: bass }
  end

  def self.base_intervals(quality)
    minor = quality.start_with?("m") && !quality.start_with?("maj")
    intervals = minor ? [0, 3, 7] : [0, 4, 7]
    if quality.include?("dim")
      intervals = [0, 3, 6]
    elsif quality.include?("aug")
      intervals = [0, 4, 8]
    elsif quality.include?("sus2")
      intervals = [0, 2, 7]
    elsif quality.include?("sus")
      intervals = [0, 5, 7]
    elsif quality.match?(/\A5\z/)
      intervals = [0, 7]
    end
    intervals
  end

  def self.extended_intervals(intervals, quality)
    intervals.map! { |i| i == 7 && quality.include?("b5") ? 6 : i }
    intervals.map! { |i| i == 7 && quality.include?("#5") ? 8 : i }
    plain = quality.gsub(/[b#](5|9|11|13)/, "")
    major_seventh = plain.include?("maj7") || plain.include?("maj9") || plain.include?("maj13")
    minor_seventh = plain.include?("7") || plain.match?(/\A(?:m|maj)?(?:9|11|13)/) ||
                    (plain.include?("9") && !plain.include?("add9"))
    intervals << 11 if major_seventh
    intervals << 10 if minor_seventh && !major_seventh
    intervals << 9 if plain.include?("6") && !plain.include?("13")
    intervals << 14 if plain.include?("9") || plain.include?("11") || plain.include?("13") || plain.include?("add9")
    intervals << 17 if plain.include?("11") || plain.include?("13")
    intervals << 21 if plain.include?("13")
    intervals << 13 if quality.include?("b9")
    intervals << 15 if quality.include?("#9")
    intervals << 18 if quality.include?("#11")
    intervals << 20 if quality.include?("b13")
    intervals.uniq.sort
  end

  def self.voicing(chord, previous)
    intervals = chord.fetch(:intervals)
    third = intervals.find { |i| [3, 4, 5].include?(i) } || 4
    fifth = intervals.find { |i| [6, 7, 8].include?(i) } || 7
    seventh = intervals.find { |i| [10, 11].include?(i) }
    extension = (intervals - [0, third, fifth, seventh]).max
    tones = [0, third, seventh || fifth, extension || 12].uniq
    tones = [0, third, fifth, 12] if tones.length < 4
    notes = tones.map { |tone| 60 + chord.fetch(:root) + tone }
    notes.each_with_index.map do |note, index|
      target = previous && previous[index] ? previous[index] : 62 + (index * 3)
      [note - 12, note, note + 12].select { |candidate| candidate.between?(48, 84) }
                                .min_by { |candidate| (candidate - target).abs }
    end.sort
  end

  class Buffer
    attr_reader :left, :right, :length

    def initialize(seconds)
      @length = (seconds * SR).ceil
      @left = Array.new(@length, 0.0)
      @right = Array.new(@length, 0.0)
    end

    def add(index, sample, pan = 0.0, gain = 1.0)
      return if index.negative? || index >= @length

      left_gain = Math.sqrt((1.0 - pan) / 2.0)
      right_gain = Math.sqrt((1.0 + pan) / 2.0)
      @left[index] += sample * gain * left_gain
      @right[index] += sample * gain * right_gain
    end

    def mix(other)
      @length.times do |index|
        @left[index] += other.left[index]
        @right[index] += other.right[index]
      end
    end
  end

  class Renderer
    def initialize(progression, options)
      @progression = progression
      @options = options
      @bars = options.fetch(:bars)
      @bpm = (options[:bpm] || progression.fetch("bpm")).to_f
      raise ArgumentError, "bars must be 1..128" unless @bars.between?(1, 128)
      raise ArgumentError, "BPM must be 50..200" unless @bpm.between?(50, 200)

      @chords = progression.fetch("chords")
      @loop = (progression["loop_bars"] || @chords.length).to_i
      @feel = progression["feel"] || {}
      @swing = (@feel["swing"] || 58).to_f
      @pattern = DillaV2.catalogue_entry("drum_patterns", options[:drums])
      @groove = DillaV2.catalogue_entry("groove_profiles", options[:groove])
      @kit = DillaV2.catalogue_entry("kits", options[:kit])
      @rng = Random.new(options[:seed])
      @duration = (@bars * 4 * 60.0 / @bpm) + 2.0
      @music = Buffer.new(@duration)
      @drums = Buffer.new(@duration)
      @duck = Array.new(@music.length, 1.0)
    end

    def render
      render_drums
      render_harmony
      apply_duck
      @music.mix(@drums)
      apply_delay
      master
      wav
    end

    private

    def at(beats)
      (beats * 60.0 / @bpm * SR).round
    end

    def swing_beats(step)
      step.odd? ? ((@swing - 50.0) / 100.0) * 0.5 : 0.0
    end

    def nudge_beats(lane)
      key = case lane
            when "hats", "open_hat" then "hat"
            when "soulclap" then "snare"
            else lane
            end
      (@groove.fetch("nudge", {}).fetch(key, 0).to_f / 1000.0) * @bpm / 60.0
    end

    def render_drums
      @bars.times do |bar|
        @pattern.each do |lane, hits|
          next unless hits.is_a?(Array)

          hits.each do |step, velocity|
            next unless step.is_a?(Integer) && velocity.is_a?(Numeric)

            beat = (bar * 4) + (step / 4.0) + swing_beats(step) + nudge_beats(lane)
            hit(at(beat), velocity.to_f, lane)
          end
        end
        next unless (bar + 1) % (@pattern["bust_bars"] || 4) == 0

        4.times { |i| hit(at((bar * 4) + 3.0 + (i * 0.25)), 0.32 + (i * 0.08), "snare") }
      end
    end

    def hit(index, velocity, lane)
      case lane
      when "kick" then kick(index, velocity)
      when "snare" then snare(index, velocity)
      when "ghost" then ghost(index, velocity)
      when "hats" then hat(index, velocity, false)
      when "open_hat" then hat(index, velocity, true)
      when "ride" then ride(index, velocity)
      when "perc" then perc(index, velocity)
      when "soulclap" then clap(index, velocity)
      end
    end

    def kick(index, velocity)
      decay = @kit.dig("kick", "decay").to_f
      level = @kit.dig("kick", "level").to_f
      tune = @kit.dig("kick", "tune").to_f
      count = (decay * 4 * SR).to_i
      phase = 0.0
      count.times do |i|
        x = i.to_f / SR
        frequency = 45.0 + tune + (100.0 * Math.exp(-x / 0.03))
        phase += 2.0 * Math::PI * frequency / SR
        body = Math.sin(phase) * Math.exp(-x / decay)
        click = (@rng.rand * 2.0 - 1.0) * Math.exp(-x / 0.004) * 0.3
        @drums.add(index + i, Math.tanh((body + click) * 1.6), 0.0, velocity * level)
      end
      duck(index, velocity)
    end

    def snare(index, velocity)
      decay = @kit.dig("snare", "decay").to_f
      level = @kit.dig("snare", "level").to_f
      pan = @kit.dig("snare", "pan").to_f
      count = (decay * 4 * SR).to_i
      previous = 0.0
      count.times do |i|
        x = i.to_f / SR
        body = Math.sin(2.0 * Math::PI * 185.0 * x) * Math.exp(-x / 0.07)
        noise = (@rng.rand * 2.0 - 1.0)
        high = noise - previous
        previous = noise
        @drums.add(index + i, Math.tanh((body * 0.5 + high * 0.7) * 1.4), pan, velocity * level * 0.45)
      end
    end

    def ghost(index, velocity)
      count = (0.08 * SR).to_i
      previous = 0.0
      count.times do |i|
        noise = (@rng.rand * 2.0 - 1.0)
        high = noise - previous
        previous = noise
        @drums.add(index + i, high * Math.exp(-i.to_f / SR / 0.03), 0.12, velocity * 0.18)
      end
    end

    def hat(index, velocity, open)
      decay = open ? 0.18 : @kit.dig("hat", "decay").to_f
      level = @kit.dig("hat", "level").to_f
      count = (decay * 4 * SR).to_i
      previous = 0.0
      count.times do |i|
        noise = (@rng.rand * 2.0 - 1.0)
        high = noise - previous
        previous = noise
        @drums.add(index + i, high * Math.exp(-i.to_f / SR / decay), 0.22, velocity * level * 0.55)
      end
    end

    def ride(index, velocity)
      count = (0.5 * SR).to_i
      previous = 0.0
      count.times do |i|
        x = i.to_f / SR
        noise = (@rng.rand * 2.0 - 1.0)
        high = noise - previous
        previous = noise
        bell = Math.sin(2.0 * Math::PI * 6200.0 * x) * 0.2
        @drums.add(index + i, (high * 0.6 + bell) * Math.exp(-x / 0.25), 0.3, velocity * 0.2)
      end
    end

    def perc(index, velocity)
      count = (0.12 * SR).to_i
      count.times do |i|
        x = i.to_f / SR
        tone = Math.sin(2.0 * Math::PI * 1100.0 * x) * Math.exp(-x / 0.025)
        @drums.add(index + i, tone, -0.3, velocity * 0.25)
      end
    end

    def clap(index, velocity)
      [0.0, 0.012, 0.024].each do |offset|
        count = (0.12 * SR).to_i
        count.times do |i|
          noise = @rng.rand * 2.0 - 1.0
          @drums.add(index + (offset * SR).to_i + i, noise * Math.exp(-i.to_f / SR / 0.035), -0.2, velocity * 0.2)
        end
      end
    end

    def duck(index, velocity)
      count = (0.3 * SR).to_i
      count.times do |i|
        position = index + i
        break if position >= @duck.length

        @duck[position] *= 1.0 - (0.55 * velocity * Math.exp(-i.to_f / SR / 0.12))
      end
    end

    def render_harmony
      previous = nil
      @bars.times do |bar|
        chord = DillaV2.parse_chord(@chords[bar % @loop])
        voicing = DillaV2.voicing(chord, previous)
        previous = voicing
        [0.0, 2.5].each do |beat|
          voicing.each { |midi| rhodes(at((bar * 4) + beat), midi, 0.55) }
        end
        root = 36 + chord.fetch(:bass)
        [0.0, 1.5, 2.5, 3.5].each_with_index do |beat, index|
          bass(at((bar * 4) + beat), root, index.zero? ? 0.9 : 0.7)
        end
        voicing.each { |midi| pad(at(bar * 4), midi, 0.16) }
        [1.75, 3.25].each { |beat| lead(at((bar * 4) + beat), voicing.last + 12, 0.3) }
      end
    end

    def rhodes(index, midi, velocity)
      frequency = DillaV2.hz(midi)
      duration = 1.6
      count = (duration * SR).to_i
      phase = 0.0
      modulator_phase = 0.0
      count.times do |i|
        x = i.to_f / SR
        envelope = (1.0 - Math.exp(-x / 0.004)) * Math.exp(-x / 0.8)
        envelope *= [(count - i).to_f / (0.05 * SR), 1.0].min
        modulator = Math.sin(modulator_phase) * 2.2 * Math.exp(-x / 0.22)
        modulator_phase += 2.0 * Math::PI * frequency * 2.0 / SR
        phase += 2.0 * Math::PI * frequency / SR
        sample = Math.sin(phase + modulator) * envelope
        sample *= 0.9 + (0.1 * Math.sin(2.0 * Math::PI * 4.5 * x))
        @music.add(index + i, sample, ((midi % 5) - 2) * 0.08, velocity * 0.25)
      end
    end

    def bass(index, midi, velocity)
      frequency = DillaV2.hz(midi)
      duration = 0.55
      count = (duration * SR).to_i
      phase = 0.0
      filtered = 0.0
      count.times do |i|
        x = i.to_f / SR
        envelope = (1.0 - Math.exp(-x / 0.005)) * Math.exp(-x / 0.35)
        envelope *= [(count - i).to_f / (0.04 * SR), 1.0].min
        phase += 2.0 * Math::PI * frequency / SR
        raw = (Math.sin(phase) * 0.7) + (DillaV2.saw(phase) * 0.3)
        filtered += 0.08 * (raw - filtered)
        @music.add(index + i, Math.tanh(filtered * 1.3) * envelope, 0.0, velocity * 0.35)
      end
    end

    def pad(index, midi, velocity)
      frequency = DillaV2.hz(midi)
      duration = 3.6
      count = (duration * SR).to_i
      phase = 0.0
      detuned = 0.0
      filtered = 0.0
      count.times do |i|
        x = i.to_f / SR
        envelope = (1.0 - Math.exp(-x / 0.4)) * Math.exp(-x / 2.0)
        envelope *= [(count - i).to_f / (0.4 * SR), 1.0].min
        phase += 2.0 * Math::PI * frequency / SR
        detuned += 2.0 * Math::PI * frequency * 1.005 / SR
        raw = DillaV2.saw(phase) + (DillaV2.saw(detuned) * 0.5)
        filtered += 0.03 * (raw - filtered)
        @music.add(index + i, filtered * envelope, 0.35, velocity * 0.12)
      end
    end

    def lead(index, midi, velocity)
      frequency = DillaV2.hz(midi)
      duration = 0.45
      count = (duration * SR).to_i
      phase = 0.0
      count.times do |i|
        x = i.to_f / SR
        envelope = (1.0 - Math.exp(-x / 0.01)) * Math.exp(-x / 0.22)
        envelope *= [(count - i).to_f / (0.03 * SR), 1.0].min
        phase += 2.0 * Math::PI * frequency / SR
        sample = Math.sin(phase) + (0.2 * Math.sin(phase * 2.0))
        @music.add(index + i, sample * envelope, -0.2, velocity * 0.12)
      end
    end

    def apply_duck
      @music.left.each_index do |i|
        @music.left[i] *= @duck[i]
        @music.right[i] *= @duck[i]
      end
    end

    def apply_delay
      delay = (0.24 * SR).to_i
      feedback = 0.28
      wet = 0.12
      left_delay = Array.new(@music.length, 0.0)
      right_delay = Array.new(@music.length, 0.0)
      @music.length.times do |i|
        left = i >= delay ? left_delay[i - delay] : 0.0
        right = i >= delay ? right_delay[i - delay] : 0.0
        left_delay[i] = @music.left[i] + (right * feedback)
        right_delay[i] = @music.right[i] + (left * feedback)
        @music.left[i] = (@music.left[i] * (1.0 - wet)) + (left * wet)
        @music.right[i] = (@music.right[i] * (1.0 - wet)) + (right * wet)
      end
    end

    def master
      peak = [@music.left.map(&:abs).max, @music.right.map(&:abs).max].max
      scale = peak.positive? ? 0.89 / peak : 1.0
      fade = (0.01 * SR).to_i
      @music.length.times do |i|
        edge = [i.to_f / fade, (@music.length - 1 - i).to_f / fade, 1.0].min
        @music.left[i] = Math.tanh(@music.left[i] * scale * 1.1) * edge
        @music.right[i] = Math.tanh(@music.right[i] * scale * 1.1) * edge
      end
    end

    def wav
      samples = Array.new(@music.length * 2)
      @music.length.times do |i|
        samples[i * 2] = (@music.left[i].clamp(-1.0, 1.0) * 32_767).round
        samples[(i * 2) + 1] = (@music.right[i].clamp(-1.0, 1.0) * 32_767).round
      end
      data = samples.pack("s<*")
      header = "RIFF" + [36 + data.bytesize].pack("V") + "WAVEfmt " +
               [16, 1, 2, SR, SR * 4, 4, 16].pack("VvvVVvv") + "data" + [data.bytesize].pack("V")
      header + data
    end
  end

  def self.select_progression(id)
    progressions = DATA.fetch("progressions")
    match = progressions.find { |progression| progression.fetch("id") == id }
    if !match && /\A[0-9]+\z/.match?(id)
      number = Integer(id, 10)
      match = progressions[number - 1] if number.between?(1, progressions.length)
    end
    match || raise(ArgumentError, "unknown progression #{id.inspect}; see --list")
  end

  def self.write_new_wav(path)
    destination = File.expand_path(path)
    exists = begin
      File.lstat(destination)
    rescue Errno::ENOENT
      false
    end
    raise Errno::EEXIST, destination if exists

    Tempfile.create([".dilla-v2-", ".wav"], File.dirname(destination), binmode: true) do |file|
      file.write(yield)
      file.flush
      file.fsync
      # Publish complete bytes without replacing a file created during render.
      File.link(file.path, destination)
    end
  end

  def self.parse_options(argv)
    options = {
      progression: "blue_hour", bars: 8, out: "dilla_v2.wav",
      seed: 7, drums: "dilla_shadow_full", groove: "dilla_shadow", kit: "kit_dust", bpm: nil
    }
    parser = OptionParser.new do |opts|
      opts.banner = "Usage: ruby engine_v2.rb [--progression ID|N] [--bars N] [--out NEW_PATH]"
      opts.on("--progression ID") { |value| options[:progression] = value }
      opts.on("--bars N", Integer) { |value| options[:bars] = value }
      opts.on("--bpm N", Float) { |value| options[:bpm] = value }
      opts.on("--seed N", Integer) { |value| options[:seed] = value }
      opts.on("--drums ID") { |value| options[:drums] = value }
      opts.on("--groove ID") { |value| options[:groove] = value }
      opts.on("--kit ID") { |value| options[:kit] = value }
      opts.on("--out PATH") { |value| options[:out] = value }
      opts.on("--list") { options[:list] = true }
    end
    parser.parse!(argv)
    raise ArgumentError, "unexpected arguments: #{argv.join(' ')}" unless argv.empty?

    options
  end

  def self.main(argv)
    options = parse_options(argv)
    if options[:list]
      DATA.fetch("progressions").each_with_index { |p, i| puts "#{i + 1} #{p["id"]} #{p["title"]}" }
      return 0
    end

    progression = select_progression(options.fetch(:progression))
    write_new_wav(options.fetch(:out)) { Renderer.new(progression, options).render }
    puts "dilla_v2: #{progression["id"]} #{options[:bars]} bars -> #{options[:out]}"
    0
  rescue OptionParser::ParseError, ArgumentError, Errno::EEXIST => error
    warn "dilla_v2: REFUSED: #{error.message}"
    3
  rescue SystemCallError, IOError => error
    warn "dilla_v2: FAIL: #{error.message}"
    1
  end
end

exit(DillaV2.main(ARGV)) if $PROGRAM_NAME == __FILE__
