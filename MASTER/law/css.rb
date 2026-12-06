# frozen_string_literal: true

# law/css.rb — every css law, one Law.define per law.
# REDUCED_MOTION and NO_IMPORTANT live once, in the registry (web_laws.rb).
# Both judge a FILE's posture — whether the reset block exists, whether an
# !important erases or paints, whether it sits inside an override media —
# and the per-line twins here fired on face.css's own reduced-motion reset,
# twenty-six findings against a file already doing the right thing.

Law.define(:CLAMP_TYPOGRAPHY) do
  source "CSS fluid typography - clamp() (web.dev)"
  detect { |line| line.match?(/@media.*\{[^}]*font-size:/) }
  fix "Use font-size: clamp(1rem, 2.5vw, 1.5rem)."
  bad  "@media (min-width: 40em) { h1 { font-size: 2rem; } }"
  good "h1 { font-size: clamp(1.5rem, 2.5vw, 2.5rem); }"
end

Law.define(:LOGICAL_PROPERTIES) do
  source "CSS Logical Properties and Values (W3C)"
  detect { |line| line.match?(/(margin|padding)-(left|right):/) }
  fix "Use margin-inline-start/end, padding-inline-start/end."
  bad  "margin-left: 8px;"
  good "margin-inline-start: 8px;"
end

# MAGIC_COLOR lives once, in the registry (js_laws.rb): its narrowing —
# token definitions, intentional markers, the mailer and manifest carve-outs —
# is behavioural, measured across 596 retired findings, and a bare hex detector
# beside it double-counted every one it got wrong.

Law.define(:MEASURE_OPTIMUM) do
  source "Bringhurst, Elements of Typographic Style - the measure (45-75 chars)"
  # A media query bound is a viewport question, not a text measure.
  detect { |line| !line.include?("@media") && line.match?(/max-width:\s*([89]\d{2}|\d{4,})px/) }
  fix "Bound running-text columns to ~66ch (≈ 33rem), not wide px values."
  bad  "article { max-width: 960px; }"
  good "article { max-width: 66ch; }"
end

