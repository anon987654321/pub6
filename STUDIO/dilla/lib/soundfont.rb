# frozen_string_literal: true

# FluidSynth / General MIDI soundfont pads and leads, restored from the old
# engine (v7-v11). Pure-Ruby SMF writer plus a bounded fluidsynth subprocess
# renders pads, keys and leads through a real soundfont bank instead of the
# native additive synth. When fluidsynth or a bank is unavailable the engine
# falls back to silence here and the native synth keeps rendering, so
# --soundfont is opt-in and default renders are untouched.
module Dilla
  module SoundFont
    extend self

    SF_DIR = File.expand_path("~/.cache/dilla-soundfonts")
    PPQN = 480
    EXTERNAL = {
      "galaxy-electric-pianos.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/galaxy-electric-pianos.sf2",
      "supersaw-collection.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/supersaw-collection.sf2",
      "giga-hq-fm-gm.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/giga-hq-fm-gm.sf2",
      "yamaha-grand-lite.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/yamaha-grand-lite.sf2",
    }.freeze

    def available?
      tool_available?("fluidsynth") && !pad_soundfont_path.nil?
    end

    def pad_soundfont_path
      return ENV["DILLA_SOUNDFONT"] if ENV["DILLA_SOUNDFONT"] && File.exist?(ENV["DILLA_SOUNDFONT"])
      cached = File.join(SF_DIR, "GeneralUser-GS.sf2")
      return cached if File.exist?(cached)
      bundled = Dir.glob("/opt/homebrew/Cellar/fluid-synth/*/share/fluid-synth/sf2/*.sf2")
                   .find { |f| f.match?(/VintageDreamsWaves-v2\.sf2\z/) }
      bundled || cached
    end

    # A voice-specific bank is used only when it is actually on disk. Returning
    # the path regardless sent fluidsynth at a file that was not there, which
    # renders silence instead of falling back to the bank that is.
    def patch_sf2_path(key)
      specific =
        case key
        when :galaxy   then File.join(SF_DIR, "galaxy-electric-pianos.sf2")
        when :supersaw then File.join(SF_DIR, "supersaw-collection.sf2")
        when :giga_fm  then File.join(SF_DIR, "giga-hq-fm-gm.sf2")
        when :yamaha   then File.join(SF_DIR, "yamaha-grand-lite.sf2")
        end
      return specific if specific && File.file?(specific)

      pad_soundfont_path
    end

    # Map a current voice name to [sf2_path, bank, program] for FluidSynth.
    # General MIDI programs: 4 = Electric Piano 1 (Rhodes), 0 = Acoustic Grand,
    # 81 = Square Lead-ish lead voice. Unknown voices land on the default bank.
    def patch_for(voice)
      key = voice.to_s.downcase
      if key.include?("rhodes") || key.include?("wurli") || key.include?("ep")
        [patch_sf2_path(:galaxy), 2, 4]
      elsif key.include?("prophet") || key.include?("pad") || key.include?("supersaw")
        [patch_sf2_path(:supersaw), 0, 0]
      elsif key.include?("piano") || key.include?("grand")
        [patch_sf2_path(:yamaha), 0, 0]
      else
        [pad_soundfont_path, 0, 4]
      end
    end

    def midi_vlq(number)
      bytes = [number & 0x7f]
      number >>= 7
      while number.positive?
        bytes.unshift((number & 0x7f) | 0x80)
        number >>= 7
      end
      bytes.pack("C*")
    end

    # notes: [{tick_on:, tick_off:, note:, vel:}] in SMF ticks at the track BPM.
    def write_smf(path, notes, program:, bank:, channel: 0, bpm:)
      tempo = (60_000_000.0 / bpm).round
      track_events = [
        [0, [0xFF, 0x51, 3].pack("C*") + [tempo].pack("N")[1..3]],
        [0, [0xB0 | channel, 0x00, bank & 0x7f].pack("C*")],
        [0, [0xC0 | channel, program & 0x7f].pack("C*")]
      ]
      last = 0
      notes.sort_by { |n| n[:tick_on] }.each do |n|
        [n[:tick_on], n[:tick_off]].each do |tick|
          delta = [tick - last, 0].max
          status = tick == n[:tick_on] ? 0x90 | channel : 0x80 | channel
          vel = tick == n[:tick_on] ? n[:vel] : 0
          track_events << [delta, [status, n[:note], vel].pack("C*")]
          last = tick
        end
      end
      track_events << [0, [0xFF, 0x2F, 0].pack("C*")]
      track_data = track_events.map { |d, b| midi_vlq(d) + b }.join
      File.binwrite(path, "MThd" + [6].pack("N") + [0, 1, PPQN].pack("n3") + "MTrk" + [track_data.bytesize].pack("N") + track_data)
      path
    end

    def ticks(seconds, bpm)
      (seconds * PPQN * bpm / 60.0).round
    end

    def note_events(ev, bpm)
      midi = Array(ev.midi)
      start = ticks(ev.time, bpm)
      length = ticks(ev.dur, bpm)
      vel = [(ev.vel.to_f * 120.0 + 7.0).round.clamp(1, 127), 127].min
      midi.map do |m|
        { tick_on: start, tick_off: start + length, note: m.to_i.clamp(0, 127), vel: }
      end
    end

    def fluidsynth_render!(out_path, sf2, midi_path, gain: 1.0)
      dry = ENV["DILLA_FS_DRY"] == "1" ? ["-o", "synth.chorus.active=0", "-o", "synth.reverb.active=0"] : []
      _out, err, status = Studio::Subprocess.capture3(
        "fluidsynth", "-ni", "-g", gain.to_s, *dry,
        "-F", out_path.to_s, "-r", SAMPLE_RATE.to_s, sf2.to_s, midi_path.to_s,
        timeout: 180
      )
      unless status.success?
        warn "dilla soundfont: fluidsynth failed on #{midi_path}: #{err.lines.last.to_s.strip}"
        return false
      end
      true
    end

    def tool_available?(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, name)) }
    end

    def decode_wav_stereo(path)
      raw, _err, status = Studio::Subprocess.capture3(
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", path,
        "-f", "f32le", "-ac", "2", "-ar", SAMPLE_RATE.to_s, "-",
        timeout: 300
      )
      return [[], []] unless status.success? && !raw.nil? && !raw.empty?
      samples = raw.unpack("e*")
      left = Array.new(samples.length / 2)
      right = Array.new(samples.length / 2)
      i = 0
      while i < left.length
        left[i] = samples[i * 2]
        right[i] = samples[(i * 2) + 1]
        i += 1
      end
      [left, right]
    end

    # Render one lane of note events to a temp WAV through fluidsynth.
    def render_lane(events, duration:, program:, bank:, bpm:, gain: 1.0, channel: 0)
      midi_path = nil
      return nil if events.empty?
      sf2 = pad_soundfont_path
      return nil unless sf2 && File.exist?(sf2) && available?
      midi_path = Tempfile.new(["dilla_sf", ".mid"]).path
      write_smf(midi_path, events.flat_map { |ev| note_events(ev, bpm) }, program:, bank:, channel:, bpm:)
      wav_path = Tempfile.new(["dilla_sf", ".wav"]).path
      ok = fluidsynth_render!(wav_path, sf2, midi_path, gain:)
      FileUtils.rm_f(midi_path) if midi_path
      return nil unless ok && File.file?(wav_path)
      wav_path
    ensure
      FileUtils.rm_f(midi_path) if midi_path
    end

    def fetch_assets!
      FileUtils.mkdir_p(SF_DIR)
      manifest_path = File.join(SF_DIR, "checksums.json")
      EXTERNAL.each { |name, url| fetch_one(manifest_path, name, url) }
      vintage_soundfont!(manifest_path)
      puts "soundfonts cached under #{SF_DIR}. Use --soundfont or DILLA_SOUNDFONT=<path>.sf2."
    end

    def fetch_one(manifest_path, name, url)
      dest = File.join(SF_DIR, name)
      if File.exist?(dest)
        puts "have: #{name}"
      else
        puts "fetching #{name}..."
        begin
          Studio::Subprocess.capture3("curl", "-sL", "--fail", "-o", dest, url, timeout: 300)
        rescue StandardError => e
          warn "warn: could not fetch #{name}: #{e.message.to_s[0, 120]}"
          return
        end
      end
      record_digest!(manifest_path, name, dest)
    end

    def vintage_soundfont!(manifest_path)
      dest = File.join(SF_DIR, "VintageDreamsWaves-v2.sf2")
      unless File.exist?(dest)
        src = Dir.glob("/opt/homebrew/Cellar/fluid-synth/*/share/fluid-synth/sf2/VintageDreamsWaves-v2.sf2").first ||
              Dir.glob("/usr/local/Cellar/fluid-synth/*/share/fluid-synth/sf2/VintageDreamsWaves-v2.sf2").first
        if src && File.exist?(src)
          FileUtils.cp(src, dest)
          puts "have: VintageDreamsWaves-v2.sf2 (from fluid-synth)"
        end
      end
      record_digest!(manifest_path, "VintageDreamsWaves-v2.sf2", dest) if File.exist?(dest)
    end

    def record_digest!(manifest_path, name, path)
      require "digest"
      record_asset!(manifest_path, name, Digest::SHA256.file(path).hexdigest)
    end

    def record_asset!(manifest_path, key, digest)
      manifest = File.exist?(manifest_path) ? JSON.parse(File.read(manifest_path)) : {}
      if manifest.key?(key) && manifest[key] != digest
        warn "warn: #{key} changed since first fetch (#{manifest[key][0, 12]}… -> #{digest[0, 12]}…)"
      else
        manifest[key] = digest
        File.write(manifest_path, JSON.pretty_generate(manifest))
      end
    end
  end
end
