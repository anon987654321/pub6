# frozen_string_literal: true

require "digest"
require "yaml"

module Master
  class Voice
    # Speech-only respelling. Never changes the transcript.
    module Shaping
      Line = Struct.new(:text, :rate, :pitch)

      # Strunk and White for the ear: drop flattery, filler and wordy phrasing.
      # Preserve limits, negation, modality and intensity (only, just, very).
      CONCISE = {
        "en" => [
          [/\A(?:certainly|of course|absolutely|great question|sure thing|good question)[!,.]\s*/i, ""],
          [/\b(?:in summary|notably|importantly|it is worth noting that|it's worth noting that|needless to say),?\s*/i, ""],
          [/\b(?:basically|(?<!not )(?<!n't )(?<!n’t )really)\s+/i, ""],
          [/\bin order to\b/i, "to"], [/\bdue to the fact that\b/i, "because"],
          [/\bat this point in time\b/i, "now"], [/\ba number of\b/i, "several"],
          [/,?\s*(?:as a result|for this reason|accordingly|in effect)\./i, "."],
        ],
        "nb" => [
          [/\b(?:liksom)\s+/i, ""],
          [/\bfor å kunne\b/i, "for å"],
        ],
      }.freeze

      # Performance is seeded by the words, so the same reply always sounds the
      # same. Grave news drops the act: no laughter over a failure or a loss.
      GRAVE = /\b(?:fail\w*|refus\w*|inconclusive|error\w*|broken|danger\w*|security|secret\w*|password\w*|
                  money|payment\w*|health|death|died|grief|irreversible|outage|lost|harm\w*)\b/xi
      CONTRAST = /\A(?:but|however|sadly|unfortunately|honestly|still|men|dessverre|likevel)\b/i
      INTERJECTIONS = {
        "en" => { laugh: ["Haha!", "Hah!", "Ha, ha!"], sigh: ["Hmm.", "Ahh,", "Oh."] },
        "nb" => { laugh: ["Haha!", "Ha!"], sigh: ["Hmm.", "Åh."] },
      }.freeze
      LAUGH_CHANCE = 0.25
      SIGH_CHANCE = 0.12
      PHRASE_CHARS = 240

      module_function

      def concise(prose, language)
        CONCISE.fetch(language == "nb" ? "nb" : "en").reduce(prose) { |text, (pattern, plain)| text.gsub(pattern, plain) }
               .gsub(/\s+([,.;:!?])/, "\\1")
      end

      # Neural voices sound most human over whole phrases, so sentences of one
      # kind share a request. Each phrase gets a gentle contour; large pitch
      # shifts make a neural voice sound synthetic.
      def performance(prose, language)
        key = language == "nb" ? "nb" : "en"
        sentences = prose.scan(/[^.!?]+[.!?]*/).map(&:strip).reject(&:empty?)
        return phrases(sentences).map { |phrase, _| Line.new(phrase, -3, -2) } if prose.match?(GRAVE)

        random = Random.new(Digest::SHA256.hexdigest(prose).to_i(16))
        cues = INTERJECTIONS.fetch(key)
        phrases(sentences).each_with_index.flat_map do |(phrase, kind), index|
          lines = []
          lines << Line.new(cues[:sigh].sample(random: random), -10, -4) if kind == :aside || (index.positive? && random.rand < SIGH_CHANCE)
          lines << Line.new(phrase, *contour(kind, random))
          lines << Line.new(cues[:laugh].sample(random: random), 6, 3) if kind == :exclaim || random.rand < LAUGH_CHANCE
          lines
        end
      end

      def phrases(sentences)
        sentences.each_with_object([]) do |sentence, out|
          kind = kind_of(sentence)
          if out.any? && out.last[1] == kind && kind == :plain && out.last[0].length + sentence.length < PHRASE_CHARS
            out.last[0] = "#{out.last[0]} #{sentence}"
          else
            out << [+sentence, kind]
          end
        end
      end

      def kind_of(sentence)
        if sentence.end_with?("?") then :question
        elsif sentence.end_with?("!") then :exclaim
        elsif sentence.start_with?("(") || sentence.match?(CONTRAST) then :aside
        else :plain
        end
      end

      def contour(kind, random)
        case kind
        when :question then [2, 5]
        when :exclaim then [7, 4]
        when :aside then [-6, -4]
        else [random.rand(-4..4), random.rand(-2..2)]
        end
      end

      COUNT_RE = %r{(?<![\w/.])(\d+)/(\d+)(?![\w/]|\.\d)}
      VERSION_RE = /\b(v)?(\d+(?:\.\d+){2,})\b/
      DATE_DOTTED = /\A\d{1,2}\.\d{1,2}\.\d{4}\z/

      WORDS = {
        "en" => { dot: "dot", point: "point", of: "of", version: "version", commit: "a commit" },
        "nb" => { dot: "punkt", point: "komma", of: "av", version: "versjon", commit: "en commit" },
      }.freeze

      UNITS = {
        "en" => { "ms" => %w[millisecond milliseconds], "s" => %w[second seconds],
                  "KB" => %w[kilobyte kilobytes], "MB" => %w[megabyte megabytes],
                  "GB" => %w[gigabyte gigabytes], "TB" => %w[terabyte terabytes],
                  "KiB" => %w[kibibyte kibibytes], "MiB" => %w[mebibyte mebibytes],
                  "GiB" => %w[gibibyte gibibytes], "TiB" => %w[tebibyte tebibytes],
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[decibel decibels], "px" => %w[pixel pixels], "%" => %w[percent percent] },
        "nb" => { "ms" => %w[millisekund millisekunder], "s" => %w[sekund sekunder],
                  "KB" => %w[kilobyte kilobyte], "MB" => %w[megabyte megabyte],
                  "GB" => %w[gigabyte gigabyte], "TB" => %w[terabyte terabyte],
                  "KiB" => %w[kibibyte kibibyte], "MiB" => %w[mebibyte mebibyte],
                  "GiB" => %w[gibibyte gibibyte], "TiB" => %w[tebibyte tebibyte],
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[desibel desibel], "px" => %w[piksel piksler], "%" => %w[prosent prosent] },
      }.freeze
      UNIT_RE = /(?<![\w.])(\d+(?:[.,]\d+)?)\s?(ms|kHz|Hz|KiB|MiB|GiB|TiB|KB|MB|GB|TB|dB|px|s|%)(?![A-Za-z])/

      ABBREVIATIONS = {
        "en" => { /\be\.g\./i => "for example", /\bi\.e\./i => "that is", /\bvs\./i => "versus",
                  /\bapprox\./i => "approximately", /\betc\./i => "et cetera" },
        "nb" => { /\bf\.eks\./i => "for eksempel", /\bbl\.a\./i => "blant annet", /\bdvs\./i => "det vil si",
                  /\bosv\./i => "og så videre", /\bca\./i => "cirka", /\bmht\./i => "med hensyn til" },
      }.freeze
      TRAILING_ABBREVIATIONS = ["et cetera", "og så videre"].freeze

      def technical_prose(text, language)
        key = language == "nb" ? "nb" : "en"
        abbreviations(units(counts(versions(text, key), key), key), key)
      end

      def versions(text, key)
        words = WORDS.fetch(key)
        text.gsub(VERSION_RE) do |match|
          number = Regexp.last_match(2)
          next match if number.match?(DATE_DOTTED)

          spoken = number.split(".").join(" #{words[:point]} ")
          prefix = Regexp.last_match(1)
          named = Regexp.last_match.pre_match.match?(/\b#{Regexp.escape(words[:version])}\s+\z/i)
          prefix && !named ? "#{words[:version]} #{spoken}" : spoken
        end
      end

      # "12/12" in a test report is twelve of twelve, never the twelfth of
      # December. Only a bare pair of whole numbers qualifies; a year or a
      # longer chain is a date and belongs to the engine.
      def counts(text, key)
        text.gsub(COUNT_RE) { "#{Regexp.last_match(1)} #{WORDS.fetch(key)[:of]} #{Regexp.last_match(2)}" }
      end

      def units(text, key)
        table = UNITS.fetch(key)
        text.gsub(UNIT_RE) do
          number = Regexp.last_match(1)
          singular, plural = table.fetch(Regexp.last_match(2))
          "#{number} #{number == '1' ? singular : plural}"
        end
      end

      def abbreviations(text, key)
        ABBREVIATIONS.fetch(key).reduce(text) do |memo, (pattern, spoken)|
          memo.gsub(pattern) do
            tail = Regexp.last_match.post_match
            TRAILING_ABBREVIATIONS.include?(spoken) && tail.match?(/\A\s*(\z|[A-ZÆØÅ])/) ? "#{spoken}." : spoken
          end
        end
      end
    end

    # Browser voice character presets loaded from data/voice_sound.yml.
    # Returns the preset hash for a character name, or nil when absent.
    def self.browser_voice(character)
      path = File.expand_path("../../data/voice_sound.yml", __dir__)
      data = YAML.safe_load_file(path)
      presets = data.fetch("boot_sound", {}).fetch("browser_voices", {})
      presets[character.to_s]
    end

    # Apply a browser voice preset's rate/pitch to a shaped line.
    def self.apply_browser_voice(line, character)
      preset = browser_voice(character)
      return line unless preset

      rate = line.rate + (preset["rate"] || 0)
      pitch = line.pitch + (preset["pitch"] || 0)
      Shaping::Line.new(line.text, rate, pitch)
    end

    # The face's voice payload: the browser-buildable subset of every
    # character preset plus the room spec. The terminal keeps its engine's
    # units (rate %, pitch Hz, ffmpeg chains); the face keeps multipliers
    # and oscillators. One declared character, two expressible lanes.
    def self.browser_payload
      data = YAML.safe_load_file(File.expand_path("../../data/voice_sound.yml", __dir__))
      sound = data.fetch("boot_sound")
      characters = sound.fetch("browser_voices", {}).transform_values do |preset|
        preset.fetch("utterance").slice("rate", "pitch")
      end
      { "characters" => characters, "room" => sound.fetch("face_room") }
    end

    # Default voice temperature presets loaded from data/voice_sound.yml.
    # Returns the preset hash for a temperature name, or "neutral" when absent.
    def self.voice_preset(temperature)
      path = File.expand_path("../../data/voice_sound.yml", __dir__)
      data = YAML.safe_load_file(path)
      presets = data.fetch("boot_sound", {}).fetch("voice_presets", {})
      presets[temperature.to_s] || presets["neutral"]
    end

    # Apply a voice temperature preset's rate/pitch to a shaped line.
    def self.apply_voice_preset(line, temperature)
      preset = voice_preset(temperature)
      rate = line.rate + (preset["rate"] || 0)
      pitch = line.pitch + (preset["pitch"] || 0)
      Shaping::Line.new(line.text, rate, pitch)
    end

    # Voice tone filter chains loaded from data/voice_sound.yml. The default
    # ships the doubler and the room; a named tone replaces the pair. Returns
    # the chain for a name, or the default when absent.
    def self.voice_tone(name = nil)
      path = File.expand_path("../../data/voice_sound.yml", __dir__)
      data = YAML.safe_load_file(path)
      tones = data.fetch("boot_sound", {}).fetch("voice_tones", {})
      tones[name.to_s] || tones["default"]
    end

    # The tone chain for an environment: MASTER_VOICE_TONE selects an alternate,
    # and an unset or unknown name keeps the doubler-and-room default.
    def self.voice_tone_chain(env = ENV)
      voice_tone(env["MASTER_VOICE_TONE"])
    end
  end
end
