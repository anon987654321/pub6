# frozen_string_literal: true

require "test_helper"
require "base64"

# The camera was built for the item form and never reached the front page,
# where people post. The composer now offers the same picker and the same
# burst camera, and a post keeps the photos it was given. A guest posts
# anonymously and without photos: a stranger's upload has no owner to purge.
class PostPhotosTest < ActionDispatch::IntegrationTest
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")

  def member
    @member ||= User.strict_loading(false).create!(email_address: "camera-post@example.test", password: "password",
                                                  email_verified_at: Time.current)
  end

  def sign_in_member
    post session_path, params: { email_address: member.email_address, password: "password" }
  end

  def photo
    Rack::Test::UploadedFile.new(StringIO.new(PNG), "image/png", original_filename: "shot.png")
  end

  def test_the_front_page_composer_carries_the_camera_for_a_member
    sign_in_member
    get root_url

    assert_response :success
    assert_select "form.amber_compose_box input[type=file][name='post[photos][]'][accept='image/*']"
    assert_select "form.amber_compose_box button.media_picker_camera[data-action='click->camera-burst#open'] svg"
    assert_select "form.amber_compose_box dialog.camera_burst"
    assert_select "form.amber_compose_box[enctype='multipart/form-data']"
  end

  def test_the_front_page_composer_offers_a_guest_no_upload
    get root_url

    assert_response :success
    assert_select "form.amber_compose_box input[type=file]", count: 0
    assert_select "button.media_picker_camera", count: 0
  end

  def test_a_member_post_keeps_its_photo_and_the_feed_draws_it
    sign_in_member

    assert_difference -> { ActiveStorage::Attachment.count }, 1 do
      post posts_url, params: { post: { body: "<p>Ny jakke</p>", photos: [ photo ] } }
    end
    assert_equal 1, Post.order(:id).last.photos.count

    get posts_url
    assert_select ".feed_card img", minimum: 1
  end

  def test_the_closed_row_carries_a_camera_for_a_member
    sign_in_member
    get root_url

    assert_select "details.amber_compose_disclosure > summary button.amber_compose_camera[data-action~=\"click->feed-compose#openWithCamera\"] svg"
  end

  def test_the_closed_row_sends_a_guest_to_sign_in_with_its_camera
    get root_url

    assert_select "details.amber_compose_disclosure > summary a.amber_compose_camera[href=\"#{new_session_path}\"] svg"
  end

  def test_a_guest_post_drops_its_photos
    assert_no_difference -> { ActiveStorage::Attachment.count } do
      post posts_url, params: { post: { body: "<p>Anonym</p>", anonymous: true, photos: [ photo ] } }
    end
  end
end
