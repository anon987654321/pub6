# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/shared/agent_surface"

# The agent surface is served as text/plain and text/markdown, so its shape is
# a contract with crawlers, not a rendered view. These tests pin the shape and
# the escape-free plain-text promise, without Rails.
class AgentSurfaceTest < Minitest::Test
  def test_llms_txt_lists_each_section_and_link
    body = Shared::AgentSurface.llms_txt(
      title: "Bsdports",
      summary: "Search the OpenBSD ports tree.",
      sections: [
        { heading: "Search", links: [{ title: "Search ports", url: "https://bsdports.org/ports" }] },
        {
          heading: "Example ports",
          links: [{ title: "git", url: "https://bsdports.org/ports/git", note: "dependencies and advisories" }],
        },
      ]
    )

    assert body.start_with?("# Bsdports\n\n> Search the OpenBSD ports tree.\n")
    assert_includes body, "## Search\n- [Search ports](https://bsdports.org/ports)\n"
    assert_includes body, "- [git](https://bsdports.org/ports/git): dependencies and advisories\n"
    assert body.end_with?("\n")
    refute body.end_with?("\n\n"), "no doubled trailing blank line"
  end

  def test_a_link_note_is_optional
    body = Shared::AgentSurface.llms_txt(
      title: "Amber",
      summary: "A private wardrobe companion.",
      sections: [{ heading: "Try it", links: [{ title: "Demo", url: "https://amber.nu/demo" }] }]
    )

    assert_includes body, "- [Demo](https://amber.nu/demo)\n"
    refute_includes body, "- [Demo](https://amber.nu/demo):"
  end

  def test_markdown_twin_keeps_paragraphs_and_sections
    body = Shared::AgentSurface.markdown_twin(
      title: "git — OpenBSD port",
      paragraphs: ["Distributed version control."],
      sections: [
        { heading: "What depends on git?", paragraphs: ["No ports currently depend on git."] },
      ]
    )

    assert body.start_with?("# git — OpenBSD port\n\nDistributed version control.\n")
    assert_includes body, "## What depends on git?\nNo ports currently depend on git.\n"
    refute body.end_with?("\n\n")
  end

  def test_a_twin_with_no_sections_still_reads_as_a_document
    body = Shared::AgentSurface.markdown_twin(title: "Empty", paragraphs: [])

    assert_equal "# Empty\n", body
  end

  def test_alternate_link_header_names_the_other_representation
    assert_equal %(<https://bsdports.org/ports/git>; rel="alternate"; type="text/html"),
                 Shared::AgentSurface.alternate_link_header("https://bsdports.org/ports/git")
    assert_equal %(<https://bsdports.org/ports/git/markdown>; rel="alternate"; type="#{Shared::AgentSurface::MARKDOWN_TYPE}"),
                 Shared::AgentSurface.alternate_link_header(
                   "https://bsdports.org/ports/git/markdown", type: Shared::AgentSurface::MARKDOWN_TYPE
                 )
  end
end
