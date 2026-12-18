# frozen_string_literal: true

# Where a commercial unit may sit between posts.
#
# The cadence used to live in three places: Brgen's AFFILIATE_EVERY, amber's
# hard-coded second post, and amber's per-page modulo. They disagreed, and the
# amber feed restarted its rhythm on page two because it counted the page, not
# the feed. One planner keeps the answer in one place and makes the rules
# testable: first unit after the third post, then every third post, never
# trailing the last post unless another page follows.
module Shared
  module FeedSlots
    CADENCE = 3
    FIRST_AFTER = 3

    module_function

    # True when a unit may follow the post at +position+.
    #
    # +position+ is global across pagination. +last_position+ is the last post
    # on this page. A unit after that post is allowed only when +has_next_page+
    # is true, because the next page continues the feed; otherwise the unit
    # would read as the end of the feed.
    def affiliate_position?(position:, last_position:, has_next_page: false,
                            cadence: CADENCE, first_after: FIRST_AFTER)
      position = position.to_i
      last_position = last_position.to_i
      return false if position < first_after
      return false unless ((position - first_after) % cadence).zero?
      return true if has_next_page

      position < last_position
    end

    # The positions on one page, for a caller that wants the set rather than a
    # predicate per post.
    def affiliate_positions(first_position:, last_position:, has_next_page: false,
                            cadence: CADENCE, first_after: FIRST_AFTER)
      first = first_position.to_i
      last = last_position.to_i
      return [] if last < first

      (first..last).select do |position|
        affiliate_position?(
          position:, last_position:, has_next_page:, cadence:, first_after:
        )
      end
    end
  end
end
