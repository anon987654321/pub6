# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/web"

# One palette, two faces. The web face draws brgen's colours by inlining the
# engine's token block ahead of its own rules; it keeps no second palette.
class TestWebFaceTokens < Minitest::Test
  FACE = File.join(Master::Web::FACE_ROOT, "index.html")

  def test_the_token_block_is_the_engines
    block = Master::Web.tokens_block

    assert_match(/\A:root\s*\{/, block)
    assert_includes block, "--bg:"
    assert_includes block, "--tap-min:"
  end

  def test_the_face_keeps_no_palette_of_its_own
    html = File.read(FACE, encoding: "UTF-8")

    %w[#080808 #dedede #a8a8a8 #bcbcbc #969696 #777 #444 #d2d2d2].each do |colour|
      refute_includes html, colour, "the face still paints #{colour} beside the token file"
    end
    assert_includes html, "background: var(--bg)"
    assert_includes html, "color: var(--text)"
  end

  def test_the_served_page_carries_the_tokens_before_its_rules
    source = File.read(FACE, encoding: "UTF-8").sub("<style>", "<style>\n#{Master::Web.tokens_block}")

    assert_operator source.index("--bg:"), :<, source.index(":root { color-scheme: dark;"),
                    "the face's rules read variables declared after them"
  end

  def test_a_token_file_without_a_root_block_is_an_error
    Dir.mktmpdir do |dir|
      path = File.join(dir, "tokens.css")
      File.write(path, "body { color: red; }\n")

      error = assert_raises(ArgumentError) { Master::Web.tokens_block(path) }
      assert_includes error.message, ":root"
    end
  end
end