Law.define(:MOBILE_FIRST) do
  source "Mobile First (Luke Wroblewski, 2011)"
  detect { |line| line.match?(/@media\s*\(\s*max-width/) }
  fix "Use min-width (mobile-first, progressive enhancement)."
  bad  "@media (max-width: 600px) {"
  good "@media (min-width: 600px) {"
end

Law.define(:NO_IMPORT_SCSS) do
  source "Sass best practice - @use over @import (Sass team)"
  detect { |line| line.match?(/@import\s+["']/) }
  fix "@import is deprecated. Use @use/@forward."
  bad  "@import \"base\";"
  good "@use \"base\";"
end

Law.define(:NO_LONG_TRANSITION) do
  source "style.yml motion budget / FrontendLawSet MOTION"
  detect { |line| line.match?(/transition(?:-duration)?\s*:[^;]*?\b(?:[4-9]\d\d|\d{4,})\s*ms/i) }
  fix "Keep transitions <=300ms."
  bad  ".card { transition: opacity 500ms var(--ease-out); }"
  good ".card { transition: opacity var(--transition-fast) var(--ease-out); }"
end

# stylelint's two declaration-block cleanups, read the way this tree writes
# stylesheets. A duplicate property is either an accident or an unanswered
# question - the cascade keeps only the last - and the one deliberate
# duplicate, a var() fallback (color: var(--ink); color: #111), is the
# browser-support idiom and stays exempt.
Law.define(:CSS_DUPLICATE_DECLARATION) do
  source "stylelint declaration-block-no-duplicate-properties; CSS Cascading - the last declaration wins"
  check do |src, _file|
    src.scan(/([^{}]*)\{([^{}]*)\}/).flat_map do |selector, body|
      base = src.index(body)
      decls = []
      body.to_enum(:scan, /([-\w]+)\s*:\s*([^;]+);/).each { |name, value| decls << [name, value, Regexp.last_match.begin(0)] }
      decls.group_by(&:first).flat_map do |property, rows|
        next [] unless rows.size > 1
        next [] if rows.any? { |_property, value, _at| value.include?("var(") }

        line = src[0, base + rows[1][2]].count("\n") + 1
        [finding(line:,
                  message: "#{selector.strip} declares #{property} #{rows.size} times; the cascade keeps only the last")]
      end
    end
  end
  fix "Delete the earlier duplicate declarations; keep one var() fallback pair when browser support needs it."
  bad  ".card {\n  margin: 0;\n  margin: 8px;\n}\n"
  good ".card {\n  color: var(--ink);\n  color: #111;\n  margin: 0;\n}\n"
end

# The same block, said shorter: a shorthand that repeats one component says it
# twice (margin: 0 8px 0 8px), and four longhands for one box model say in four
# lines what the shorthand says in one. Collapsing them is behaviour-identical
# for these properties because every longhand position is named.
Law.define(:CSS_SHORTHAND_COLLAPSE) do
  source "stylelint shorthand-property-no-redundant-values and declaration-block-no-redundant-longhand-submissions"
  check do |src, _file|
    collapse = lambda do |parts|
      case parts.size
      when 2 then parts[0] == parts[1] ? parts[0] : nil
      when 3 then parts[0] == parts[2] ? (parts[0] == parts[1] ? parts[0] : "#{parts[0]} #{parts[1]}") : nil
      when 4
        parts.uniq.size == 1 ? parts[0] : (parts[0] == parts[2] && parts[1] == parts[3] ? "#{parts[0]} #{parts[1]}" : nil)
      end
    end
    src.scan(/([^{}]*)\{([^{}]*)\}/).flat_map do |selector, body|
      base = src.index(body)
      decls = []
      body.to_enum(:scan, /([-\w]+)\s*:\s*([^;]+);/).each { |name, value| decls << [name, value, Regexp.last_match.begin(0)] }
      at_line = ->(at) { src[0, base + at].count("\n") + 1 }
      redundant = decls.filter_map do |property, value, at|
        next unless property.match?(/\A(?:margin|padding|inset|gap|row-gap|column-gap)\z/)
        next if value.include?("var(")

        short = collapse.call(value.split)
        next unless short && short != value

        finding(line: at_line.call(at),
                message: "#{selector.strip} #{property}: #{value} repeats its components; #{property}: #{short}")
      end
      families = decls.select do |property, value, _at|
        !value.include?("var(") && property.match?(/\A(?:margin|padding)-(?:top|right|bottom|left)\z/)
      end.group_by { |property, _value, _at| property.split("-").first }
      longhand = families.flat_map do |family, rows|
        next [] unless rows.map(&:first).uniq.size == 4 && decls.none? { |property, _value, _at| property == family }

        first = rows.map(&:last).min
        [finding(line: at_line.call(first),
                 message: "#{selector.strip} submits four #{family} longhands; " \
                          "#{family}: #{rows.map { |row| row[1].strip }.join(" ")} says it in one")]
      end
      redundant + longhand
    end
  end
  fix "Collapse redundant shorthand components (margin: 0 8px for 0 8px 0 8px) and submit one shorthand where all four longhands are set."
  bad  ".card { margin: 0 8px 0 8px; padding-top: 0; padding-right: 0; padding-bottom: 0; padding-left: 0; }\n"
  good ".card { margin: 0 8px; padding: 0; }\n"
end

# One language per layer: a query language inside Ruby, markup inside
# JavaScript, a heredoc smuggling a third grammar past the reader.
#
# Templates are exempt, and have to be. A template is two languages on purpose —
# that is the entire definition — so matching the ERB opening tag flagged the
# thing that makes the file work. Across RAILS' 428 views this rule produced
# 6,826 findings, 75% of everything MASTER reported about those files, and every
# one of them said "this template contains a template". The law/ header calls
# that the decorator-massacre failure mode: a rule whose false-positive rate
# makes the report unreadable stops being enforcement and becomes noise.
#
# The genuine html case — an inline script or style block, five files in the
# whole tree — is NO_INLINE_SCRIPT_BLOCK, where the detector can be honest about
# what it wants instead of catching a language marker by accident.
# The registry twin retired 2026-08-21: its non-erb branch duplicated this
# detector and its erb branch duplicated NO_INLINE_SCRIPT_BLOCK. The bare
# `SQL|HEREDOC` word-match retired with it — it fired on every heredoc
# closing delimiter and on prose that mentioned SQL; only an opening heredoc
# tag smuggles a grammar in.
Law.define(:NO_MULTIPLE_LANGUAGES) do
  source "MASTER-native (one language per file)"
  ask "Does this file embed multiple languages or notations, or does the artifact mix incompatible frameworks or media layers?"
  # A regex that matches `<%` is not ERB, and a string naming a heredoc tag is
  # not a heredoc. Unmasked this flagged the scanner's own ERB detectors, the
  # source-masking constants and css_coverage_lint's comment stripper — 35 of 72
  # findings were code ABOUT an embedded language rather than an instance of one,
  # which is the shape law.rb's `conduct` already neutralises for law/ itself.
  #
  # A heredoc bound to a constant is exempt because it is the fix: `good` here is
  # `connection.exec(query)`, meaning the other language lives in a name rather
  # than inside a call. PROBE = <<~JS and SCHEMA = <<~SQL are already that, and
  # flagging them asks for a change the rule cannot describe.
  # Strings are not masked, and must not be: `template = "<%= x %>"` is a Ruby
  # file carrying an ERB template, which is the defect exactly, and blanking
  # string literals made the rule blind to its own primary case. What
  # distinguishes it from a scanner naming the delimiter is completeness — an
  # ERB tag opens and closes. `ERB_OPEN = "<%"` is a pattern; `"<%= x %>"` is a
  # template. Regexes stay masked, since `/<%|<script\b/` is a detector.
  detect do |line|
    next false if line.match?(/\A\s*[A-Z][A-Z0-9_]*\s*=\s*<<[~-]/)
    # A needle is not a template. The source checks search a file for the exact
    # text they require — `body.include?('import("<%= asset_path(...) %>")')` —
    # and the ERB tag there is the thing being looked for, not a second language
    # this file speaks.
    next false if line.match?(/\.(?:include\?|match\?|scan|index|start_with\?|end_with\?)\(/)

    masked = line.gsub(Regexp.new('(?<![\w)\]])/(?:[^/\\\\\n]|\\\\.)+/[mixo]*')) { |m| "\0" * m.length }
    masked.gsub!(/%r[{(\[](?:[^})\]\\]|\\.)*[})\]][mixo]*/) { |m| "\0" * m.length }
    masked.match?(/<%.*%>|<script\b|<style\b|<<[~-]?["'`]?(?:SQL|HTML|CSS|JS|JAVASCRIPT)\b/)
  end
  fix "One language per layer. Separate into distinct files or clearly demarcated sections."
  bad  "rows = connection.exec(<<~SQL)"
  good "rows = connection.exec(query)"
end

# Every Layout (Bell & Pickering): let the content size the box. A fixed pixel
# height on a container is a promise about content the container cannot keep —
# text wraps, translations run long (Norwegian does), and the box clips or
# spills. min-height states the same floor without the ceiling. Below 100px
# the element is a control or a media frame sizing itself, not a text
# container, so the law starts where flowing content starts.
#
# The book's other axiom — space between siblings belongs to the parent (gap),
# not the children (margin-bottom chains) — is not per-line decidable: whether
# a margin is a chain depends on the siblings, which only the rendered tree
# knows. It stays a review judgment, not a detector.
Law.define(:FIXED_HEIGHT) do
  source "Every Layout (Bell & Pickering) - the content sizes the box"
  # A drawn stage — an art frame, a product-photo crop window — sizes itself
  # by contract, not by its content. Those lines carry scan: intentional with
  # the reason; the marker keeps the law on flowing-content boxes.
  detect { |line| line.match?(/(?<![a-z-])height:\s*[1-9]\d{2,}px/) && !line.match?(/scan:\s*intentional\b/) }
  fix "Use min-height for a floor, or let the content size the box."
  bad  ".card { height: 300px; }"
  good ".card { min-height: 300px; }"
end

# Modern web-platform laws are review laws: the rendered tree, browser support,
# and component context decide whether a platform primitive is appropriate.

Law.define(:INTRINSIC_LAYOUT) do
  source "Modern CSS intrinsic layout - web.dev Learn CSS"
  ask "Does the layout use fixed dimensions, absolute positioning for ordinary alignment, sibling margin chains, breakpoint patches, redundant wrappers or JavaScript sizing where native content-driven layout would be simpler? Identify the actual relationship and preserve intentional overlays, media crops and product designs."
  fix "Use flex with gap and wrapping for one-dimensional flow; grid with minmax(), auto-fit or auto-fill for two-dimensional alignment; min-inline-size: 0 where shrinking is intended; logical properties, clamp() and aspect-ratio when appropriate. Reuse the owning shared primitive. Preserve source order, focus, semantics and intended appearance; verify narrow and wide renders and long content."
  bad "card { width: 420px; }"
  good "card { width: min(100%, 28rem); }"
end

Law.define(:CONTAINER_RESPONSIVENESS) do
  source "CSS Container Queries - web.dev Learn CSS"
  ask "Does a reusable component respond to the viewport even though its actual constraint is the size of its containing component?"
  fix "Use a named or nearest container query when the component's behavior depends on container size."
  bad "@media (max-width: 700px) { .card { ... } }"
  good "@container (max-width: 30rem) { .card { ... } }"
end

Law.define(:MODERN_FORMS) do
  source "CSS field-sizing - Baseline 2026"
  ask "Do forms use brittle sizing, repeated control selectors, redundant layout wrappers or competing overrides where shared, intrinsic controls and scoped state styles would be simpler? Consider labels, errors, long translations, mobile keyboards and autofill."
  fix "Consolidate control selectors without changing cascade order or specificity; prefer parent gap, flexible input tracks, logical sizing and supported field-sizing where useful. Keep native labels, validation, focus, touch targets and protected product styles."
  bad "textarea { height: 96px; }"
  good "textarea { field-sizing: content; }"
end

Law.define(:NATIVE_DISCLOSURE) do
  source "Popover and dialog - web.dev Learn CSS"
  ask "Does the interface recreate a disclosure, popover, or dialog primitive with unnecessary custom state and positioning?"
  fix "Prefer semantic dialog, popover, details, and native open-state behavior when their contracts match the interaction."
  bad ".menu.is-open { display: block; }"
  good "[popover]:popover-open { ... }"
end

Law.define(:ANCHOR_RELATIONSHIPS) do
  source "CSS Anchor Positioning - web.dev Learn CSS"
  ask "Is a floating element positioned relative to another element through brittle coordinates or JavaScript when their spatial relationship is stable?"
  fix "Prefer declarative anchor positioning where browser support and the interaction contract permit it."
  bad ".menu { left: 183px; top: 72px; }"
  good ".menu { position-anchor: --trigger; position-area: block-end span-inline-end; }"
end

Law.define(:SCOPED_CSS) do
  source "CSS @scope - Baseline 2026"
  ask "Can a component's styles leak across unrelated DOM regions because its selectors are broader than its ownership boundary?"
  fix "Prefer component-local selectors or @scope where it removes selector leakage without adding unnecessary abstraction."
  bad ".card h2 { ... }"
  good "@scope (.card) { h2 { ... } }"
end

Law.define(:MOBILE_VIEWPORT) do
  source "Modern viewport units - web platform"
  ask "Does a mobile layout assume a stable viewport height when browser chrome, safe areas, or the virtual keyboard can change the available space?"
  fix "Use svh, dvh, lvh, env(safe-area-inset-*), and intrinsic layout according to the actual interaction requirement."
  bad ".screen { height: 100vh; }"
  good ".screen { min-height: 100dvh; }"
end

Law.define(:SCROLL_INTEGRITY) do
  source "CSS overflow and modern scroll containers - web.dev Learn CSS"
  ask "Does the layout create accidental page overflow, nested scroll traps, or a scroll container that breaks sticky or touch interaction?"
  fix "Give each scroll container one intentional axis and verify the rendered scroll and sticky behavior at mobile widths."
  bad ".shell { overflow: auto; }"
  good ".shell { overflow-x: clip; overflow-y: auto; }"
end

Law.define(:MOTION_ACCESSIBILITY) do
  source "Web accessibility and reduced motion - web.dev"
  ask "Does motion ignore the user's reduced-motion preference or animate a state whose continuity can be communicated without motion?"
  fix "Respect prefers-reduced-motion and keep transitions short, purposeful, and nonessential."
  bad ".page { animation: zoom 2s infinite; }"
  good "@media (prefers-reduced-motion: reduce) { * { animation-duration: 1ms; } }"
end

Law.define(:NAVIGATION_CONTINUITY) do
  source "View Transitions and Navigation API - Baseline 2026"
  ask "Does a same-origin navigation or state transition unnecessarily destroy context when continuity would make the relationship between states clearer?"
  fix "Preserve scroll, focus, state, and visual continuity first; use View Transitions or the Navigation API only when they simplify a real transition."
  bad "navigate_to(result); reset_all_page_state"
  good "navigate_to(result); preserve_context"
end

Law.define(:INTERACTION_PERFORMANCE) do
  path "RAILS/"
  source "Web rendering performance - compositor-safe interaction motion"
  ask "Does frequent interaction motion stay on transform and opacity where possible, avoid layout properties such as top/width/height, and avoid permanent will-change or expensive visual effects?"
  fix "Animate transform and opacity for interaction feedback; let layout properties remain stable, and add will-change only around a measured animation boundary when it removes a real hitch."
  bad ".card { transition: width 300ms, top 300ms; }"
  good ".card { transition: transform var(--duration-m3-short) var(--ease-m3-spring), opacity var(--transition-fast) var(--ease-out); }"
end

Law.define(:STATE_CHOREOGRAPHY) do
  path "RAILS/"
  source "Interaction feedback - loading, success and failure are observable states"
  ask "Does an action expose a coherent state sequence such as idle -> working -> success/failure, with the final state remaining understandable after motion stops? Do not rely on color, motion, or a short-lived flash as the only evidence."
  fix "Give each important action an explicit state, choreograph its transition with the shared motion tokens, and keep a static success or failure representation for reduced motion."
  bad "Tap Pay; briefly spin; disappear with no persistent result."
  good "Tap Pay -> working state -> self-drawing success mark or persistent failure state; all meanings remain available without motion."
end

Law.define(:GESTURE_OWNERSHIP) do
  path "RAILS/"
  source "Pointer Events and touch-action - gesture ownership"
  ask "Does a drag or swipe surface explicitly declare which pan remains with the browser and which axis belongs to the interaction? A direct-manipulation gesture must not compete silently with page scrolling, navigation gestures, or pull-to-refresh."
  fix "Declare touch-action on the gesture surface: use pan-y for horizontal swipes in a vertical page, pan-x for vertical rails, or none when the interaction deliberately owns both axes. Keep an equivalent keyboard/control path."
  bad ".card-stack { touch-action: auto; }"
  good ".card-stack { touch-action: pan-y; }"
end

# Five decorative devices a model reaches for by habit. Each is judged by what
# the mark does for the reader, not by its look, and each carries the
# constitutional law it serves: DENSITY (a mark that carries no information is
# noise) or LINEARITY (structure belongs to the element tree, not to glyphs
# between words). Rendered values stay operator-owned (RENDERED_VALUES), so none
# of these names a replacement colour, face or size. Detection lives once, here,
# so the laws and the false-positive census in test_design_marks.rb read the
# same patterns.
module DesignMarks
  module_function

  # Guarded: Law.load_all re-evaluates a changed law file in the same process.
  unless const_defined?(:ARROW_GLYPH)
    ARROW_GLYPH = "(?:\u2192|&rarr;|&#8594;|&#x2192;|->|&gt;&gt;|>>|▸|&#9656;|&#x25b8;)"
  end
  DOT_GLYPH = "(?:\u00B7|&middot;|&#183;|&#xb7;)" unless const_defined?(:DOT_GLYPH)

  # The innermost { … } blocks of a stylesheet, with their selector.
  def blocks(text)
    text.scan(/([^{};]*)\{([^{}]*)\}/m).map { |selector, body| [selector.strip, body] }
  end

  # px / rem / em value under the body size, or a named small step.
  def small_size?(body)
    value = body[/font-size\s*:\s*([^;}\n]+)/i, 1].to_s.strip
    return false if value.empty?
    return true if value.match?(/(?:--|\$)(?:font-?(?:size-?)?)?(?:2?xs|sm|small|caption|label|micro|tiny)\b/i)

    number = value[/\A([\d.]+)(rem|em|px)\b/i, 1]
    return false unless number

    value.match?(/px\b/i) ? number.to_f < 16 : number.to_f < 1
  end

  # Tracked all-caps eyebrows: uppercase and non-zero tracking together, on text
  # that is small or that the author named an eyebrow, kicker or overline.
  def eyebrow_blocks(text)
    blocks(text).select do |selector, body|
      next false unless body.match?(/text-transform\s*:\s*uppercase/i)

      # Heading case is structural, not a decorative label treatment. A heading
      # remains a finding even when it is large or has no tracking; proper case
      # is consistent across the levels and the page H1 carries the hierarchy.
      heading = selector.match?(/(?:\A|[\s,>])h[1-6](?=$|[\s,.:#\[])/i) ||
                selector.match?(/\.(?:page-title|section-title|empty-state-title|item-detail-title|amber-look-title|store-heading)\b/i)
      next true if heading

      next false unless body.match?(/letter-spacing\s*:\s*+(?!0(?:\.0+)?(?:px|r?em)?\s*[;}\n]|normal|inherit|initial|unset)[^;}\n]+/i)

      selector.match?(/eyebrow|kicker|overline/i) || small_size?(body)
    end
  end

  def eyebrow_class?(line) = line.match?(/class\s*[:=]\s*["'][^"']*\b(?:eyebrow|kicker|overline)\b/i)

  # A glyph that points at the next step, appended to the label of a link or button.
  def arrow_label?(line)
    return true if line.match?(%r{<(?:a|button)\b[^>]*>[^<]*?\s#{ARROW_GLYPH}\s*</(?:a|button)>}i)
    return true if line.match?(%r{<span\b[^>]*>\s*#{ARROW_GLYPH}\s*</span>}i)

    line.match?(/\b(?:link_to|button_to|submit|link_to_if)\b\s*\(?\s*(["'])[^"']*?\S\s*#{ARROW_GLYPH}\s*\1/)
  end

  # `A · B · C`: two or more dot separators between words, or a join(" · ").
  def dotted_meta?(line)
    return false if line.match?(/<title\b|<meta\b/i)
    return true if line.match?(/\.join\(\s*["'] ?#{DOT_GLYPH} ?["']\s*\)/)

    line.scan(/\S\s+#{DOT_GLYPH}\s+\S/).length >= 2
  end

  # A gradient painted as a surface. A fade to transparent is a functional edge
  # (a scroll hint, a scrim under text), so it is spared, as is a mask, a solid
  # fill and a hard-stop data bar.
  def gradient_wash?(line)
    return false unless line.match?(/(?:background(?:-image)?|--[\w-]+)\s*:[^;]*(?:linear|radial|conic)-gradient\(/i)

    return false if line.match?(/transparent|\bmask/i)

    # A colour used twice is a hard stop or a solid fill: a hairline or a data bar.
    !line.scan(/var\(--[\w-]+\)|#\h{3,8}\b/).tally.value?(2)
  end

  # Leading-zero counters and literal 0N labels: ornament on items that need no order.
  def ordinal_ornament?(line)
    return true if line.match?(/counter\([^)]*decimal-leading-zero/i)
    return true if line.match?(/content\s*:\s*["']0\d\b/)
    return true if line.match?(/>\s*0[1-9]\s*[\/.]?\s*</)

    line.match?(/(?:["']0<%=|["']%02d["']\s*%\s*\(?\s*\w*(?:index|idx|\bi\b)\b?|<%=\s*["']%02d["']\s*%\s*\(?[^%]*(?:index|idx|\+\s*1))/)
  end
end

Law.define(:NO_EYEBROW_LABEL) do
  source "DENSITY - a small tracked all-caps line above a heading restates the heading's role; Strunk, omit needless words"
  scope :file
  detect do |text|
    DesignMarks.eyebrow_blocks(text).any? || text.each_line.any? { |line| DesignMarks.eyebrow_class?(line) }
  end
  fix "Drop the eyebrow; let the heading and the page structure say where the reader is. A label that names a field stays."
  bad  ".kicker { font-size: 0.75rem; text-transform: uppercase; letter-spacing: 0.1em; }"
  good ".field-label { font-size: 0.875rem; font-weight: 600; }"
end

Law.define(:NO_TRAILING_ARROW) do
  source "DENSITY - a link already says it can be followed; an arrow glyph in its text adds no information"
  detect { |line| DesignMarks.arrow_label?(line) }
  fix "Write the verb and the object (\"Les saken\"); the link styling carries the affordance."
  bad  '<a href="/news">Les mer -></a>'
  good '<a href="/news">Les saken</a>'
end

Law.define(:NO_DOT_SEPARATED_META) do
  source "LINEARITY - structure belongs to the element tree; glyphs between words make a flat string the reader must parse"
  detect { |line| DesignMarks.dotted_meta?(line) }
  fix "Put each fact in its own element (a list item or a span) and let spacing or a border separate them."
  bad  "<p>Bergen \u00B7 3 timer siden \u00B7 12 svar</p>"
  good "<ul class=\"meta\"><li>Bergen</li><li>3 timer siden</li><li>12 svar</li></ul>"
end

Law.define(:NO_DECORATIVE_GRADIENT) do
  source "RENDERED_VALUES and flat design - a gradient wash is a colour the operator did not choose; surfaces are flat tokens"
  detect { |line| DesignMarks.gradient_wash?(line) }
  fix "Paint the surface with its token colour. A fade to transparent over an edge or a scrim under text is allowed."
  bad  ".hero { background: linear-gradient(135deg, var(--a), var(--b)); }"
  good ".hero { background: var(--surface); }"
end

Law.define(:NO_ORDINAL_ORNAMENT) do
  source "LINEARITY - a 01, 02, 03 marker promises a sequence; on items with no order it is decoration"
  detect { |line| DesignMarks.ordinal_ornament?(line) }
  fix "Drop the number, or make the items an ordered list when the order is real."
  bad  ".card::before { content: counter(card, decimal-leading-zero); }"
  good "ol.steps li::marker { content: counter(list-item) \". \"; }"
end

Law.define(:SIGNAL_COLOR_IS_SEMANTIC) do
  source "pub5 visual identity contract - signal colour is a semantic marker, never a general surface or body-text colour"
  scope :file
  detect do |text|
    unsafe_signal_background = text.scan(/([^{}]+)\{([^{}]*)\}/m).any? do |selector, declarations|
      next false unless declarations.match?(/(?:\A|;)\s*background(?:-color)?\s*:\s*var\(\s*--pub5-signal\s*\)/i)

      !selector.strip.match?(/\A#cmd-palette-list\s+li\[data-active\s*=\s*["']?1["']?\]\z/i)
    end
    direct_signal_text = text.scan(/([^{}]+)\{([^{}]*)\}/m).any? do |_selector, declarations|
      declarations.match?(/(?:\A|;)\s*color\s*:\s*var\(\s*--pub5-signal\s*\)\s*(?:!important\s*)?;/i)
    end

    unsafe_signal_background || direct_signal_text
  end
  fix "Use the signal only as a selected-state marker with explicit signal ink; use the local product accent for ordinary buttons, page surfaces and text."
  bad <<~CSS
    .hero {
      background: var(--pub5-signal);
      color: var(--pub5-signal);
    }
  CSS
  good <<~CSS
    #cmd-palette-list li[data-active="1"] {
      background: var(--pub5-signal);
      color: var(--pub5-signal-ink);
    }

    .home-feed-view.is-active {
      border-block-end-color: var(--pub5-signal);
    }

    .page {
      background: var(--surface);
      color: var(--text);
    }
  CSS
end

# Paragraph separation and the printed page (Bringhurst 2.3, Butterick, Tschichold). The
# rendered half of the paragraph Law is an adapter over a design_laws snapshot.
require_relative "../checks/support/rendered_design"

module Law
  module PageCss
    MM = { "mm" => 1.0, "cm" => 10.0, "in" => 25.4, "pt" => 25.4 / 72, "px" => 25.4 / 96,
           "rem" => 16 * 25.4 / 96, "em" => 16 * 25.4 / 96 }.freeze
    SIDES = %w[top right bottom left].freeze
    # Which of the four sides each value of a 1-, 2-, 3- or 4-value margin shorthand sets.
    SHORTHAND = { 1 => [0, 0, 0, 0], 2 => [0, 1, 0, 1], 3 => [0, 1, 2, 1], 4 => [0, 1, 2, 3] }.freeze
    NONZERO = /\s*:\s*(?!0[;\s}]|0\z)[\d.]/
    INDENT = /text-indent#{NONZERO}/
    SPACED = /margin(?:-block(?:-start|-end)?|-top|-bottom)?#{NONZERO}/
    PAGE = /@page\s*(:left|:right|:first)?\s*\{/
    MEASURE = /(?:max-)?(?:width|inline-size)\s*:\s*(\d+)ch/
    PAGE_SIZE = /(?:\A|[;\s])size\s*:\s*([\d.]+)(mm|cm|in|pt|px)\s+([\d.]+)(mm|cm|in|pt|px)/
    COLUMN = /(?:\A|[;\s])(?:max-)?width\s*:\s*([\d.]+)(mm|cm|in|pt|px|rem|%)/

    module_function

    def rules(src) = src.scan(/([^{}]*)\{([^{}]*)\}/).map { |selector, body| [selector.strip, body] }

    def paragraph?(selector) = selector.split(",").any? { |part| part.strip.match?(/(?:\A|[\s>+~])p\z/) }

    def line_at(src, offset) = src[0, offset].count("\n") + 1

    def mm(value) = value.to_f * MM.fetch(value[/[a-z]+\z/].to_s, 1.0)

    def margins(body)
      values = body[/(?:\A|[;\s])margin\s*:\s*([^;}]+)/, 1].to_s.split.map { |value| mm(value) }
      order = SHORTHAND.fetch(values.size, [])
      SIDES.each_with_index.to_h do |side, index|
        own = body[/margin-#{side}\s*:\s*([^;}]+)/, 1]
        [side, own ? mm(own) : values[order[index].to_i]]
      end
    end

    # inner, top, outer and bottom for a left or right page.
    def faces(pseudo, body, sides = margins(body))
      inner, outer = pseudo == ":left" ? sides.values_at("right", "left") : sides.values_at("left", "right")
      { "inner" => inner, "top" => sides["top"], "outer" => outer, "bottom" => sides["bottom"] }
    end

    # The Law defines the classical proportion appositively: the inner margin is the smallest and
    # the foot is the largest. Ties are allowed at the minimum, because an unbound page centres its
    # column and so gives equal inner and outer margins, which is correct rather than a defect.
    def canon(pseudo, body, sides = margins(body))
      face = faces(pseudo, body, sides)
      return if face.values.compact.size < 4

      inner, foot = face["inner"], face["bottom"]
      return "@page#{pseudo} margins do not leave the inner margin smallest" if face["top"] < inner || face["outer"] < inner
      return "@page#{pseudo} margins do not leave the foot largest" if foot <= face["top"] || foot <= face["outer"]

      nil
    end

    def matches(src, pattern) = src.to_enum(:scan, pattern).map { [Regexp.last_match, Regexp.last_match.begin(0)] }

    def matches(src, pattern) = src.to_enum(:scan, pattern).map { [Regexp.last_match, Regexp.last_match.begin(0)] }

    # An @page body may hold margin boxes (@bottom-center and friends), so braces nest and the
    # shorthand cannot be read by a brace-free regex. Walk to the matching close brace instead.
    def page_blocks(src)
      out = []
      pos = 0
      while (open = src.match(PAGE, pos))
        start = open.end(0) - 1
        depth = 0
        index = start
        while index < src.length
          depth += 1 if src[index] == "{"
          depth -= 1 if src[index] == "}"
          break if depth.zero?

          index += 1
        end
        out << [open[1].to_s, src[(start + 1)...index].to_s, open.begin(0)]
        pos = index + 1
      end
      out
    end

    # The frame a printed page gives its text. A sheet may hold that frame in the @page margin,
    # in a body rule carrying print padding, and in a centred column whose own padding narrows
    # it further. Reading only the @page shorthand misses most of a real business plan.
    def composed_sides(src, page_body)
      sides = margins(page_body)
      return sides if sides.values.any?(&:nil?)
      return sides if page_body[/(?:\A|[;\s])margin\s*:\s*([^;}]+)/, 1].to_s.split.size >= 4 ||
                       page_body.match?(/margin-(?:left|right)\s*:/)

      top, right, bottom, left = body_frame(src)
      sides["top"] += top
      sides["bottom"] += bottom
      sides["right"] += right
      sides["left"] += left
      slack = column_offset(src, page_body)
      sides["left"] += slack if slack
      sides["right"] += slack if slack
      sides
    end

    # Half the slack a centred column leaves on a page, in millimetres.
    def column_offset(src, page_body)
      column = src[COLUMN, 1], src[COLUMN, 2]
      return unless column[0]

      page_width = page_body[PAGE_SIZE, 1]
      page_width = page_width ? mm("#{page_width}#{page_body[PAGE_SIZE, 2]}") : 156.0
      span = column[1] == "%" ? page_width * column[0].to_f / 100 : mm("#{column[0]}#{column[1]}")
      (page_width - span) / 2.0 if span < page_width
    end

# The body's own frame as top, right, bottom, left in millimetres. The last body rule wins,
# because print rules follow base rules, and var() resolves against the sheet's own properties.
def body_frame(src)
  body = rules(src).reverse.find { |selector, _body| selector.split(",").map(&:strip).include?("body") }
  return [0, 0, 0, 0] unless body

  top, right, bottom, left = spacing(src, body[1], "padding")
  return [top, right, bottom, left] unless right.zero? && left.zero?

  # A centred column may hold its sides on the content rule instead of the body.
  column = rules(src).reverse.find { |selector, _body| selector.split(",").map(&:strip).include?("main") }
  return [top, right, bottom, left] unless column

  _t, inline_right, _b, inline_left = spacing(src, column[1], "padding")
  [top, inline_right, bottom, inline_left]
end

# A shorthand's four sides in top, right, bottom, left order, or longhands when present.
# Logical `-inline` / `-block` / `-start` / `-end` longhands set the physical sides too.
def spacing(src, decl, name)
  parts = decl[/(?:\A|[;\s])#{name}\s*:\s*([^;}]+)/, 1].to_s.split
  order = SHORTHAND.fetch(parts.size, [0, 0, 0, 0])
  inline = decl[/(?:\A|[;\s])#{name}-inline\s*:\s*([^;}]+)/, 1]
  block = decl[/(?:\A|[;\s])#{name}-block\s*:\s*([^;}]+)/, 1]
  %w[top right bottom left].each_with_index.map do |side, index|
    own = decl[/(?:\A|[;\s])#{name}-#{side}\s*:\s*([^;}]+)/, 1]
    own ||= inline if %w[left right].include?(side)
    own ||= block if %w[top bottom].include?(side)
    length(src, own || parts[order[index]].to_s)
  end
end

# A declared length in millimetres, resolving var() against the sheet and % against the page.
def length(src, value)
  text = value.to_s.strip.sub(/\A-/, "")
  name = text[/\Avar\(\s*(--[\w-]+)/, 1]
  text = src[/(?:\A|[;\s])#{Regexp.escape(name)}\s*:\s*([^;}]+)/, 1].to_s if name
  return text.to_f * 156.0 / 100 if text.end_with?("%")

  mm(text)
end

    def page_findings(src)
      pages = page_blocks(src).filter_map do |pseudo, page_body, at|
        (message = canon(pseudo, page_body, composed_sides(src, page_body))) && [message, at]
      end
      wide = matches(src, MEASURE).reject { |width, _at| width[1].to_i.between?(55, 75) }
      pages + wide.map { |width, at| ["measure #{width[1]}ch is outside 55-75ch", at] }
    end

    # A document that gives itself a page size prints as a book, and every page of a book is numbered.
    def folio_findings(src)
      blocks = page_blocks(src)
      return [] unless blocks.any? { |_pseudo, page_body, _at| page_body.match?(PAGE_SIZE) }
      return [] if src.match?(/@[\w-]+\s*\{[^{}]*counter\(\s*page\s*\)/)

      [{ line: line_at(src, blocks.first[2]), message: "the page box declares a book size but no folio - number every page" }]
    end

    def both_devices(src)
      rules = rules(src).select { |selector, _body| paragraph?(selector) || selector.match?(/\bp\s*\+\s*p\z/) }
      indent = rules.find { |_selector, body| body.match?(INDENT) }
      return [] unless indent && rules.any? { |_selector, body| body.match?(SPACED) }

      [{ line: line_at(src, src.index(indent[1])), message: "paragraphs are indented and spaced - choose one device" }]
    end

    def paragraphs(**fields) = %w[p.a p.b].map { |key| Deploy::RenderedDesign.element(key, pid: 1, **fields) }
  end

  P = PageCss

  ::Law.define(:PARAGRAPH_SEPARATION_ONE_DEVICE) do
    source "Bringhurst 2.3.1-2.3.2; Butterick, indent or space, don't use both; Tschichold, The Form of the Book"
    tags %i[TYPOGRAPHY]
    snap = Deploy::RenderedDesign
    path Regexp.union(/\.s?css\z/, snap::SNAPSHOT)
    fix "Separate paragraphs by space (p + p { margin-block-start }) or by an indent of one en, never both; " \
        "never indent the first."
    bad "p { margin-block: 1.5em; text-indent: 1em; }\n"
    good "p + p { margin-block-start: 1.5em; }\n"
    check { |src, _path| P.both_devices(src).map { |hit| finding(**hit) } }
    adapter(:rendered_ui, languages: %i[json], example_path: snap::EXAMPLE,
                          bad: snap.fixture(elements: P.paragraphs(text_indent: 16, margin_block: [24, 24])),
                          good: snap.fixture(elements: P.paragraphs(margin_block: [0, 24]))) do |text, file|
      snap.findings(:PARAGRAPH_SEPARATION_ONE_DEVICE, text, file).map { |hit| finding(**hit) }
    end
  end

  ::Law.define(:PRINT_PAGE_CANON) do
    source "Tschichold, The Form of the Book (1991): the 2:3:4:6 canon from Van de Graaf and Villard; Bringhurst ch. 8"
    tags %i[TYPOGRAPHY]
    path %r{(?:\A|/)BIZ/}
    example_path "/repo/BIZ/print.css"
    fix "Set @page margins inner < top < outer < bottom near 2:3:4:6 (22mm 33mm 44mm 66mm), mirrored on :left, " \
        "and the measure at 55-75ch."
    bad "@page { margin: 20mm; }\n"
    good "@page :right { margin: 33mm 44mm 66mm 22mm; }\n@page :left { margin: 33mm 22mm 66mm 44mm; }\n"
    check { |src, _path| P.page_findings(src).map { |message, at| finding(line: P.line_at(src, at), message:) } }
  end

  ::Law.define(:PRINT_FOLIO_PRESENCE) do
    source "Bringhurst, The Elements of Typographic Style, ch. 2: every page of a book is numbered"
    tags %i[TYPOGRAPHY]
    path %r{(?:\A|/)BIZ/}
    example_path "/repo/BIZ/print.css"
    fix "Number every page of a multi-page print: @page { size: 156mm 234mm; @bottom-center { content: counter(page); } }."
    bad "@page { size: 156mm 234mm; margin: 18mm 0 24mm; }\n"
    good "@page { size: 156mm 234mm; margin: 18mm 0 24mm; @bottom-center { content: counter(page); } }\n"
    check { |src, _path| P.folio_findings(src).map { |hit| finding(**hit) } }
  end
end
