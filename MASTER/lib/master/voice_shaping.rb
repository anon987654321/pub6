# frozen_string_literal: true

module Master
  class Voice
    # Speech-only respelling recovered from pub5. Never changes the transcript.
    module Shaping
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
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[decibel decibels], "px" => %w[pixel pixels], "%" => %w[percent percent] },
        "nb" => { "ms" => %w[millisekund millisekunder], "s" => %w[sekund sekunder],
                  "KB" => %w[kilobyte kilobyte], "MB" => %w[megabyte megabyte],
                  "GB" => %w[gigabyte gigabyte], "TB" => %w[terabyte terabyte],
                  "Hz" => %w[hertz hertz], "kHz" => %w[kilohertz kilohertz],
                  "dB" => %w[desibel desibel], "px" => %w[piksel piksler], "%" => %w[prosent prosent] },
      }.freeze
      UNIT_RE = /(?<![\w.])(\d+(?:[.,]\d+)?)\s?(ms|kHz|Hz|KB|MB|GB|TB|dB|px|s|%)(?![A-Za-z])/

      ABBREVIATIONS = {
        "en" => { /\be\.g\./i => "for example", /\bi\.e\./i => "that is", /\bvs\./i => "versus",
                  /\bapprox\./i => "approximately", /\betc\./i => "et cetera" },
        "nb" => { /\bf\.eks\./i => "for eksempel", /\bbl\.a\./i => "blant annet", /\bdvs\./i => "det vil si",
                  /\bosv\./i => "og så videre", /\bca\./i => "cirka", /\bmht\./i => "med hensyn til" },
      }.freeze
      TRAILING_ABBREVIATIONS = ["et cetera", "og så videre"].freeze

      module_function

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
          Regexp.last_match(1) ? "#{words[:version]} #{spoken}" : spoken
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
  end
end
