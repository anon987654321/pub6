# frozen_string_literal: true

require "erb"

# Pure projections of the canonical design token map.
module DesignTokens
  module_function

  def type_spec_markdown
    tokens = load
    roles = type_roles(tokens.fetch("shared_chrome"), tokens.fetch("luxury"))
    (roles + type_limits(tokens.fetch("typography"), tokens.fetch("visual_identity"))).join("\n")
  end

  def role_rows(data, title, prefix = "")
    [["Meta", "meta"], ["Body", "body"], [title, "title"], ["Display", "display"]].map do |role, size|
      key = "font_size_#{size}"
      "| #{role} | `#{prefix}#{key}` | `#{data.fetch(key)}` |"
    end
  end

  def type_roles(shared, amber)
    [
      "# Typography specification",
      "",
      "Generated from `MASTER/data/tokens.yml` by `ruby MASTER/tools/design_tokens.rb --type-spec`. Do not edit generated output.",
      "",
      "## Shared chrome roles",
      "",
      "| Role | Canonical token | Value |",
      "| --- | --- | --- |",
      *role_rows(shared, "Section title"),
      "",
      "Measure: `#{shared.fetch("measure_body")}`. UI family: `#{shared.fetch("font")}`. Technical family: `#{shared.fetch("font_code")}`.",
      "",
      "## Amber wardrobe roles",
      "",
      "| Role | Canonical token | Value |",
      "| --- | --- | --- |",
      *role_rows(amber, "Title", "luxury."),
      "",
      "Amber keeps its own editorial wardrobe dialect and original masthead; these values do not replace another app's type system.",
      "",
    ]
  end

  def type_limits(thresholds, identity)
    [
      "## Surface and accessibility limits",
      "",
      "| Measure | Law-owned value |",
      "| --- | --- |",
      "| Minimum body text | #{thresholds.dig("accessibility", "body_min_px")} px |",
      "| Minimum mobile input text | #{thresholds.dig("accessibility", "mobile_input_min_px")} px |",
      "| Normal text contrast | #{thresholds.dig("accessibility", "normal_text_contrast")}:1 |",
      "| Large text contrast | #{thresholds.dig("accessibility", "large_text_contrast")}:1 |",
      "| Prose measure | #{thresholds.dig("line_length", "min_ch")}–#{thresholds.dig("line_length", "max_ch")} ch; ideal #{thresholds.dig("line_length", "ideal_ch")} ch |",
      "| Preferred body leading | #{thresholds.dig("line_height", "body_preferred")} |",
      "| Families / weights / sizes per surface | #{thresholds.dig("hierarchy", "max_font_families")} / #{thresholds.dig("hierarchy", "max_font_weights")} / #{thresholds.dig("hierarchy", "max_font_sizes")} maximum |",
      "",
      "Display role: `#{identity.dig("typography_roles", "display")}`. Body role: `#{identity.dig("typography_roles", "body")}`. Technical role: `#{identity.dig("typography_roles", "technical")}`. The wordmark remains original artwork.",
      "",
      "These are ceilings and accessibility floors, not a mandate to use every size or weight. Keep each product's operator-owned font, palette and mark; change rendered values only with surface evidence and human review.",
      "",
      "BIZ retains its document-specific type contract; see the BIZ sections of `TODO.md`."
    ]
  end

  STATIC_CSS = <<~'CSS'.freeze
    /* Auto-synced by build_all_css.rb - social palette from design_tokens.yml */
    :root {
      color-scheme: dark;
      --bg: <%= social.fetch("bg") %>;
      --surface: <%= social.fetch("surface") %>;
      --surface-elevated: <%= social.fetch("surface_elevated") %>;
      --search-bg: <%= social.fetch("search_bg") %>;
      --text: <%= social.fetch("text") %>;
      --text-secondary: <%= social.fetch("text_secondary") %>;
      --border: <%= social.fetch("border") %>;
      --hover: color-mix(in srgb, var(--text) 10%, transparent);
      --hover-subtle: color-mix(in srgb, var(--text) 3%, transparent);
      --accent: <%= social.fetch("accent") %>;
      --danger: <%= social.fetch("danger") %>;
      --brand-signal: <%= visual_identity.fetch("signal") %>;
      --brand-signal-ink: <%= visual_identity.fetch("signal_ink") %>;
      --brand-signal-on-light: <%= visual_identity.fetch("signal_on_light") %>;
      --text-display: <%= visual_identity.fetch("display_size") %>;
      --font: <%= family %>;
      --weight-normal: 400;
      --weight-medium: 500;
      --weight-bold: 700;
      --weight-heavy: 800;
      --radius-extra-small: <%= social.fetch("radius_extra_small") %>;
      --radius-small: <%= social.fetch("radius_small") %>;
      --radius-medium: <%= social.fetch("radius_medium") %>;
      --radius-card: <%= social.fetch("radius_card") %>;
      --radius-large: <%= social.fetch("radius_large") %>;
      --radius-pill: <%= social.fetch("radius_pill") %>;
      --transition-fast: <%= shared_chrome.fetch("transition_fast") %>;
      --transition-normal: <%= shared_chrome.fetch("transition_normal") %>;
      --z-chrome: <%= face_layout.fetch("z-chrome") %>;
      --z-ui: <%= face_layout.fetch("z-ui") %>;
      --z-overlay: <%= face_layout.fetch("z-overlay") %>;
      --z-modal: <%= face_layout.fetch("z-modal") %>;
      --z-toast: <%= face_layout.fetch("z-toast") %>;
      --z-skip: <%= face_layout.fetch("z-skip") %>;
      --color-background: var(--bg);
      --color-midtone: var(--text-secondary);
      --color-highlight: var(--surface);
      --color-accent: var(--accent);
      --color-border: var(--border);
      --text-primary: var(--text);
    }
    @media (prefers-color-scheme: light) {
      :root {
        color-scheme: light;
        --bg: <%= light.fetch("bg") %>;
        --surface: <%= light.fetch("surface") %>;
        --surface-elevated: <%= light.fetch("surface_elevated") %>;
        --search-bg: <%= light.fetch("search_bg") %>;
        --text: <%= light.fetch("text") %>;
        --text-secondary: <%= light.fetch("text_secondary") %>;
        --border: <%= light.fetch("border") %>;
        --hover: <%= light.fetch("hover") %>;
        --hover-subtle: <%= light.fetch("hover_subtle") %>;
        --accent: <%= light.fetch("accent") %>;
        --danger: <%= light.fetch("danger") %>;
        --color-background: var(--bg);
        --color-highlight: var(--surface-elevated);
        --color-accent: var(--accent);
        --color-border: var(--border);
        --text-primary: var(--text);
      }
    }
    /* Spacing, easing, the touch target and the focus ring, from shared_chrome,
       for the pages that load no app stylesheet (errors.css). */
    :root {
      --space-1: <%= shared_chrome.fetch("space_extra_extra_small") %>;
      --space-2: <%= shared_chrome.fetch("space_extra_small") %>;
      --space-3: <%= shared_chrome.fetch("space_small") %>;
      --space-6: <%= shared_chrome.fetch("space_medium") %>;
      --space-8: <%= shared_chrome.fetch("space_large") %>;
      --space-12: <%= shared_chrome.fetch("space_extra_large") %>;
      --space-16: <%= shared_chrome.fetch("space_extra_extra_large") %>;
      --ease-out: <%= shared_chrome.fetch("ease_out") %>;
      --ease-spring: <%= shared_chrome.fetch("ease_spring") %>;
      --tap-min: <%= shared_chrome.fetch("tap_min") %>;
      --focus-ring: <%= shared_chrome.fetch("focus_ring") %>;
    }
  CSS

  def static_tokens_css
    tokens = load
    shared = tokens.fetch("shared_chrome")
    ERB.new(STATIC_CSS).result_with_hash(social: tokens.fetch("social"), light: tokens.fetch("light"),
                                         shared_chrome: shared, visual_identity: tokens.fetch("visual_identity"),
                                         face_layout: tokens.fetch("face_root").fetch("layout"), family: shared.fetch("font"))
  end

  def vertical_accent_block
    data = load
    accents = data.fetch("vertical_accents")
    ink = data.fetch("vertical_accent_ink")
    lines = ["/* BEGIN:generated-vertical-accents - ruby MASTER/tools/design_tokens.rb sync_dialect_tokens */", "$vertical-accents: ("]
    # The fourth value is the ink painted on the accent: the vertical's own, or the shared one.
    # The fifth is the accent's text grade, for ink on a paper rather than a fill;
    # the sixth is that grade for the dark paper, where the accent lightens instead.
    accents.each do |name, values|
      lines << "  #{name}: (#{values.fetch('accent')}, #{values.fetch('hover')}, #{values.fetch('light')}, " \
               "#{values.fetch('ink', ink)}, #{values.fetch('text', values.fetch('light'))}, " \
               "#{values.fetch('text_dark', values.fetch('accent'))}),"
    end
    lines << ");"
    lines << "$vertical-accent-ink: #{ink};"
    lines << "/* END:generated-vertical-accents */"
    lines.join("\n")
  end
end
