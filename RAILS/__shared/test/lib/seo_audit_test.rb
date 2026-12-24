# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/shared/seo_audit"

# The inspectors read a body string, so these tests pin the rules with fixtures.
# The fetch path is not exercised: the audit runs against a live host in CI.
class SeoAuditTest < Minitest::Test
  def test_robots_needs_a_sitemap_line_and_named_ai_agents
    body = "User-agent: OAI-SearchBot\nAllow: /\nUser-agent: GPTBot\nDisallow: /\nSitemap: https://x/sitemap.xml\n"
    findings = Shared::SeoAudit.robots_findings(body, status: 200)

    assert findings.all?(&:ok), findings.map(&:to_s)
  end

  def test_robots_without_ai_rules_fails_the_policy_check
    findings = Shared::SeoAudit.robots_findings("User-agent: *\nDisallow:\n", status: 200)
    failed = findings.reject(&:ok).map(&:name)

    assert_includes failed, "robots.txt Sitemap"
    assert_includes failed, "robots.txt AI policy"
  end

  def test_sitemap_counts_loc_entries
    body = %(<?xml version="1.0"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">) +
           %(<url><loc>https://x/</loc></url></urlset>)
    findings = Shared::SeoAudit.sitemap_findings(body)

    assert findings.all?(&:ok), findings.map(&:to_s)
    assert_includes findings.map(&:detail), "1 <loc> entries"
  end

  def test_a_malformed_sitemap_fails_cleanly
    findings = Shared::SeoAudit.sitemap_findings("<urlset><url>")

    assert_equal 1, findings.size
    refute findings.first.ok
  end

  def test_llms_needs_a_title_and_a_url
    assert Shared::SeoAudit.llms_findings("# Site\n\n- [x](https://x/)\n").all?(&:ok)
    refute Shared::SeoAudit.llms_findings("no title\n").any?(&:ok)
  end

  def test_html_needs_canonical_description_and_parsable_json_ld
    body = <<~HTML
      <link rel="canonical" href="https://x/">
      <meta name="description" content="x">
      <script type="application/ld+json">{"@context":"https://schema.org","@type":"WebSite"}</script>
    HTML
    findings = Shared::SeoAudit.html_findings(body)

    assert findings.all?(&:ok), findings.map(&:to_s)
  end

  def test_html_with_broken_json_ld_fails
    body = <<~HTML
      <link rel="canonical" href="https://x/">
      <meta name="description" content="x">
      <script type="application/ld+json">{not json}</script>
    HTML
    findings = Shared::SeoAudit.html_findings(body)

    failed = findings.reject(&:ok).map(&:name)
    assert_includes failed, "head JSON-LD"
  end

  def test_html_without_a_json_ld_block_fails
    findings = Shared::SeoAudit.html_findings(%(<link rel="canonical" href="/">))
    refute findings.find { |finding| finding.name == "head JSON-LD" }.ok
  end
end
