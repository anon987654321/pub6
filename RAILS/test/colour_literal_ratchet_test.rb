# frozen_string_literal: true
#
# Law: ONE_OWNER — a colour has one name, and the names live in the tokens.

require "minitest/autorun"

# 209 hex literals sit in app stylesheets beside a token file that owns the
# palette. Retiring them all at once would be a rewrite with no way to see the
# difference, so this test is a ratchet: the count may fall, never rise. A new
# literal must be a token instead, and every retirement lowers the ceiling by
# editing the number below.
class ColourLiteralRatchetTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  CEILING = { "brgen" => 145, "amber" => 53, "bsdports" => 11 }.freeze
  LITERAL = /#[0-9a-fA-F]{3,8}\b/

  def count(app)
    files = Dir.glob(File.join(ROOT, app, "**/app/assets/stylesheets/**/*.scss")) +
            Dir.glob(File.join(ROOT, app, "app/assets/stylesheets/**/*.scss"))
    files.uniq.sum { |file| File.read(file).scan(LITERAL).size }
  end

  def test_no_app_adds_a_colour_literal
    CEILING.each do |app, ceiling|
      assert_operator count(app), :<=, ceiling,
        "#{app} has more hex literals than the ratchet allows; use a token, or lower the ceiling if you retired one"
    end
  end
end
