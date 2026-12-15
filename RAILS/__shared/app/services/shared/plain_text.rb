# frozen_string_literal: true

module Shared
  # What a reader reads in a piece of rich text, as ordinary unescaped text.
  #
  # strip_tags alone answers with HTML: "Mat & drikke" comes back as
  # "Mat &amp; drikke", and the view that prints it escapes it again, so the
  # reader saw "&amp;" in post titles and search engines saw it in descriptions.
  # It also runs paragraphs together, "Hei</p><p>der" becoming "Heider".
  module PlainText
    BREAK = %r{<br\s*/?>|</(?:p|div|li|h[1-6]|blockquote|pre|tr)>}i

    def self.from(html)
      spaced = html.to_s.gsub(BREAK) { |tag| " #{tag}" }
      CGI.unescapeHTML(ActionView::Base.full_sanitizer.sanitize(spaced).to_s).squish
    end
  end
end
