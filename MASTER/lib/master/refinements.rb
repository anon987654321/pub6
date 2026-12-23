# frozen_string_literal: true

require "digest"
require "json"
require "set"
require_relative "log"
require_relative "scan"

module Master
  ROOT ||= File.expand_path("../..", __dir__)
end

require_relative "law"
require_relative "constitution"

module Master
  # Discovers refinement leads from observed source without changing it.
  #
  # A lead is a proposed improvement, not a finding: it names the source
  # location, the proposed change, the acceptance criterion and the evidence
  # still missing. Static detectors prove the observation; rendered, acoustic
  # or model judgement remains an evidence gap unless a native tool observed
  # it. Leads are advisory and never a reason to refuse or rewrite.
  class Refinements
    Dimension = Struct.new(:name, :question, keyword_init: true)
    Candidate = Struct.new(:id, :dimension, :path, :line, :kind, :source, :proposed,
                           :acceptance, :evidence, :confidence, :mechanism,
                           keyword_init: true) do
      def to_h
        { id:, dimension:, path:, line:, kind:, source:, proposed:, acceptance:,
          evidence:, confidence:, mechanism: }
      end

      def <=>(other)
        [RANK.fetch(dimension, 9), -CONFIDENCE_RANK.fetch(confidence, 0), path, line, id] <=>
          [RANK.fetch(other.dimension, 9), -CONFIDENCE_RANK.fetch(other.confidence, 0),
           other.path, other.line, other.id]
      end
    end

    DIMENSIONS = {
      correctness: "Does the change make behaviour, money, state or evidence more correct?",
      simplicity: "Can the same behaviour survive with less structure or duplicated meaning?",
      intelligence: "Does the change improve adaptation, routing, verification or judgement?",
      usability: "Can a real person complete the task with less effort, risk or confusion?",
      aesthetics: "Does the change improve perception without changing meaning or access?",
      performance: "Does the change reduce work, bytes or latency without harming quality?",
      domain_craftsmanship: "Does the change improve the discipline of the domain artifact?"
    }.freeze

    RANK = { correctness: 0, usability: 1, aesthetics: 2, performance: 3,
             simplicity: 4, intelligence: 5, domain_craftsmanship: 6 }.freeze
    CONFIDENCE_RANK = { "high" => 2, "medium" => 1, "low" => 0 }.freeze
    MAX_LEADS = 300
    CSS_DECLARATION = /(?<selector>[^{}]{0,300})\{(?<body>[^}]*)\}/m
    CSS_COMMENT = %r{/\*.*?\*/}m
    RESERVED_RECEIPT = /reserved:\s*container\b/
    RESERVED_IMAGE = /<(\w+)[^>]*\bclass="([^"]*)"[^>]*>((?:\s|<%[^>]*%>)*)<img\b/m
    MARKUP = %w[.html .htm .erb].freeze
    DECLARATION = /(?<property>[a-z-]+)\s*:\s*(?<value>[^;]+);/i

    class << self
      def discover(root:, paths: nil, limit: MAX_LEADS)
        new(root:, paths:).discover(limit)
      end

      def dimensions
        DIMENSIONS.map { |name, question| Dimension.new(name:, question:) }
      end
    end

    # A law fixture is written to be caught, so it is not a lead.
    def initialize(root:, paths: nil)
      @root = File.realpath(root)
      @files = Scan.files(@root, paths || ["."]).reject { |path| Scan.fixture?(path) }
      @scan = Scan.new(@files, root: @root).run
      admit_markup
    end

    def discover(limit = MAX_LEADS)
      candidates = []
      candidates.concat(simplicity_leads)
      candidates.concat(usability_leads)
      candidates.concat(aesthetics_leads)
      candidates.concat(performance_leads)
      candidates.uniq(&:id).sort.first(limit)
    end

    private

    # The CLI boots on hosts that cannot build the parser, so its absence is a
    # named gap in the leads rather than a load failure for every command.
    def admit_markup
      count = @files.count { |path| markup?(path) }
      require "nokogiri" if count.positive?
    rescue LoadError
      @files.reject! { |path| markup?(path) }
      Log.out("leads", "SKIPPED #{count} markup files; nokogiri unavailable")
    end

    def markup?(path) = path.end_with?(*MARKUP)

    def simplicity_leads
      architecture = @scan.measure.fetch(:architecture)
      identical_content_leads(architecture) + method_clone_leads(architecture)
    end

    def identical_content_leads(architecture)
      Array(architecture[:identical_content]).filter_map do |group|
        next if group.size < 2
        next if group.all? { |path| generated_projection?(path) }

        candidate(
          dimension: :simplicity, path: group.first, line: 1, kind: "identical_content",
          source: "byte-identical copies: #{group.join(', ')}",
          proposed: "Choose one canonical owner by call graph, migrations and generated projections; reroute or delete the rest only after proving no independent content.",
          acceptance: "Every caller, import, migration and generated projection resolves to the canonical owner; the full suite passes; no historical evidence is deleted.",
          evidence: "Digest equality only; callers and ownership are not traced.",
          confidence: "low", mechanism: "scan architecture"
        )
      end
    end

    # A projection is written by the constitution generator, so the generator
    # owns it; two projections that agree are that generator working.
    def generated_projection?(path)
      File.read(File.join(@root, path), 200).to_s.include?(Constitution::ENTRY_BEGIN)
    rescue SystemCallError
      false
    end

    def method_clone_leads(architecture)
      Array(architecture[:method_clones]).filter_map do |group|
        paths = group.map { |row| row.first }.uniq
        next if paths.size < 2

        candidate(
          dimension: :simplicity, path: paths.first, line: 1, kind: "method_clones",
          source: "matching nontrivial Ruby method shapes: #{paths.join(', ')}",
          proposed: "Compare the methods semantically; extract a shared implementation only when behaviour and edge cases match.",
          acceptance: "Differential tests cover both call paths and edge cases; extracted behaviour is unchanged; no unjustified growth.",
          evidence: "Shape similarity only; equivalence is not proven.",
          confidence: "low", mechanism: "scan architecture"
        )
      end
    end

    def usability_leads
      @files.filter_map do |path|
        text = read_text(path)
        next unless text

        usability_leads_for(path, text)
      end.flatten
    end

    def usability_leads_for(path, text)
      if markup?(path)
        html_usability(path, text)
      elsif path.end_with?(".css", ".scss", ".sass")
        css_usability(path, text)
      else
        []
      end
    end

    def aesthetics_leads
      leads = []
      @files.each do |path|
        text = read_text(path)
        next unless text

        leads.concat(css_aesthetics(path, text)) if path.end_with?(".css", ".scss", ".sass")
      end
      leads
    end

    def performance_leads
      leads = []
      @files.each do |path|
        text = read_text(path)
        next unless text

        if markup?(path)
          leads.concat(html_performance(path, text))
        elsif path.end_with?(".css", ".scss", ".sass")
          leads.concat(css_performance(path, text))
        end
      end
      leads
    end

    def html_usability(path, text)
      document = parse_document(text)
      label_ids = document.css("label[for]").filter_map { |label| label["for"] }.to_set
      heading_leads(path, text, document) + image_alt_leads(path, text, document) +
        control_leads(path, text, document, label_ids) + label_leads(path, text, document) +
        metadata_leads(path, text, document)
    end

    # UX082: a head that declares the same fact twice advertises conflicting
    # facts about itself; the four classic repeats are reported.
    REPEATED_METADATA = %w[description viewport title canonical].freeze

    def metadata_leads(path, text, document)
      head = document.at_css("head")
      return [] unless head

      counts = Hash.new(0)
      head.css("meta[name]").each { |meta| counts[meta["name"].to_s.downcase] += 1 }
      head.css("title").each { counts["title"] += 1 }
      head.css("link").each { |link| counts["canonical"] += 1 if link["rel"].to_s.downcase == "canonical" }
      REPEATED_METADATA.filter_map do |name|
        next unless counts[name] > 1

        candidate(
          dimension: :usability, path: path, line: [line_for_fragment(text, name), 1].max,
          kind: "repeated_metadata",
          source: "#{counts[name]} #{name} declarations in one head",
          proposed: "Keep one #{name} declaration; repeated head metadata makes the document advertise conflicting facts about itself.",
          acceptance: "The served document head carries exactly one #{name} and crawlers and browsers read a single unambiguous value.",
          evidence: "Static head only; template interpolation and served output are not observed.",
          confidence: "high", mechanism: "nokogiri head"
        )
      end
    end

    # UX085: an aligned field label names exactly one control — either it
    # points at the control's id or it wraps the control. A label that does
    # neither reads text that belongs to no field.
    def label_leads(path, text, document)
      return [] if path.end_with?(".erb")

      named = document.css("input, select, textarea, button, meter, output, progress").filter_map { |control| control["id"] }.to_set
      document.css("label").filter_map do |label|
        target = label["for"]
        next if target && named.include?(target)
        next if target.nil? && label.css("input, select, textarea, button, meter, output, progress").any?

        candidate(
          dimension: :usability, path: path, line: line_for(text, label),
          kind: "dangling_label_for",
          source: target ? "label for=#{target} names no control in this document" : "label wraps no form control and names none",
          proposed: "Point the label at its control's id or wrap the control inside the label, so every field reads one aligned name.",
          acceptance: "Clicking the label focuses the field and the accessibility tree pairs each label with exactly one control.",
          evidence: "Static DOM of this document only; rendered geometry, click routing and split partials are not observed.",
          confidence: "medium", mechanism: "nokogiri a11y"
        )
      end
    end

    def heading_leads(path, text, document)
      leads = []
      previous = nil
      document.css("h1, h2, h3, h4, h5, h6").each do |heading|
        level = heading.name.delete("h").to_i
        if previous && level > previous + 1
          leads << candidate(
            dimension: :usability, path: path, line: line_for(text, heading),
            kind: "heading_skip",
            source: "heading jumps from h#{previous} to h#{level}",
            proposed: "Restore a logical heading order or use a non-heading style hook for the skipped level.",
            acceptance: "Screen-reader heading outline and keyboard navigation show one logical level sequence; visual hierarchy is preserved.",
            evidence: "Source outline only; rendered document and accessibility tree not observed.",
            confidence: "medium", mechanism: "nokogiri outline"
          )
        end
        previous = level
      end
      leads
    end

    def image_alt_leads(path, text, document)
      document.css("img").filter_map do |image|
        next if image.attribute("alt")

        candidate(
          dimension: :usability, path: path, line: line_for(text, image),
          kind: "image_missing_alt",
          source: "image without an alt attribute",
          proposed: "Add a descriptive alt, or alt=\"\" only when the image is genuinely decorative and the adjacent text carries the meaning.",
          acceptance: "Screen-reader and 200% zoom review confirms the alternative or decorative role; no meaning is lost.",
          evidence: "Attribute absence only; image purpose and adjacent text not judged.",
          confidence: "high", mechanism: "nokogiri a11y"
        )
      end
    end

    def control_leads(path, text, document, label_ids)
      return [] if path.end_with?(".erb")

      document.css("button, a, input, select, textarea").filter_map do |control|
        next if control.name == "input" && control["type"] == "hidden"
        next if accessible_name?(control, label_ids)

        candidate(
          dimension: :usability, path: path, line: line_for(text, control),
          kind: "control_no_accessible_name",
          source: "#{control.name} without text, aria-label, aria-labelledby or title",
          proposed: "Add an accessible label or visually hidden text that names the control's action.",
          acceptance: "Accessibility tree exposes a persistent name; keyboard and screen-reader review confirms the action.",
          evidence: "Static DOM only; rendered name computation and interaction not observed.",
          confidence: "medium", mechanism: "nokogiri a11y"
        )
      end
    end

    def html_performance(path, text)
      document = parse_document(text)
      missing_dimension_leads(path, text, document) + oversized_image_leads(path, text, document) +
        embed_dimension_leads(path, text, document)
    end

    # UX087: an embed that loads late shifts everything under it unless its
    # box is reserved before it arrives. A stylesheet (global or the
    # document's own inline block) that gives the embed's class or id an
    # aspect-ratio, a fixed position or an explicit height reserves the box.
    def embed_dimension_leads(path, text, document)
      inline = document.css("style").map(&:text).join(" ")
      reservations = stylesheet_declarations + inline.to_s.gsub(CSS_COMMENT, " ").scan(CSS_DECLARATION)
      document.css("iframe").filter_map do |embed|
        next if embed.attribute("width") || embed.attribute("height")
        next if embed_reservation_declared?(embed, reservations)

        candidate(
          dimension: :usability, path: path, line: line_for(text, embed),
          kind: "embed_missing_dimensions",
          source: "iframe without width/height attributes",
          proposed: "Add intrinsic dimensions or an aspect-ratio reservation so the surrounding layout stays put while the embed loads.",
          acceptance: "Mobile and desktop capture shows the surrounding content holding its position from first paint through embed load.",
          evidence: "Attribute absence and declared reservations only; rendered layout and cumulative shift not measured.",
          confidence: "medium", mechanism: "nokogiri layout"
        )
      end
    end

    def embed_reservation_declared?(embed, reservations)
      names = embed["class"].to_s.split + embed.parent&.[]("class").to_s.split + [embed["id"]].compact
      return false if names.empty?

      names.any? do |name|
        reservations.any? do |selector, body|
          (selector.include?(".#{name}") || selector.include?("##{name}")) &&
            body.match?(/aspect-ratio\s*:|position\s*:\s*fixed|height\s*:\s*(?!auto)/)
        end
      end
    end

    def missing_dimension_leads(path, text, document)
      document.css("img").filter_map do |image|
        next if image.attribute("width") || image.attribute("height")
        next if reserved_container?(text, image)

        candidate(
          dimension: :performance, path: path, line: line_for(text, image),
          kind: "image_missing_dimensions",
          source: "image without width/height attributes",
          proposed: "Add intrinsic dimensions or an aspect-ratio reservation so the layout cannot shift before the image loads.",
          acceptance: "Mobile and desktop capture shows zero layout shift on first paint; image still scales within its container.",
          evidence: "Attribute absence only; rendered layout and cumulative shift not measured.",
          confidence: "medium", mechanism: "nokogiri performance"
        )
      end
    end

    # An image inside a container that reserves its box cannot shift layout,
    # and a receipt above the image records that. The parsed document has its
    # ERB comments scrubbed away, so the receipt is read from the source: a
    # container element, then receipts and control tags, then the image. The
    # container's own class must carry the aspect-ratio declaration, so a stale
    # receipt still reports the lead.
    def reserved_container?(text, image)
      classes = image.parent ? image.parent["class"].to_s.split : []
      return false if classes.empty?

      (classes & reserved_containers(text)).any? { |name| reservation_declared?(name) }
    end

    def reserved_containers(text)
      text.scan(RESERVED_IMAGE).filter_map do |_tag, classes, gap|
        classes if RESERVED_RECEIPT.match?(gap)
      end.flat_map(&:split).uniq
    end

    def reservation_declared?(class_name)
      stylesheet_declarations.any? do |selector, body|
        selector.include?(".#{class_name}") && body.match?(/aspect-ratio\s*:/)
      end
    end

    def stylesheet_declarations
      @stylesheet_declarations ||= @files.select { |path| path.match?(/\.(?:css|scss|sass)\z/) }.flat_map do |path|
        text = read_text(path).to_s.gsub(CSS_COMMENT, " ")
        text.scan(CSS_DECLARATION).map { |selector, body| [selector.to_s, body.to_s] }
      end
    end

    def oversized_image_leads(path, text, document)
      document.css("img").filter_map do |image|
        source = image["src"]
        next if source.nil? || source.start_with?("data:", "http://", "https://", "//")

        local = source.gsub(/<%=.*?%>/, "")
        next if local.empty? || local.include?("<") || local.include?(">")

        full = File.expand_path(local, File.join(@root, File.dirname(path)))
        next unless File.file?(full)

        size = File.size(full)
        next if size < 250 * 1024
        next if File.extname(full).downcase == ".svg"
        next if image.attribute("srcset") || image.attribute("sizes")

        candidate(
          dimension: :performance, path: path, line: line_for(text, image),
          kind: "image_oversized_without_variants",
          source: "#{File.basename(full)} is #{size} bytes with no srcset/sizes",
          proposed: "Serve appropriately sized responsive variants and let srcset/sizes select them.",
          acceptance: "Throttled mobile and desktop transfers use an appropriate variant; decoded pixels and layout are preserved.",
          evidence: "File size only; browser selection and actual transfer not measured.",
          confidence: "medium", mechanism: "source size"
        )
      end
    end

    def css_usability(path, text)
      focus_leads(path, text) + type_leads(path, text) + animation_leads(path, text)
    end

    # UX088: motion must end for visitors who ask for stillness. An infinite
    # animation in a stylesheet without any prefers-reduced-motion rule is
    # reported; a guarded file is left alone.
    def animation_leads(path, text)
      return [] if text.match?(/prefers-reduced-motion/i)

      text.scan(CSS_DECLARATION).filter_map do |selector, body|
        next if selector.nil? || selector.strip.empty?
        next unless body.match?(/animation(?:-iteration-count)?\s*:[^;]*\binfinite\b/i)

        line = line_for_fragment(text, selector)
        candidate(
          dimension: :usability, path: path, line: line.zero? ? 1 : line,
          kind: "unbounded_animation",
          source: "infinite animation on #{css_selector_text(selector)}",
          proposed: "Bound the animation's iterations or add a @media (prefers-reduced-motion: reduce) rule that stops it, so motion ends for visitors who ask for stillness.",
          acceptance: "Under prefers-reduced-motion the element stays still; with motion allowed the animation has a finite iteration count or an explicit bound.",
          evidence: "Declaration and file-wide guard only; inherited animations, keyframe contents and rendering are not observed.",
          confidence: "medium", mechanism: "css animation scan"
        )
      end
    end

    def focus_leads(path, text)
      text.scan(CSS_DECLARATION).filter_map do |selector, body|
        next if selector.nil? || selector.strip.empty?
        next unless body.match?(/outline\s*:\s*(?:none|0)\s*;/i)
        next if text.match?(/:focus-visible|:focus\b/)

        line = line_for_fragment(text, selector)
        candidate(
          dimension: :usability, path: path, line: line.zero? ? 1 : line,
          kind: "focus_outline_removed",
          source: "outline removed near #{css_selector_text(selector)}",
          proposed: "Replace the removed outline with a visible focus indicator that preserves contrast and does not rely on colour alone.",
          acceptance: "Keyboard-only review shows a clear focus ring on every interactive state at 320, 768 and 1280 widths; contrast is measurable.",
          evidence: "Selector and declaration only; focus states and rendering not observed.",
          confidence: "medium", mechanism: "css focus"
        )
      end
    end

    def type_leads(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        next if selector.nil? || selector.strip.empty?

        body.scan(DECLARATION) do |property, value|
          next unless property.downcase == "font-size"

          size = parse_px(value)
          next unless size && size < 12

          leads << candidate(
            dimension: :usability, path: path, line: line_for_declaration(text, property, value),
            kind: "text_below_12px",
            source: "#{property}: #{value.strip} in #{css_selector_text(selector)}",
            proposed: "Raise the size to at least 12 px, or justify a smaller size only for non-text metadata with a rendered readability check.",
            acceptance: "Rendered text is legible at 320 px and in the actual language/weight; no overlap or clipping.",
            evidence: "Declared value only; rendering and actual root font size not observed.",
            confidence: "medium", mechanism: "css type"
          )
        end
      end
      leads
    end

    def import_defect(path, text, match)
      return "stylesheet @import serializes the cascade at build/load time" if path.match?(/\.s[ac]ss\z/)

      urls = text.scan(/@import\s+(?:url\()?["']?([^"')\s;]+)/i).flatten
      repeated = urls.tally.find { |_url, count| count > 1 }
      return "@import repeats #{repeated.first}" if repeated
      return "@import follows a rule, so the browser drops it" if text[0, match.begin(0)].include?("{")

      nil
    end

    def css_aesthetics(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        next if selector.nil? || selector.strip.empty?

        body.scan(DECLARATION) do |property, value|
          next unless property.downcase == "line-height"

          leading = parse_number(value)
          next unless leading && leading < 1.25
          next unless running_text_selector?(selector)

          leads << candidate(
            dimension: :usability, path: path, line: line_for_declaration(text, property, value),
            kind: "tight_body_leading",
            source: "line-height: #{value.strip} in running-text selector #{css_selector_text(selector)}",
            proposed: "Use a 1.4–1.6 leading for running text, retaining single leading for labels, buttons and headings.",
            acceptance: "Line boxes and paragraph rhythm are measured at 320/768/1280; no overlapping lines or excessive gaps; Norwegian and English wraps are checked.",
            evidence: "Declaration and selector only; actual line boxes and wrap points not observed.",
            confidence: "medium", mechanism: "css type"
          )
        end
      end
      contrast_leads(path, text).each { |lead| leads << lead }
      leads
    end

    def contrast_leads(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        colour = parse_colour(body.match(/color\s*:\s*([^;]+);/i)&.captures&.first)
        background = parse_colour(body.match(/background-color\s*:\s*([^;]+);/i)&.captures&.first)
        next unless colour && background

        ratio = contrast_ratio(colour, background)
        next unless ratio && ratio < 4.5

        leads << candidate(
          dimension: :usability, path: path, line: [line_for_fragment(text, selector), 1].max,
          kind: "low_text_contrast",
          source: "literal #{format_colour(colour)} on #{format_colour(background)} gives #{format("%.2f", ratio)}:1",
          proposed: "Raise contrast to at least 4.5:1 for normal text (3:1 for large text) by adjusting the pair, not by removing the state.",
          acceptance: "Rendered normal and large text, every state (hover, focus, disabled, dark/light) meets the required ratio; no colour-only meaning.",
          evidence: "Literal same-block pair only; inheritance, opacity, overlays, images and variables are unobserved.",
          confidence: "low", mechanism: "css contrast"
        )
      end
      leads
    end

    # A plain .css file has no @use, so a leading @import is the only way it can
    # compose a stylesheet and the module advice does not apply. There, only a
    # repeated URL or an import the browser drops is reported.
    def css_performance(path, text)
      plain = text.to_s.gsub(CSS_COMMENT, " ")
      match = plain.match(/@import\b/i)
      return [] unless match

      source = import_defect(path, plain, match)
      return [] unless source

      [candidate(
        dimension: :performance, path: path, line: plain[0, match.begin(0)].count("\n") + 1,
        kind: "css_import_chain",
        source: source,
        proposed: "Convert @import to @use/@forward where the module system applies, or load the resource once with an explicit link/preload.",
        acceptance: "Build succeeds with identical cascade; render and request/byte budgets are measured before and after.",
        evidence: "Import presence only; build output and network sequence not measured.",
        confidence: "medium", mechanism: "css import"
      )]
    end

    def candidate(**attributes)
      attributes[:evidence] ||= "not observed"
      attributes[:confidence] ||= "low"
      attributes[:mechanism] ||= "static"
      attributes[:id] ||= Digest::SHA256.hexdigest(
        [attributes[:dimension], attributes[:path], attributes[:line], attributes[:kind]].join("\0")
      )[0, 12]
      Candidate.new(**attributes)
    end

    def scrub_erb(text)
      text.gsub(/<%#.*?%>/m, " ")
          .gsub(/<%[-=]*.*?%>/m, " ")
    end

    def parse_document(text)
      fragment = scrub_erb(text)
      return Nokogiri::HTML5(fragment) if defined?(Nokogiri::HTML5)

      Nokogiri::HTML(fragment)
    rescue StandardError
      Nokogiri::HTML.fragment(text)
    end

    def accessible_name?(element, label_ids)
      return true if element["aria-label"] && !element["aria-label"].strip.empty?
      return true if element["aria-labelledby"] && !element["aria-labelledby"].strip.empty?
      return true if element["title"] && !element["title"].strip.empty?
      return true if element.ancestors("label").any?
      return true if element["id"] && label_ids.include?(element["id"])

      text = element.text
      text += element.css("img, svg[aria-label], svg title, svg desc").map do |media|
        media["alt"] || media["aria-label"] || media.text
      end.join
      !text.strip.empty?
    end

    # The captured selector carries any comment sitting between the previous
    # rule and this one, and a group speaks through its last compound. Judge
    # that subject, so a heading, label or control keeps single leading.
    def running_text_selector?(selector)
      selector.to_s.gsub(CSS_COMMENT, " ").split(",").any? do |part|
        running_text_subject?(part.split(/[\s>+~]+/).reject(&:empty?).last.to_s.downcase)
      end
    end

    def running_text_subject?(subject)
      return false if subject.match?(/\A(?:h[1-6]|button|label|input|select|textarea|legend|summary)\b/)
      return false if subject.match?(/(?:^|[-_])(?:title|heading|display|btn|button|label|tab|chip|badge|trigger)\z/)
      return true if subject.match?(/\b(?:body|p|li|dd|dt|blockquote|span|a|div)\b/)

      subject.match?(/(?:text|prose|paragraph|copy|body|content|lead)/)
    end

    def css_selector_text(selector)
      selector.to_s.gsub(CSS_COMMENT, " ").lines.map(&:strip).reject(&:empty?).last.to_s[0, 80]
    end

    def parse_px(value)
      match = value.to_s.strip.match(/\A(-?\d+(?:\.\d+)?)px\z/)
      match && match[1].to_f
    end

    def parse_number(value)
      match = value.to_s.strip.match(/\A(-?\d+(?:\.\d+)?)\z/)
      match && match[1].to_f
    end

    def parse_colour(value)
      return nil if value.nil?

      value = value.strip
      if (match = value.match(/\A#(?<hex>[0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})\z/i))
        hex = match[:hex]
        hex = hex.chars.map { |char| char * 2 }.join if hex.length == 3
        return [hex[0, 2], hex[2, 2], hex[4, 2]].map { |byte| byte.to_i(16) }
      end

      if (match = value.match(/\Argba?\(([^)]+)\)\z/i))
        channels = match[1].split(/[,\s\/]+/).reject(&:empty?).first(3).map(&:to_f)
        return channels if channels.size == 3 && channels.all? { |channel| channel.between?(0, 255) }
      end

      nil
    end

    def contrast_ratio(foreground, background)
      lighter = [relative_luminance(foreground), relative_luminance(background)].max
      darker = [relative_luminance(foreground), relative_luminance(background)].min
      (lighter + 0.05) / (darker + 0.05)
    end

    def relative_luminance(colour)
      [0, 1, 2].sum do |index|
        channel = colour[index] / 255.0
        adjusted = channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
        [0.2126, 0.7152, 0.0722][index] * adjusted
      end
    end

    def format_colour(colour)
      format("#%02x%02x%02x", *colour)
    end

    def line_for(text, node)
      return node.line if node.respond_to?(:line) && node.line&.positive?
      fragment = node.attribute("class") || node.attribute("id") || node.name
      line = line_for_fragment(text, fragment.to_s)
      line.zero? ? 1 : line
    rescue StandardError
      1
    end

    def line_for_fragment(text, fragment)
      return 0 if fragment.nil? || fragment.strip.empty?

      position = text.index(fragment.strip[0, 120])
      position ? text[0, position].count("\n") + 1 : 0
    end

    def line_for_declaration(text, property, value)
      needle = "#{property}: #{value.to_s.strip}"
      position = text.index(needle)
      position ? text[0, position].count("\n") + 1 : 1
    end

    def read_text(path)
      full = File.join(@root, path)
      return nil unless File.file?(full)
      return nil if File.size(full) > 1_000_000

      File.read(full, encoding: "UTF-8")
    rescue SystemCallError, IOError
      nil
    end
  end
end
