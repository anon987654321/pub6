# frozen_string_literal: true

# Build BIZ/fetat/fetat.html from BIZ/tools/fetat_proposal.md.
#
# The Norwegian proposal is the source of truth; this renderer lays it into
# the bob2 page shell (Source Serif 4 text, EB Garamond headings, black on
# white, 33rem measure, folio in the foot) and the PDF is printed from the
# html, so the pair cannot drift. The masthead mark on page one is
# fetat_image.jpg -> fetat_trace.rb -> fetat.svg.
#
# Copy laws (NO_SPACED_EM_DASH, QUOTES_BY_LOCALE, PARENTHETICAL_DASH,
# NUMBER_UNIT_UNBROKEN, TABULAR_NUMERALS, BRINGHURST_measure, PRINT_PAGE_CANON,
# PRINT_FOLIO_PRESENCE, WIDOW_ORPHAN_BLOCKED) are owned by laws.yml; this
# build renders copy and does not restate them.

require "cgi"

ROOT = File.expand_path("../..", __dir__) # the checkout that holds BIZ/
SRC = File.join(ROOT, "BIZ/tools")
OUT = File.join(ROOT, "BIZ/fetat/fetat.html")
MARK = File.read(File.join(ROOT, "BIZ/fetat/fetat.svg")).sub(/\A<\?xml.*?\?>\n/, "")

