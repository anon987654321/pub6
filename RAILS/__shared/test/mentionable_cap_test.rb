# frozen_string_literal: true

require "minitest/autorun"
require "active_support/concern"
require_relative "../app/models/concerns/shared/mentionable"

# Every mention writes a row and a notification inside the save, so the list a
# single post may name is bounded; the first handles win and the rest stay text.
class MentionableCapTest < Minitest::Test
  def test_a_post_names_at_most_the_cap
    handles = (1..(Shared::Mentionable::MAX_MENTIONS + 30)).map { |n| "user#{n}" }

    assert_equal handles.first(Shared::Mentionable::MAX_MENTIONS), Shared::Mentionable.cap(handles)
  end

  def test_a_short_list_is_untouched
    assert_equal %w[ada grace], Shared::Mentionable.cap(%w[ada grace])
    assert_equal [], Shared::Mentionable.cap([])
  end
end
