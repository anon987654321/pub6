# frozen_string_literal: true

require "yaml"

module Master
  # Deterministic plain-text views of the canonical design surface. Rendering
  # a report never depends on a browser, a screenshot or a second palette.
  module Render
    TOKENS = File.expand_path("../../data/tokens.yml", __dir__)

    module_function

    def toolkit(path = TOKENS)
      surface = YAML.safe_load_file(path, aliases: true).fetch("tokens").fetch("report_surface")
      palette = surface.fetch("palette")
      constraints = surface.fetch("constraints")
      "surface=#{surface.fetch("name")} canvas=#{palette.fetch("canvas")} " \
        "ink=#{palette.fetch("ink")} rule=#{palette.fetch("rule")} dim=#{palette.fetch("dim")} " \
        "font=#{surface.dig("typography", "family")} max_colors=#{constraints.fetch("max_colors_per_screen")} " \
        "decoration=#{constraints.fetch("decoration")} variants=#{surface.fetch("variants")}"
    end

    # The one hue policy for terminal rendering: colour needs a TTY, a
    # working TERM and no NO_COLOR objection. Chooser consumes this; no
    # painted surface re-derives the gates. The reserved hues live in
    # data/tokens.yml signal_reservations, never at a call site.
    def paint(text, code, output: $stdout, env: ENV)
      tty = output.respond_to?(:tty?) && output.tty?
      plain = !tty || env["TERM"].to_s.empty? || env["TERM"] == "dumb" || env.key?("NO_COLOR")
      return text if plain

      "\e[#{code}m#{text}\e[0m"
    end
  end
end
