# frozen_string_literal: true

module Shared
  # Cross-app SEO, affiliate, and permission-marketing helpers.
  module SeoKit
    # Kept as the last-resort literal only. The disclosure is the one line on
    # every page of all three apps that a regulator and TradeDoubler's publisher
    # team both read, and it was rendering in English over an nb footer.
    DEFAULT_DISCLOSURE = "Some links are affiliate links. We may earn a commission at no extra cost to you."

    def meta_description_for(resource, fallback: nil)
      text = resource.try(:meta_description) ||
             resource.try(:description) ||
             resource.try(:content) ||
             resource.try(:body) ||
             resource.try(:bio)
      Shared::PlainText.call(text).truncate(160).presence || fallback
    end

    # "Page — Site" for the title element, or the site alone on a page named
    # after it. content_for answers with escaped text, and joining it into a
    # string had every tab on a page with an "&" read "&amp;".
    def document_title(site_name)
      safe_join([ content_for(:title).presence, ERB::Util.html_escape(site_name) ].compact.uniq, " – ")
    end

    # The one canonical: rel=canonical, og:url and the last breadcrumb all read
    # it, so the three cannot name different URLs for one page.
    def seo_canonical_url(url = nil)
      return content_for(:canonical_url) if url.nil? && content_for?(:canonical_url)

      url ||= request.original_url
      base, query = url.to_s.split("#", 2).first.to_s.split("?", 2)
      return base if query.blank?

      # Distinct archive pages need distinct canonicals. Never propagate
      # arbitrary search, account or tracking parameters into public metadata.
      pairs = URI.decode_www_form(query)
      pages = pairs.select { |key, _| key == "page" }
      return base unless pages.one? && pages.first.last.match?(/\A[1-9][0-9]{0,8}\z/)
      return base unless pairs.all? { |key, _| key == "page" || key.match?(/\Autm_[a-z0-9_]+\z/i) || %w[gclid fbclid msclkid].include?(key) }

      page = pages.first.last.to_i
      page > 1 ? "#{base}?page=#{page}" : base
    rescue ArgumentError
      base
    end

    def affiliate_disclosure_text
      I18n.t("legal.affiliate_disclosure", default: DEFAULT_DISCLOSURE)
    end

    # Publisher verification (TradeDoubler support thread, 2026-08-07). Their
    # local publisher team proves site ownership by loading a page that clearly
    # displays the account's Site ID, and asks for a visible contact email and a
    # reachable cookie policy on the same site. All three have to be on a page a
    # stranger can load without signing in, which is why they render in the site
    # legal footer rather than on an account or admin surface.
    #
    # Deliberately NOT gated on TRADEDOUBLER_TOKEN like the partner list below:
    # the token is issued *after* approval, and this is what gets you approved.
    # Gating it on the token would have hidden it for exactly as long as it was
    # needed.
    def tradedoubler_site_id
      id = SiteVerification.token_for(request.host, "tradedoubler")
      id if id&.match?(/\A[0-9]+\z/)
    end

    # No default. An invented address on a verification page is worse than none:
    # the reviewer mails it, it bounces, and the application fails for a reason
    # nobody can see from here.
    def site_contact_email
      ENV["SITE_CONTACT_EMAIL"].presence
    end

    def organization_json_ld(site_name:, url:, logo: nil, area_served: nil)
      {
        "@context" => "https://schema.org",
        "@type" => "Organization",
        "name" => site_name,
        "url" => url,
        "logo" => logo,
        "areaServed" => area_served,
      }.compact
    end

    def website_json_ld(site_name:, url:, description: nil, search: true, area_served: nil)
      {
        "@context" => "https://schema.org",
        "@type" => "WebSite",
        "name" => site_name,
        "url" => url,
        "description" => description,
        "areaServed" => area_served,
        # compact drops this when search is false, the same way it drops a nil
        # description — no need for a second shape. A root_url ends in a slash,
        # so the path joins without doubling it.
        "potentialAction" => ({
          "@type" => "SearchAction",
          "target" => "#{url.to_s.chomp("/")}/search?q={search_term_string}",
          "query-input" => "required name=search_term_string",
        } if search),
      }.compact
    end

    def breadcrumb_json_ld(items)
      {
        "@context" => "https://schema.org",
        "@type" => "BreadcrumbList",
        "itemListElement" => items.each_with_index.map { |(name, item_url), index|
          {
            "@type" => "ListItem",
            "position" => index + 1,
            "name" => name,
            "item" => item_url,
          }
        },
      }
    end

    def json_ld_script(data)
      return "" if data.blank?

      # A document that parses but loses a required field is invisible in the
      # page. Warn here; the tests assert with Shared::JsonLd directly.
      if defined?(Rails) && Rails.logger
        problems = Shared::JsonLd.errors(data)
        Rails.logger.warn("[seo] incomplete JSON-LD: #{problems.join('; ')}") if problems.any?
      end

      # JSON is not HTML-safe: a value containing </script> can terminate this element.
      # Escape HTML-significant characters after serialization, then mark only that
      # escaped JSON as safe so Rails does not turn the JSON into HTML entities.
      tag.script(raw(ERB::Util.json_escape(data.to_json)), type: "application/ld+json", data: { turbo_permanent: true })
    end

    # One script for several documents. A consumer reads @graph in one block
    # instead of merging separate scripts from the same page.
    def json_ld_graph_script(*documents)
      json_ld_script(Shared::JsonLd.graph(*documents))
    end

    def robots_meta(index: true, follow: true)
      tag.meta(name: "robots", content: "#{index ? "index" : "noindex"}, #{follow ? "follow" : "nofollow"}")
    end

    # <link rel="alternate" hreflang> pairs for a page that exists in more than
    # one locale. urls is { "nb" => "https://brgen.no/", "en" => "..." }; an
    # x-default points at the first unless one is given. Absolute URLs only: a
    # relative hreflang resolves against the page and names the wrong resource.
    def hreflang_links(urls, x_default: nil)
      urls = urls.compact
      return "".html_safe if urls.empty?

      links = urls.map { |locale, href| tag.link(rel: "alternate", hreflang: locale, href: href) }
      default = x_default || urls.values.first
      links << tag.link(rel: "alternate", hreflang: "x-default", href: default) if default.present?
      safe_join(links, "\n")
    end

    # The same page in each supported locale, as an { locale => url } map for
    # hreflang_links. LocalizedRequest reads ?locale= and remembers the choice,
    # so the param is the locale switch every app already honours.
    def locale_alternates(url, locales: %w[nb en])
      base = url.to_s
      separator = base.include?("?") ? "&" : "?"
      locales.index_with { |locale| "#{base}#{separator}locale=#{locale}" }
    end
  end
end
