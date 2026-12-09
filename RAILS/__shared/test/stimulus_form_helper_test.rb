# frozen_string_literal: true

require "test_helper"

class SharedStimulusFormHelperTest < ActionView::TestCase
  include Shared::StimulusFormHelper

  # The stylesheet clamps .read_more_content to var(--read-more-line-clamp, 3),
  # and the read-more controller expands by setting that property on the
  # content and collapses by removing it. On the wrapper, the caller's count is
  # what the content inherits again after a collapse.
  def test_read_more_clamps_to_the_callers_line_count
    wrapper = Nokogiri::HTML5.fragment(read_more("one\n\ntwo", lines: 6)).at_css("[data-controller=read-more]")

    assert_equal "--read-more-line-clamp: 6", wrapper["style"]
    refute wrapper.at_css(".read_more_content")["style"], "the controller owns the content's own property"
  end

  def test_read_more_sanitizes_what_a_user_typed
    html = read_more("<script>alert(1)</script><b>bold</b>")

    refute_includes html, "<script>"
    assert_includes html, "<b>bold</b>"
  end

  def test_read_more_renders_nothing_for_blank_text
    assert_equal "", read_more(" ")
  end
end
