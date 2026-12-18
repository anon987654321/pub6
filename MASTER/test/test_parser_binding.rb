# frozen_string_literal: true

require_relative "helper"

class TestParserBinding < Minitest::Test
  def test_css_translation_works_on_this_host
    skip "optional local HTML5 parser unavailable" unless parser_available?

    refute Master::ParserBinding.broken?, Master::ParserBinding.reason
  end

  def test_the_reason_names_both_libxml2_builds
    skip "optional local HTML5 parser unavailable" unless parser_available?

    reason = Master::ParserBinding.reason
    assert_includes reason, Nokogiri::VERSION_INFO.dig("libxml", "loaded")
    assert_includes reason, Nokogiri::VERSION_INFO.dig("libxml", "compiled")
  end

  def parser_available?
    require "nokogiri"
    true
  rescue LoadError
    false
  end
end
