# frozen_string_literal: true

require_relative "master_design"
require_relative "../../RAILS/operator/brgen_vertical_surfaces"

require "set"
require_relative "../lib/master/log"

module Operator
  # Validates every spacing-tagged value in MASTER's tokens and every --space
  # custom property a stylesheet defines, in shared, each app and each engine
  # (a token defined beside the view it serves is still a token), against MASTER's own
  # tokens.yml tokens.scale.space_px allowlist. Reads that
  # allowlist from MASTER directly rather than duplicating it, so the two
  # can never drift apart through a second machine-readable authority
  # (the --color-warning bug found 2026-07-21).
  module RhythmLint
    SPACE_KEY = /\Aspace[_-]/i
    SPACE_CSS_VAR = /--([\w-]*space[\w-]*)\s*:\s*([\d.]+)(rem|px)\s*;/i

    Violation = Struct.new(:source, :name, :value_px)

    module_function

    def run
      allowed = allowed_values
      return false unless allowed

      violations = []
      violations.concat(scan_tokens_yml(allowed))
      if scss_paths.empty?
        Master::Log.out("rhythm", "no stylesheets found; measurement unavailable")
        return false
      end

      violations.concat(scan_scss(allowed))

      report(violations, allowed)
    end

    def allowed_values
      rules = load_design_rules
      unless rules
        Master::Log.out(
          "rhythm",
          "cannot load MASTER/data/tokens.yml - constitutional measurement unavailable",
          io: $stderr,
        )
        return nil
      end

      allowed = rules.dig("scale", "space_px")
      unless allowed.is_a?(Array) && !allowed.empty?
        Master::Log.out(
          "rhythm",
          "MASTER/data/tokens.yml has no tokens.scale.space_px - constitutional measurement unavailable",
          io: $stderr,
        )
        return false
      end
      allowed.map { |value| Float(value) }.to_set
    end

    def report(violations, allowed)
      if violations.empty?
        Master::Log.out("rhythm", "clean, #{allowed.size}-value rhythm, all spacing tokens compliant")
        true
      else
        violations.each do |v|
          Master::Log.out("rhythm", "#{v.source}, #{v.name}, #{v.value_px}px is not on the 8px rhythm, allowed #{allowed.to_a.sort.join(", ")}", io: $stderr)
        end
        false
      end
    end

    def load_design_rules = Operator::MasterDesign.blocks

    # The directory holding shared: RAILS/ in a checkout, /home/<app>/ in the
    # copy-tree deploy, where the app and its copy of shared are siblings too.
    def stylesheet_root = File.expand_path("../../RAILS", __dir__)

    def scss_paths
      EngineRoots.app_stylesheet_paths(stylesheet_root, css: true)
    end

    def to_px(value, unit)
      value.to_f * (unit.downcase == "rem" ? 16 : 1)
    end

    def scan_tokens_yml(allowed)
      data = MasterDesign.tokens
      violations = []
      data.each do |dialect, entries|
        next unless entries.is_a?(Hash)

        entries.each do |key, value|
          next unless key.to_s.match?(SPACE_KEY)
          next unless value.is_a?(String) && value =~ /\A([\d.]+)(rem|px)\z/

          px = to_px(Regexp.last_match(1), Regexp.last_match(2))
          violations << Violation.new("MASTER/data/tokens.yml:tokens.#{dialect}", key, px) unless allowed.include?(px)
        end
      end
      violations
    end

    def scan_scss(allowed)
      violations = []
      scss_paths.each do |path|
        File.readlines(path, encoding: "UTF-8").each do |line|
          next unless (m = line.match(SPACE_CSS_VAR))

          px = to_px(m[2], m[3])
          violations << Violation.new(path.delete_prefix("#{stylesheet_root}/"), "--#{m[1]}", px) unless allowed.include?(px)
        end
      end
      violations
    end
  end
end

exit(Operator::RhythmLint.run ? 0 : 1) if $PROGRAM_NAME == __FILE__
