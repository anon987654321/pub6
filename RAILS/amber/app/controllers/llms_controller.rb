# frozen_string_literal: true

# /llms.txt — a plain-text index of Amber's public surface for answer engines
# (https://llmstxt.org/). Amber's wardrobes are private, so only the demo and the
# public feed are named here.
class LlmsController < ApplicationController
  allow_unauthenticated_access only: :show

  SUMMARY = "Amber is a private wardrobe companion that tracks cost per wear, " \
            "capsule building, and the KonMari declutter loop. Wardrobes are private."

  def show
    body = Shared::AgentSurface.llms_txt(title: "Amber", summary: SUMMARY, sections: sections(request.base_url))
    render plain: body, content_type: "text/plain; charset=utf-8"
  end

  private

  def sections(base)
    [
      { heading: "Try it",
        links: [
          { title: "Demo wardrobe", url: "#{base}/demo", note: "a seeded wardrobe; no account required" },
          { title: "Public feed", url: "#{base}/posts", note: "posts the creators chose to publish" },
        ] },
      { heading: "What Amber explains",
        links: [
          { title: "Cost per wear", url: "#{base}/demo", note: "purchase price divided by the number of wears" },
          { title: "Capsule building", url: "#{base}/demo", note: "find gaps before you shop" },
          { title: "KonMari declutter loop", url: "#{base}/demo", note: "keep what sparks joy, flag duplicates" },
        ] },
    ]
  end
end
