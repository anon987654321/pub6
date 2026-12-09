# frozen_string_literal: true

require_relative "frontend_law_set"
require_relative "../../../lib/operator/scss"

module Shared
  class FrontendAuditor
    Finding = Struct.new(:severity, :path, :rule, :message, keyword_init: true)

    INLINE_STYLE_PATTERN = /<style[\s>]/i
    INLINE_STYLE_ATTR_PATTERN = /\sstyle\s*=\s*["']/
    INLINE_SCRIPT_PATTERN = /<script(?![^>]+src=)[\s>]/i
    SHELL_EMBED_PATTERN = /cat\s+<<[-~]?\s*['\"]?\w+['\"]?\s*>\s*(app|config|db|public)\//
    KEYFRAMES_PATTERN = /@keyframes\s+[a-zA-Z0-9_-]+/
    FONT_FACE_PATTERN = /@font-face/
    CHART_PATTERN = /new\s+Chart\s*\(|Chart\.getChart|chart\.js/i
    IMPORTANT_PATTERN = /!important\b/
    LOGICAL_PROPERTY_PATTERN = /^\s*(margin|padding|inset)-(left|right)\s*:|^\s*left\s*:|^\s*right\s*:/
    CLASS_SELECTOR_PATTERN = /(^|[\s,{>+~])\.([a-zA-Z0-9_-]+)/
    WILL_CHANGE_PATTERN = /will-change\s*:/
    BOX_SHADOW_HOVER_PATTERN = /:hover[^{]*\{[^}]*box-shadow\s*:|box-shadow\s*:[^;]+;[^}]*:hover/i
    BOX_SHADOW_PATTERN = /box-shadow\s*:\s*(?!none\b)/i
    BACKDROP_BLUR_PATTERN = /backdrop-filter\s*:\s*blur\(|filter\s*:[^;]*\bblur\(/i
    COLOR_INHERIT_PATTERN = /color:\s*inherit\b/
    BEM_IN_VIEW_PATTERN = /class=["'][^"']*__[^"']*["']/
    UTILITY_SOUP_PATTERN = /class=["'][^"']*(?:\b(?:mt|mb|ml|mr|px|py|col|row|d-flex)\b[^"']*){3,}/i
    DIV_NESTING_PATTERN = /<div[^>]*>\s*<div[^>]*>\s*<div[^>]*>\s*<div/i
    INVALID_PARAGRAPH_BLOCK_PATTERN = /<p\b[^>]*>\s*<(?:div|section|article|form|nav|ul|ol)\b/i
    EMPTY_LANDMARK_PATTERN = /<(nav|main|aside|section)\b[^>]*>\s*<\/\1>/im
    LONG_TRANSITION_PATTERN = /transition(?:-duration)?\s*:\s*([4-9]\d\d|\d{4,})\s*ms/i
    CENTERED_PROSE_PATTERN = /text-align:\s*center/i
    MAX_CONTENT_WIDTH_PATTERN = /max-width:\s*(\d+(?:\.\d+)?)(ch|rem)/
    EXCLUDED_PATH_PATTERN = %r{
      (?:^|/)(?:vendor|node_modules|tmp|log|storage|coverage)(?:/|$)
      |(?:^|/)app/assets/builds/
      |lightgallery\.css
      |swiper-bundle(?:\.min)?\.css
      |public/dilla/
      |actiontext\.css
      |public/assets/.*-[a-f0-9]{6,}\.(?:css|scss|js|erb|html)\z
      |minimal-ui\.css
    }ix
    MAILER_STYLE_PATH_PATTERN = %r{(?:layouts/(?:mailer|_mailer_styles)|_mailer/)}
    MAILER_VIEW_PATH_PATTERN = %r{views/[^/]*_mailer/}i
    ALLOWED_IMPORTANT_PATTERN = /@media\s*\(\s*prefers-reduced-motion|@media\s+print/i
    PUB4_STACK_PARTIAL_RE = %r{/_(?:minimal|tokens|animations|base|components|stack|shell)(?:_brgen)?\.scss\z}

    # [severity, rule, pattern, message]: plain pattern checks, in report order.
    VIEW_PATTERN_RULES = [
      [ :warning, :inline_javascript, INLINE_SCRIPT_PATTERN, "Inline <script> block found; extract to tracked JavaScript" ],
      [ :info, :chartjs, CHART_PATTERN, "Chart.js detected; protect config/data separation" ],
      [ :warning, :bem_in_views, BEM_IN_VIEW_PATTERN, "BEM class in view — use bare tag targeting" ],
      [ :warning, :utility_class_soup, UTILITY_SOUP_PATTERN, "Utility class soup in view — move to SCSS" ],
      [ :warning, :anti_divitis, DIV_NESTING_PATTERN, "Deep div nesting — flatten or use semantic landmarks" ],
      [ :warning, :invalid_paragraph_block, INVALID_PARAGRAPH_BLOCK_PATTERN,
        "Block element nested directly inside <p>; use a field or semantic wrapper" ],
      [ :warning, :empty_landmark, EMPTY_LANDMARK_PATTERN,
        "Empty landmark found; remove it until it contains meaningful content" ],
    ].freeze
    STYLE_ASSET_RULES = [
      [ :info, :keyframes, KEYFRAMES_PATTERN, "Keyframes detected; mark restored animations as protected" ],
      [ :info, :font_face, FONT_FACE_PATTERN, "Font-face detected; keep font declarations in dedicated/protected file" ],
    ].freeze
    STYLE_PAINT_RULES = [
      [ :warning, :will_change, WILL_CHANGE_PATTERN,
        "will-change detected; restrict it to active animations or component connect/disconnect hooks" ],
      [ :warning, :paint_cost, BOX_SHADOW_HOVER_PATTERN,
        "box-shadow hover detected; prefer background-color, opacity, or transform for hover states" ],
      [ :warning, :flat_design, BOX_SHADOW_PATTERN,
        "box-shadow detected; this repo's design system is flat -- use a 1px border for separation instead" ],
      [ :warning, :flat_design, BACKDROP_BLUR_PATTERN,
        "backdrop-filter/filter blur() detected; this repo's design system is flat -- use a solid background instead" ],
      [ :info, :color_inherit, COLOR_INHERIT_PATTERN, "color: inherit detected; good for preventing default link colors" ],
    ].freeze

    def self.call(root:, changed_paths: nil)
      new(root:, changed_paths:).call
    end

    def initialize(root:, changed_paths: nil)
      @root = Pathname(root)
      paths = Array(changed_paths).reject { |path| path.to_s.empty? }
      @changed_paths = paths.empty? ? nil : paths
      @findings = []
    end

    def call
      scan_files.each { |path| scan(path) }
      findings
    end

    private

    attr_reader :root, :changed_paths, :findings

    def scan_files
      paths = if changed_paths
        changed_paths.map { |path| root.join(path) }
      else
        root.glob("**/*")
      end
      paths.select(&:file?).reject { |path| excluded_path?(path.relative_path_from(root).to_s) }
    end

    def scan(path)
      relative = path.relative_path_from(root).to_s
      return if excluded_path?(relative)

      body = path.read

      scan_shell(relative, body) if relative.end_with?(".sh")
      scan_view(relative, body) if relative.match?(/\.(erb|html)$/)
      scan_style(relative, body) if relative.match?(/\.(css|scss|sass)$/)
      scan_javascript(relative, body) if relative.match?(/\.(js|mjs|ts)$/)
    rescue Encoding::UndefinedConversionError, Encoding::InvalidByteSequenceError
      add(:warning, relative, :encoding, "Could not scan file due encoding issue")
    end

    def scan_shell(path, body)
      if body.match?(SHELL_EMBED_PATTERN)
        add(:error, path, :embedded_app_file, "Shell script appears to write tracked app files; extract embedded content")
      end
      return unless body.include?("#!/bin/bash") && body.include?("#!/usr/bin/env zsh")

      add(:warning, path, :mixed_shebang, "Shell script has both bash and zsh shebangs")
    end

    def scan_view(path, body)
      mailer_view = path.match?(MAILER_STYLE_PATH_PATTERN) || path.match?(MAILER_VIEW_PATH_PATTERN)
      unless mailer_view
        if body.match?(INLINE_STYLE_PATTERN)
          add(:warning, path, :inline_css, "Inline <style> block found; extract to tracked stylesheet")
        end
        if body.match?(INLINE_STYLE_ATTR_PATTERN) && !css_var_only_styles?(body)
          add(:warning, path, :inline_style_attr, "Inline style= attribute found; move to application.scss")
        end
      end
      add_matches(path, body, VIEW_PATTERN_RULES)
      if path.match?(%r{(?:\A|/)app/views/}) && !layout_path?(path) && body.match?(/<main\b/i)
        add(:warning, path, :nested_main, "View defines <main> inside the application layout; use section or div")
      end
      if body.scan(/turbo-cache-control/i).size > 1
        add(:warning, path, :duplicate_turbo_cache_control, "Multiple Turbo cache-control directives found")
      end
      add(:warning, path, :skip_to_main, "Layout missing skip link to #main-content") if layout_missing_skip?(path, body)
      add(:warning, path, :single_h1, "Multiple h1 tags in one view") if body.scan(/<h1\b/i).size > 1
    end

    def scan_style(path, body)
      body = without_product_pens(path, body)
      return unless body

      add_matches(path, body, STYLE_ASSET_RULES)
      add(:warning, path, :important, "Use of !important detected; prefer cascade and specificity") if important_violations?(body)
      if body.match?(LOGICAL_PROPERTY_PATTERN)
        add(:warning, path, :logical_properties, "Physical left/right properties detected; prefer logical properties")
      end
      if css_file_size_violation?(path, body)
        add(:warning, path, :css_file_size,
            "CSS file exceeds #{FrontendLawSet::TYPOGRAPHY[:max_css_file_lines]} lines; split into smaller files")
      end
      if selector_depths(body).any? { |depth| depth > FrontendLawSet::TYPOGRAPHY[:max_selector_classes] }
        add(:warning, path, :selector_specificity,
            "Selector exceeds #{FrontendLawSet::TYPOGRAPHY[:max_selector_classes]} class selectors; flatten the selector chain")
      end
      add_matches(path, body, STYLE_PAINT_RULES)
      scan_style_measurements(path, body)
    end

    # The checks that read a number out of the stylesheet and compare it to a
    # budget.
    def scan_style_measurements(path, body)
      body.scan(/font-size:\s*(\d+(?:\.\d+)?)px/i).flatten.each do |size|
        add(:warning, path, :small_font, "Font size #{size}px is below 16px") if size.to_f < FrontendLawSet::TYPOGRAPHY[:body_font_px][:min]
      end
      body.scan(LONG_TRANSITION_PATTERN).flatten.compact.each do |duration|
        add(:warning, path, :no_long_transition, "Transition #{duration}ms exceeds 300ms budget") if duration.to_i > FrontendLawSet::MOTION[:max_transition_ms]
      end
      if body.match?(/@keyframes|animation\s*:/i) && !body.match?(/prefers-reduced-motion:\s*reduce/i)
        add(:info, path, :reduced_motion, "Animation without prefers-reduced-motion override")
      end
      body.scan(MAX_CONTENT_WIDTH_PATTERN).each do |value, unit|
        width = value.to_f
        range = FrontendLawSet::TYPOGRAPHY[:line_length]
        next if unit != "ch" || width.between?(range[:min], range[:max])

        add(:warning, path, :line_length, "max-width #{width}ch outside #{range[:min]}-#{range[:max]}ch prose range")
      end
      return unless body.match?(CENTERED_PROSE_PATTERN)

      add(:info, path, :centered_prose, "Centered text block — left-align body copy per style.yml")
    end

    def scan_javascript(path, body)
      add(:info, path, :chartjs, "Chart.js config detected; separate chart data from options") if body.match?(CHART_PATTERN)
    end

    def add_matches(path, body, rules)
      rules.each { |severity, rule, pattern, message| add(severity, path, rule, message) if body.match?(pattern) }
    end

    # Product pens keep their exact CSS, so no hygiene check reads them: a pen's
    # own partial is skipped whole (nil), and a pen inside an app stylesheet is
    # blanked before the rest of that stylesheet is read.
    def without_product_pens(path, body)
      if path.match?(Shared::FrontendLawSet::PRODUCT_PEN_FILES)
        add(:info, path, :product_pen, "Documented product pen — exact CSS preserved (constitution allow-list)")
        return nil
      end

      pens = Operator::ScssRules.covered(body, Shared::FrontendLawSet::PRODUCT_PEN_SELECTORS)
      return body if pens.empty?

      add(:info, path, :product_pen, "#{pens.size} product pen rule(s) — exact CSS preserved (constitution allow-list)")
      Operator::ScssRules.without(body, Shared::FrontendLawSet::PRODUCT_PEN_SELECTORS)
    end

    def important_violations?(body)
      return false unless body.match?(IMPORTANT_PATTERN)

      stripped = body.gsub(%r{/\*.*?\*/}m, "")
      stripped = stripped.gsub(/@media[^{]+\{(?:[^{}]|\{[^{}]*\})*\}/m) do |block|
        block.match?(ALLOWED_IMPORTANT_PATTERN) ? "" : block
      end
      stripped.match?(IMPORTANT_PATTERN)
    end

    def add(severity, path, rule, message)
      findings << Finding.new(severity:, path:, rule:, message:)
    end

    def css_var_only_styles?(body)
      styles = body.scan(/\sstyle\s*=\s*["']([^"']*)["']/i).flatten
      return false if styles.empty?

      styles.all? do |value|
        value.split(";").all? { |decl| decl.strip.empty? || decl.strip.match?(/\A--[\w-]+:\s*.+\z/) }
      end
    end

    def excluded_path?(relative)
      relative.match?(EXCLUDED_PATH_PATTERN)
    end

    def protected_stylesheet?(path)
      Shared::FrontendLawSet::PRESERVATION[:protected_stylesheet_files].any? { |name| path.end_with?(name) }
    end

    def css_file_size_violation?(path, body)
      return false if protected_stylesheet?(path)
      return false if path.match?(PUB4_STACK_PARTIAL_RE)

      body.lines.size > Shared::FrontendLawSet::TYPOGRAPHY[:max_css_file_lines]
    end

    def layout_missing_skip?(path, body)
      layout_path?(path) &&
        !path.match?(/(?:\A|\/)_?mailer(?:\.|_)/) &&
        !path.end_with?("/master_embed.html.erb") &&
        !body.match?(/skip|#main-content/i)
    end

    def layout_path?(path)
      path.match?(%r{(?:\A|/)app/views/layouts/})
    end

    def selector_depths(body)
      body.lines.flat_map do |line|
        next [] unless line.include?("{")
        selector = line.split("{", 2).first
        next [] if selector.include?("@media") || selector.include?("@supports") || selector.include?("@keyframes")

        selector.split(",").map { |part| part.scan(CLASS_SELECTOR_PATTERN).size }
      end
    end
  end
end
