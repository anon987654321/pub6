# frozen_string_literal: true

module Shared
  # The edit form of a record with several photos. Assigning a has_many_attached
  # replaces the whole set, and a multiple file field always posts an empty
  # value, so a plain update(photos: ...) deletes every photo when none is
  # chosen and all the old ones when one is. Here the set is the photos kept,
  # then the ones added, and it is written with the rest of the record: an edit
  # that does not validate removes nothing.
  module PhotoSet
    extend ActiveSupport::Concern

    # +attributes+ may hold photos and remove_photo_ids (attachment ids).
    def update_keeping_photos(attributes)
      attributes = attributes.to_h.with_indifferent_access
      added = Array(attributes.delete(:photos)).compact_blank
      removed = Array(attributes.delete(:remove_photo_ids)).map(&:to_i)
      assign_attributes(attributes)

      if added.any? || removed.any?
        kept = photos_attachments.includes(:blob).reject { |photo| removed.include?(photo.id) }
        self.photos = kept.map(&:blob) + added
      end
      save
    end
  end
end