def inline(text)
  html = CGI.escapeHTML(text)
  html.gsub!(/`([^`]+)`/) { "<code>#{$1}</code>" }
  html.gsub!(/\*\*([^*]+)\*\*/) { "<strong>#{$1}</strong>" }
  html.gsub!(%r{(?<!\w)\*([^*\n]+)\*(?!\w)}) { "<em>#{$1}</em>" }
  # A count stays one word with its unit and sets in tabular figures.
  html.gsub!(/(\d+)\s+(timer|år)\b/) { %(<span class="count">#{$1}</span>&nbsp;#{$2}) }
  html.gsub!(/\[([^\]]+)\]\(([^)\s]+)\)/) do
    label, href = $1, $2
    href.start_with?("http") ? %(<a href="#{CGI.escapeHTML(href)}">#{label}</a>) : label
  end
  html
end

# Block markdown to html, one linear pass: headings, lists, tables, rules,
# paragraphs. A list item lives on one line, so any new block level closes
# the open list; a blank line ends a table's body but keeps a list open.
out = +""
list = nil
table = nil
headings = []

close_blocks = lambda do
  if list
    out << "</#{list.start_with?('ol') ? 'ol' : 'ul'}>\n"
    list = nil
  end
  if table
    out << "</tbody></table>\n"
    table = nil
  end
end

File.readlines(File.join(SRC, "fetat_proposal.md")).each do |raw|
  line = raw.chomp

  if (m = line.match(/\A(\#{1,6})\s+(.*?)\s*\z/))
    close_blocks.call
    level = m[1].length
    body = m[2].sub(/\s+#+\s*\z/, "").strip
    next if body.empty? || level == 1 # the page owns the document title

    anchor = "h#{headings.length + 1}"
    headings << [level, inline(body), anchor]
    out << %(<h#{level} id="#{anchor}">#{inline(body)}</h#{level}>\n)
  elsif line.match?(/\A\s*\z/)
    next unless table

    out << "</tbody></table>\n"
    table = nil
  elsif (m = line.match(/\A\s*\|(.+)\|\s*\z/))
    close_blocks.call
    row = m[1].split("|").map(&:strip)
    next if row.all? { |cell| cell.match?(/\A:?-{2,}:?\z/) }

    if table
      out << "<tr>" << row.map { |cell| "<td>#{inline(cell)}</td>" }.join << "</tr>\n"
    else
      table = :head
      out << "<table><thead><tr>" << row.map { |cell| "<th>#{inline(cell)}</th>" }.join << "</tr></thead>\n<tbody>\n"
    end
  elsif (m = line.match(/\A(\s*)([-*]|\d+\.)\s+(.*)\z/))
    depth = m[1].length >= 2 ? 2 : 1
    tag = m[2].match?(/\d/) ? "ol" : "ul"
    if list != "#{tag}#{depth}"
      close_blocks.call
      out << "<#{tag}>\n"
      list = "#{tag}#{depth}"
    end
    out << "<li>#{inline(m[3])}</li>\n"
  elsif line.match?(/\A---+\s*\z/)
    close_blocks.call
    out << "<hr>\n"
  else
    close_blocks.call
    out << "<p>#{inline(line.strip)}</p>\n"
  end
end
close_blocks.call

nav = headings.select { |level, _| level <= 3 }.map do |level, heading, anchor|
  plain = heading.gsub(/<[^>]+>/, "")
  "  #{'  ' * (level - 1)}<p class=\"lv#{level}\"><a href=\"##{anchor}\">#{plain}</a></p>"
end.join("\n")

html = <<~HTML
  <!DOCTYPE html>
  <html lang="nb">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <meta name="description" content="FETAT / Familieetaten – arbeidsmesterdokument">
      <title>FETAT – forretningsplanen for Familieetaten</title>
      <link rel="preconnect" href="https://fonts.googleapis.com">
      <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
      <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=EB+Garamond:ital,wght@0,400..800;1,400..800&family=Source+Serif+4:ital,opsz,wght@0,8..60,200..900;1,8..60,200..900&family=Source+Sans+3:ital,wght@0,200..900;1,200..900&display=swap">
      <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        :root {
          --color-text: #000; --color-muted: #777; --color-link: #005f73; --color-link-bold: #003087;
          --color-print-muted: #aaa; --color-border: #ddd; --color-icon: #000;
          --color-background: #fff; --color-footer-text: #888;
          --font-size-base: 1rem; --font-size-small: 0.9rem; --font-size-xsmall: 0.75rem;
          --font-size-h1: 3.6rem; --font-size-h2: 1.8rem;
          --line-height-normal: 1.5; --line-height-heading: 1.2; --line-height-subheading: 1.4;
          --space-xs: 0.75rem; --space-s: 0.75rem; --space-m: 0.75rem; --space-l: 1.5rem;
          --space-xl: 3rem; --space-xxl: 4.5rem; --space-list-item: 0;
          --width-content: 33rem; --width-indent: 16.2px; --layout-margin: auto;
          --font-text: "Source Serif 4", serif; --font-heading: "EB Garamond", serif;
          --underline-thickness: 1.5px; --underline-offset: 2px;
        }
        html { font-size: 16px; }
        body {
          font: 400 var(--font-size-base)/var(--line-height-normal) var(--font-text);
          color: var(--color-text); background: var(--color-background);
          width: 90%; max-width: var(--width-content); margin: var(--layout-margin);
          text-rendering: optimizeLegibility; letter-spacing: -0.01em;
        }
        main { padding-inline: var(--space-m); }
        article { margin-bottom: var(--space-xxl); hanging-punctuation: first last; }
        /* The cover is the page, not a column: full-bleed, pulled out of the
           33rem measure by negative margins so the hands fill page one. */
        .cover {
          min-height: 94vh; width: min(100vw, 200%);
          margin-inline: calc((100% - min(100vw, 200%)) / 2);
          display: flex; flex-direction: column; padding: 0; overflow: hidden;
          break-after: page; page-break-after: always;
        }
        .cover svg { width: min(112%, 126vh); height: auto; margin: auto -6%; }
        .cover .mark {
          font: 600 1rem/1.1 "Source Sans 3", sans-serif;
          letter-spacing: 0.42em; text-indent: 0.42em; text-align: center; margin: var(--space-m) 0;
        }
        header { margin: 0 auto; }
        /* The cover mark already says FETAT; the semantic h1 stays for the
           document's structure but visually the wordmark stands alone. */
        .vh { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
        header h1 {
          font: 600 var(--font-size-h1)/var(--line-height-heading) var(--font-heading);
          color: var(--color-text); margin: var(--space-l) auto; text-align: center;
          letter-spacing: -0.015em; text-wrap: balance;
        }
        h2 {
          font: 600 var(--font-size-h2)/var(--line-height-subheading) var(--font-heading);
          margin: var(--space-xl) 0; letter-spacing: -0.01em; text-wrap: balance;
        }
        h3 { font: 600 1.3rem/1.3 var(--font-heading); margin: var(--space-l) 0 var(--space-s); text-wrap: balance; }
        h4 { font: 400 1.05rem/1.3 var(--font-heading); margin: var(--space-m) 0 var(--space-xs); }
        p { margin-bottom: var(--space-l); orphans: 2; widows: 2; }
        strong { font-weight: 600; }
        .count { font-variant-numeric: tabular-nums; }
        .metahead { margin: 0 auto var(--space-l); text-align: center; }
        .metahead p { margin: 0 0 var(--space-s); color: var(--color-muted); }
        .metahead .status { font-style: italic; }
        .metahead .date { font-style: italic; font-feature-settings: "onum" 1; }
        a {
          color: var(--color-link); text-decoration: underline;
          text-decoration-thickness: var(--underline-thickness); text-underline-offset: var(--underline-offset);
        }
        a:focus { outline: 2px solid var(--color-link); outline-offset: 2px; }
        code { font-family: ui-monospace, Menlo, monospace; font-size: 0.88em; }
        table {
          width: 100%; border-collapse: collapse; margin: var(--space-l) 0;
          font-size: 0.9em; font-variant-numeric: tabular-nums lining-nums;
        }
        th, td {
          padding: 0.3rem 0.6rem 0.3rem 0; border-bottom: 1px solid var(--color-border);
          text-align: left; vertical-align: baseline;
        }
        thead th { border-top: 2px solid var(--color-text); border-bottom: 1px solid var(--color-text); font-weight: 600; }
        ul, ol { margin: 0 0 var(--space-l); padding-left: var(--space-xl); }
        li { margin-bottom: var(--space-list-item); }
        .toc {
          font-size: var(--font-size-small); line-height: 1.6;
          margin: 0 auto var(--space-xxl); padding: var(--space-m) 0;
          break-after: page; page-break-after: always;
        }
        .toc .lv1 { font-family: var(--font-heading); font-weight: 600; margin: var(--space-s) 0 2px; }
        .toc .lv2 { margin: 0 0 1px var(--space-m); color: var(--color-muted); }
        .toc .lv3 { margin: 0 0 1px calc(var(--space-m) * 2); color: var(--color-muted); font-size: var(--font-size-xsmall); }
        .toc p { margin: 0; }
        .toc a { color: inherit; text-decoration: none; }
        .toc h2 { font: 600 1.4rem/1.3 var(--font-heading); margin: 0 0 var(--space-s); }
        footer {
          font-size: var(--font-size-xsmall); color: var(--color-footer-text);
          margin-top: var(--space-xl); padding: var(--space-m) 0;
        }
        footer p { margin: 0; }
        footer a strong { color: var(--color-link-bold); }
        @media (max-width: 768px) {
          :root { --font-size-h1: 2.1rem; --font-size-h2: 1.35rem; }
        }
        @media print {
          /* The printed document is the Chrome render, paged: the screen
             tokens, measure and cover stand as rendered, and @page adds the
             hefte size, the folio and break hygiene. A margin box inherits
             nothing from the body, so the folio names its own face and size. */
          @page {
            size: 156mm 234mm;
            margin: 6mm 0 12mm;
            @bottom-center {
              content: counter(page);
              font-family: "Source Serif 4", serif;
              font-size: var(--font-size-xsmall);
              color: var(--color-footer-text);
            }
          }
          @page :first { margin-top: 0; }
          /* Zero head margin makes the cover the page; body keeps its auto
             margins, because the full bleed is built from the centred column
             and a flush-left body slides the hands off the left edge. */
          .cover { min-height: 221mm; }
          h2, h3, h4 { break-after: avoid; }
          table, li { break-inside: avoid; }
          h1, .metahead { page-break-inside: avoid; }
          a[target="_blank"]::after, a[href^="mailto:"]::after { content: none; }
          a:focus { outline: none; }
        }
      </style>
    </head>
    <body>
      <main>
        <section>
          <article>
            <section class="cover">
              #{MARK}
              <p class="mark">FETAT</p>
            </section>
            <header>
              <h1 class="vh">FETAT</h1>
              <div class="metahead">
                <p class="status">Arbeidsmesterdokument; grunnlag for regjeringsbehandling og etablering av det statlige organet.</p>
                <p class="date"><time datetime="2026-10-29">29. oktober 2026</time></p>
              </div>
            </header>
            <nav class="toc" aria-label="Innhold">
              <h2>Innhold</h2>
              #{nav}
            </nav>
            #{out}
            <footer>
              <p>Satt i Source Serif 4 (brødtekst) og EB Garamond (titler). Mål 66 tegn, linjeavstand 1,5, titler i setningscase uten versaler – etter Robert Bringhurst, The Elements of Typographic Style.</p>
              <p>Kilde: fetat_proposal.md. November 2026.</p>
              <p>Forfattet etter Innovasjon Norges vurderingskriterier. November 2026.</p>
              <p>Merke: sporene av to hender, sporet på fotografiets sentrallinje i én jevn strek; F E T A T i små, spredte versaler i Source Sans 3.</p>
              <p><a href="https://fetat.no" target="_blank" aria-label="Besøk Fetat"><strong>www.fetat.no</strong></a> – Rettferdighet for Ola &amp; Kari, med Norges beste AI.</p>
              <p>Opphavsrett © 2026 Fetat, Kanalveien 10, NO-5068 Bergen.</p>
            </footer>
          </article>
        </section>
      </main>
    </body>
  </html>
HTML

File.write(OUT, html)
puts "wrote #{OUT} (#{File.size(OUT)} bytes)"
