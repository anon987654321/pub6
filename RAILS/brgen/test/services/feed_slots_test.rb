# frozen_string_literal: true

require "test_helper"

class FeedSlotsTest < ActiveSupport::TestCase
  test "the first unit follows the third post and repeats every third" do
    assert_equal [ 3, 6, 9, 12 ],
                 Shared::FeedSlots.affiliate_positions(first_position: 1, last_position: 14)
  end

  test "never trails the last post when no page follows" do
    refute Shared::FeedSlots.affiliate_position?(position: 9, last_position: 9)
    assert Shared::FeedSlots.affiliate_position?(position: 9, last_position: 9, has_next_page: true)
  end

  test "counts global positions across pagination" do
    positions = Shared::FeedSlots.affiliate_positions(
      first_position: 26, last_position: 50, has_next_page: true
    )

    assert_equal [ 27, 30, 33 ], positions.first(3)
  end

  test "a page with no post has no unit" do
    assert_empty Shared::FeedSlots.affiliate_positions(first_position: 26, last_position: 25)
  end
end
