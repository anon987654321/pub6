# frozen_string_literal: true

# The look a photo is sent with. It is a choice in the form rather than
# something the record keeps: PostproJob applies it once the record is saved.
module PhotoLook
  extend ActiveSupport::Concern

  included { attr_accessor :preset }

  # "none" is a choice too, and leaves the photo as it is.
  def apply_look_to(attachment_name)
    return unless Shared::PostproProcessor::VALID_PRESETS.include?(preset)
    return unless public_send(attachment_name).attached?

    # Before the job, which writes its own answer over this one.
    mark_photo_status!("pending") if respond_to?(:mark_photo_status!)
    PostproJob.perform_later(to_gid.to_s, preset, attachment_name.to_s)
  end
end
