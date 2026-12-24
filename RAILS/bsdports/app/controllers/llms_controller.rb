# frozen_string_literal: true

# /llms.txt — a plain-text index of Bsdports' public surface for answer engines
# (https://llmstxt.org/). Each line stands alone so a model can quote it.
class LlmsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    base = request.base_url

    body = Shared::AgentSurface.llms_txt(
      title: "Bsdports",
      summary: "Search the OpenBSD ports tree for dependencies, security advisories, and maintainers.",
      sections: [
        {
          heading: "Search",
          links: [
            { title: "Search ports", url: "#{base}/ports",
              note: "full-text search over port names, comments, and maintainers" },
            { title: "Categories", url: "#{base}/categories",
              note: "the ports tree grouped by category" },
          ],
        },
        {
          heading: "Port pages",
          links: [
            { title: "Port pages", url: "#{base}/ports",
              note: "each names dependencies and advisories; add /markdown to a port path for a plain-text twin" },
          ],
        },
      ]
    )
    render plain: body, content_type: "text/plain; charset=utf-8"
  end
end
