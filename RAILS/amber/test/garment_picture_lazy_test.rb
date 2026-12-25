# frozen_string_literal: true

require "test_helper"

# The picture the app ships for a garment sits in a hidden mannequin stage and in
# the off-screen slides of four look tracks: fifty-three image tags, sixteen
# distinct files, 912 KB on a phone's first visit, none of it deferred. An
# in-view lazy image still loads at once; the rest waits until it is near.
class GarmentPictureLazyTest < ActionView::TestCase
  include ApplicationHelper

  Garment = Struct.new(:photo, :title)

  test "a shipped picture is deferred until it is near the screen" do
    html = garment_picture(Garment.new("wardrobe/black-ankle-boots.webp", "Boots"), alt: "Boots", class: "x")

    assert_includes html, 'loading="lazy"'
    assert_includes html, 'decoding="async"'
  end

  test "a caller above the fold can ask for it at once" do
    html = garment_picture(Garment.new("wardrobe/black-ankle-boots.webp", "Boots"), alt: "", loading: "eager")

    assert_includes html, 'loading="eager"'
    refute_includes html, 'loading="lazy"'
  end
end
