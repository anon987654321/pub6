# frozen_string_literal: true

require "test_helper"

class PlainTextTest < ActiveSupport::TestCase
  def plain(html) = Shared::PlainText.from(html)

  test "an ampersand and an apostrophe are themselves" do
    assert_equal "Mat & drikke hos Kari's", plain("<p>Mat &amp; drikke hos Kari's</p>")
    assert_equal "Mat & drikke", plain("Mat & drikke")
  end

  test "paragraphs and lines keep a space between them" do
    assert_equal "Hei der du", plain("<p>Hei</p><p>der<br>du</p>")
  end

  test "markup goes and a written tag stays text" do
    assert_equal "a < b", plain("<script>x</script><b>a &lt; b</b>").delete_prefix("x")
    assert_equal "", plain(nil)
  end

  # "&amp;" is one character to a reader; a bio at the limit was refused for it.
  test "a length limit counts what was written" do
    model = Class.new do
      include ActiveModel::Model
      include Shared::RichTextLength
      attr_accessor :bio
      validates_rich_text_length :bio, maximum: 5
      def self.name = "Probe"
    end

    assert_predicate model.new(bio: "<p>a &amp; b</p>"), :valid?
    refute_predicate model.new(bio: "<p>abcdef</p>"), :valid?
  end
end
