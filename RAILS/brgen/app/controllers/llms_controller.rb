# frozen_string_literal: true

# /llms.txt — a plain-text index of this city host for answer engines
# (https://llmstxt.org/). The Host header already told ApplicationController
# which city this is (set_domain_context), so the index names that city and its
# public feed, not the whole network.
class LlmsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    body = Shared::AgentSurface.llms_txt(
      title: "Brgen #{Current.city_name}",
      summary: "The local network for #{Current.city_name}: a city feed, communities, and search " \
               "over public posts. Accounts and private conversations are not indexed.",
      sections: llms_sections,
    )
    render plain: body, content_type: "text/plain; charset=utf-8"
  end

  private

  def llms_sections
    base = request.base_url
    city = Current.city_name

    [
      {
        heading: "City",
        links: [
          { title: "#{city} feed", url: "#{base}/",
            note: "public posts from the city" },
          { title: "Search", url: "#{base}/search",
            note: "search public posts, communities and people" },
        ],
      },
      {
        heading: "For crawlers",
        links: [
          { title: "Sitemap", url: "#{base}/sitemap.xml",
            note: "the public pages this host lists" },
        ],
      },
    ]
  end
end
