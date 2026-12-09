# frozen_string_literal: true

require "test_helper"

class SharedSeoKitTest < ActionView::TestCase
  include Shared::SeoKit
  include SchemaHelper

  def test_archive_canonicals_keep_only_valid_unfiltered_pagination
    base = "https://example.test/posts"
    assert_equal base, seo_canonical_url("#{base}?page=1")
    assert_equal "#{base}?page=2", seo_canonical_url("#{base}?utm_source=feed&page=2#bottom")
    %w[page=0 page=-1 page=002 page=2&page=3 page=2&q=private page=2&neighborhood_id=1 page=9999999999].each do |query|
      assert_equal base, seo_canonical_url("#{base}?#{query}")
    end
    assert_equal base, seo_canonical_url("#{base}?token=secret#fragment")
  end

  def test_json_ld_script_escapes_html_sensitive_characters
    rendered = json_ld_script({ "name" => %q(</script><script>alert("x")</script>&) })

    assert_safe_json_ld(rendered)
  end

  def test_json_ld_for_uses_the_shared_safe_serializer
    rendered = json_ld_for(Object.new, type: :thing)

    assert_safe_json_ld(rendered)
  end

  private

  def build_schema(_resource, _explicit_type)
    { "name" => %q(</script><script>alert("x")</script>&) }
  end

  def assert_safe_json_ld(rendered)
    assert_includes rendered, 'type="application/ld+json"'
    assert_match(%r{\\u003c/script\\u003e}i, rendered)
    assert_includes rendered, "\\u0026"
    refute_includes rendered, "</script><script>"
  end
end
