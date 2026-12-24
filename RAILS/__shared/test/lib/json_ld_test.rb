# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/shared/json_ld"

# A structured-data block that loses a required field still parses, so only a
# check like this one notices. These run on a bare Ruby, the same checks the
# page pipeline warns with.
class JsonLdTest < Minitest::Test
  def doc(type, **fields)
    { "@context" => "https://schema.org", "@type" => type }.merge(fields.transform_keys(&:to_s))
  end

  def test_a_complete_document_has_no_errors
    assert_empty Shared::JsonLd.errors(doc("SoftwareApplication", name: "git", operatingSystem: "OpenBSD"))
  end

  def test_a_missing_required_field_is_named
    errors = Shared::JsonLd.errors(doc("Product"))
    assert_equal ["Product is missing name"], errors
  end

  def test_a_missing_context_or_type_is_named
    assert_includes Shared::JsonLd.errors({ "@type" => "Product", "name" => "x" }), "missing @context"
    assert_includes Shared::JsonLd.errors({ "@context" => "https://schema.org" }), "missing @type"
  end

  def test_an_unknown_type_only_needs_context_and_type
    assert_empty Shared::JsonLd.errors(doc("Thing"))
  end

  def test_a_faq_needs_a_question_and_an_answer_text
    good = doc("FAQPage", mainEntity: [
      { "@type" => "Question", "name" => "What?", "acceptedAnswer" => { "@type" => "Answer", "text" => "That." } },
    ])
    assert_empty Shared::JsonLd.errors(good)

    bad = doc("FAQPage", mainEntity: [{ "@type" => "Question", "name" => "What?" }])
    assert_includes Shared::JsonLd.errors(bad), "question 0 has no acceptedAnswer"
  end

  def test_a_breadcrumb_needs_position_name_and_item
    bad = doc("BreadcrumbList", itemListElement: [{ "@type" => "ListItem", "name" => "Home" }])
    errors = Shared::JsonLd.errors(bad)
    assert_includes errors, "breadcrumb 0 has no position"
    assert_includes errors, "breadcrumb 0 has no item"
  end

  def test_graph_wraps_each_document_once_and_drops_repeated_context
    graph = Shared::JsonLd.graph(
      doc("Product", name: "coat"),
      doc("BreadcrumbList", itemListElement: [
        { "@type" => "ListItem", "position" => 1, "name" => "Home", "item" => "https://x/" },
      ])
    )

    assert_equal "https://schema.org", graph["@context"]
    assert_equal 2, graph["@graph"].size
    refute graph["@graph"].any? { |item| item.key?("@context") }
    assert_empty Shared::JsonLd.errors(graph), "a valid graph reports no errors"
  end

  def test_graph_reports_the_offending_item_by_index
    graph = Shared::JsonLd.graph(doc("Product", name: "ok"), doc("Product"))
    assert_equal ["@graph[1]: Product is missing name"], Shared::JsonLd.errors(graph)
  end

  def test_validate_bang_raises_with_the_reason
    error = assert_raises(Shared::JsonLd::InvalidDocument) { Shared::JsonLd.validate!(doc("Product")) }
    assert_includes error.message, "Product is missing name"
  end
end
