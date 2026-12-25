#!/usr/bin/env ruby
# frozen_string_literal: true

# Audits every prompt the photo generators can emit against
# STUDIO/photo/constitution.yml. The rules are read from the file, never copied:
# flux_prompting.avoid_tags, .film_names, .positive_only and .skin.
#
#   ruby STUDIO/photo/selfie/constitution_check.rb            audit all generators
#   ruby STUDIO/photo/selfie/constitution_check.rb "a prompt" audit one prompt
#
# Exit 0 when clean, 1 with findings. A frame's face score and its lettering need
# the picture, so they are judged at review (constitution evidence), not here.
require_relative "lora"
require_relative "likeness_series"

module Studio
  module Lora
    module ConstitutionCheck
      NEGATIVE = /(?<![\w-])(?:no|not|never|without|don't|avoid|nothing|none)(?![\w-])/i
      Finding = Struct.new(:source, :rule, :text)

      module_function

      def word_hit(prompt, word) = prompt.match?(/(?<![\w-])#{Regexp.escape(word)}(?![\w-])/i)

      def prompt_findings(prompt, source: "prompt", rules: Guides.flux_prompting)
        found = []
        rules.fetch("avoid_tags").each { |tag| found << Finding.new(source, "avoid_tags", tag) if word_hit(prompt, tag) }
        rules.fetch("film_names").each { |name| found << Finding.new(source, "camera", name) if word_hit(prompt, name) }
        found << Finding.new(source, "skin", "selfie") if word_hit(prompt, "selfie")
        found << Finding.new(source, "camera", "professional photo") if word_hit(prompt, "professional photo")
        prompt.scan(NEGATIVE) { found << Finding.new(source, "positive_only", Regexp.last_match[0]) }
        found
      end

      # Every prompt the series builder can emit: each shoot, each take.
      def series_prompts
        Guides.assemblies.keys.flat_map do |name|
          [1, 2].map { |take| ["likeness_series #{name}_t#{take}", LikenessSeries.assembly_prompt(name, take: take)] }
        end
      end

      def audit(prompts = series_prompts) = prompts.flat_map { |source, text| prompt_findings(text, source: source) }

      def report(findings)
        return puts("constitution0: PASS, no prompt breaks flux_prompting") if findings.empty?

        findings.group_by { |f| [f.rule, f.text] }.each do |(rule, text), list|
          puts "constitution1: #{rule}: #{text.inspect} in #{list.size} prompts (#{list.first.source})"
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  prompts = ARGV.empty? ? Studio::Lora::ConstitutionCheck.series_prompts : [["argument", ARGV.join(" ")]]
  findings = Studio::Lora::ConstitutionCheck.audit(prompts)
  Studio::Lora::ConstitutionCheck.report(findings)
  exit(findings.empty? ? 0 : 1)
end
