# frozen_string_literal: true

module Shared
  # Machine-readable twins of the public HTML surfaces, for answer engines and
  # AI crawlers.
  #
  # llms.txt (https://llmstxt.org/) is a short index: what the site is, and
  # where its public pages live. A markdown twin serves one page's body as plain
  # text so a model can quote clean paragraphs instead of scraping markup.
  #
  # Answer engines quote a passage in isolation. Write every paragraph and every
  # answer to stand alone: no "as above", and no dependence on a heading that the
  # extractor may drop.
  #
  # Plain string building, like Shared::SitemapBuilder: no view context and no
  # gem, so the same builder serves every app and can be unit-tested alone.
  module AgentSurface
    MARKDOWN_TYPE = "text/markdown; charset=utf-8"

    module_function

    # Render an llms.txt body.
    #
    # sections is an array of hashes:
    #   { heading: "Marketplace",
    #     links: [{ title: "All listings", url: "https://...", note: "optional" }] }
    # A link's note is appended after a colon; omit it and the line stays clean.
    def llms_txt(title:, summary:, sections: [])
      lines = [ "# #{title}", "", "> #{summary}", "" ]
      sections.each do |section|
        lines << "## #{section.fetch(:heading)}"
        Array(section[:links]).each do |link|
          note = link[:note].to_s.strip
          suffix = note.empty? ? "" : ": #{note}"
          lines << "- [#{link.fetch(:title)}](#{link.fetch(:url)})#{suffix}"
        end
        lines << ""
      end
      finish(lines)
    end

    # Render a markdown twin of one page.
    #
    # paragraphs come first, then sections of { heading:, paragraphs: [...] }.
    def markdown_twin(title:, paragraphs: [], sections: [])
      lines = [ "# #{title}", "" ]
      Array(paragraphs).each { |paragraph| lines.push(paragraph.to_s, "") }
      sections.each do |section|
        lines.push("## #{section.fetch(:heading)}")
        Array(section[:paragraphs]).each { |paragraph| lines.push(paragraph.to_s, "") }
      end
      finish(lines)
    end

    # The Link header a page sends to name its alternate representation.
    #
    # A markdown twin points back at its HTML page (type "text/html"). An HTML
    # page points forward at its twin with type MARKDOWN_TYPE. rel="alternate"
    # is the markdown-twins convention that answer engines read.
    def alternate_link_header(url, type: "text/html")
      %(<#{url}>; rel="alternate"; type="#{type}")
    end

    # One trailing newline, no doubled blank lines at the end of the document.
    def finish(lines)
      "#{lines.join("\n").rstrip}\n"
    end
    private_class_method :finish
  end
end
