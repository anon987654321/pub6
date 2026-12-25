# frozen_string_literal: true

module Marketplace
  # Counts one listing view and logs its click event. The show action reads
  # the page; the POST-shaped counters live here so a GET never writes.
  # A crawler or hover prefetch is filtered at the boundary and never enqueues.
  class RecordListingViewJob < ApplicationJob
    queue_as :default

    def perform(listing_id, user_id, path)
      listing = Marketplace::Listing.find_by(id: listing_id)
      return unless listing

      listing.increment!(:views_count)
      listing.record_event!("click", user: user_id && User.find_by(id: user_id), metadata: { path: path })
    end
  end
end
