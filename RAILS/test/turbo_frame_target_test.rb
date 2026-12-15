# frozen_string_literal: true

# A link or form inside a <turbo-frame> loads into that frame, and Turbo writes
# "Content missing" where the list was when the page that answers has no frame
# of that name. Garments, posts, listings and comments were all lists in frames
# whose links opened pages without one. So a frame says where it sends its
# reader: target: "_top", unless it is named here as one whose links really do
# answer with the same frame.

require "minitest/autorun"

class TurboFrameTargetTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VIEWS = Dir[File.join(ROOT, "{__shared,amber,brgen,bsdports}/**/app/views/**/*.erb")].freeze

  IN_PLACE = {
    "messenger-pane" => "switching rooms swaps the pane and keeps the rail",
    "messenger_composer" => "editing a line swaps the composer alone",
    "nearby-chat-widget-frame" => "the widget is loaded into it",
    "store-payouts" => "paging the payouts leaves the listings in place",
    "demo-outfits" => "holds no link",
    "dom_id(@comment)" => "the edit form, answering the comment's own frame",
    "dom_id(@item, :stats)" => "holds no link",
    "dom_id(@event, :rsvp)" => "answering replaces the frame",
    "dom_id(user, :follow)" => "following replaces the frame",
    "post-vote-\#{@post.id}" => "a vote replaces the frame",
  }.freeze

  OPENING = /turbo_frame_tag[ (]+(dom_id\([^)]*\)|"(?:[^"\\]|\\.)*")(.*?)(?:\bdo\b|%>)|<turbo-frame\b(?:(?!id=).)*id="([^"]+)"([^>]*)>/m

  def test_every_frame_says_where_its_links_open
    silent = VIEWS.flat_map do |path|
      File.read(path).gsub(/<%#.*?%>/m, "").scan(OPENING).filter_map do |helper, options, id, attributes|
        name = (helper || id).delete('"')
        next if IN_PLACE.key?(name) || (options || attributes).match?(/target(?::|=)\s*"_top"/)

        "#{path.delete_prefix("#{ROOT}/")}: #{name}"
      end
    end

    assert_empty silent, "frames without target: \"_top\" — add it, or name the frame in IN_PLACE with the reason"
  end

  def test_the_exceptions_still_exist
    source = VIEWS.map { |path| File.read(path) }.join
    gone = IN_PLACE.keys.reject { |name| source.include?(name) }

    assert_empty gone
  end

  # Being asked to sign in answers any frame with a page that has none.
  def test_a_missing_frame_opens_the_page_that_answered
    script = File.read(File.join(ROOT, "__shared/frontend/hotwire.js"))

    assert_match(/turbo:frame-missing.*?preventDefault\(\).*?detail\.visit\(event\.detail\.response\.url\)/m, script)
  end
end
