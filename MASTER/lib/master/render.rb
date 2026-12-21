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
  end
end
