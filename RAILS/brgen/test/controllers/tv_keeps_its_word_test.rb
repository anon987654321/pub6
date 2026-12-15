# frozen_string_literal: true

require "test_helper"

class TvKeepsItsWordTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = member("tk_owner")
    @channel = Tv::Channel.create!(user: @owner, name: "Brygge TV")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def member(handle)
    User.strict_loading(false).create!(
      email_address: "#{handle}@brgen.no", password: "password123", username: handle, guest: false, city: @city
    )
  end

  def sign_in_as(user)
    host! "brgen.no"
    post session_path, params: { email_address: user.email_address, password: "password123" }
    host! "tv.brgen.no"
  end

  def video(title, status: "published")
    Tv::Video.create!(channel: @channel, user: @owner, title:, status:, published_at: Time.current)
  end

  test "trending goes on past its first page" do
    13.times { |i| video("Klipp #{i}") }
    host! "tv.brgen.no"
    get tv.root_path

    assert_select "#tv-trending-sentinel a[rel=next]"
  end

  test "the owner can delete a video and a channel from their pages" do
    clip = video("Bryggen")
    sign_in_as(@owner)
    get tv.video_path(clip)
    assert_select "form[action=?] input[name=_method][value=delete]", tv.video_path(clip)
    get tv.edit_channel_path(@channel)
    assert_select "form[action=?] input[name=_method][value=delete]", tv.channel_path(@channel)

    delete tv.video_path(clip)
    refute Tv::Video.exists?(clip.id)
  end

  test "a channel whose name is taken gets an address of its own" do
    assert_equal "brygge-tv-2", Tv::Channel.create!(user: @owner, name: "Brygge TV").slug
    assert_equal "kanal", Tv::Channel.create!(user: @owner, name: "Кино").slug
  end

  test "an unpublished show and an episode's unreleased video stay off the page" do
    hidden = Tv::Show.create!(channel: @channel, title: "Kommer", description: "Snart", published: false)
    show = Tv::Show.create!(channel: @channel, title: "Byliv", description: "Om byen", published: true)
    Tv::Episode.create!(show:, number: 1, title: "Første", video: video("Uklippet", status: "ready"))
    sign_in_as(@owner)

    get tv.channel_show_path(@channel, hidden)
    assert_response :not_found
    get tv.episode_channel_show_path(@channel, show, number: 1)
    assert_response :success
    assert_select ".tv_card", count: 0
  end

  test "an upload is measured, so its length shows and its watch time has a ceiling" do
    assert_enqueued_with(job: VideoDurationJob) do
      Tv::Video.create!(channel: @channel, user: @owner, title: "Regn", status: "published", published_at: Time.current,
                        video_file: { io: StringIO.new("film"), filename: "regn.mp4", content_type: "video/mp4" })
    end
    clip = Tv::Video.order(:id).last
    clip.video_file.blob.update!(metadata: { "duration" => 41.2, "identified" => true, "analyzed" => true })

    VideoDurationJob.perform_now(clip.id)
    assert_equal 42, Tv::Video.where(id: clip.id).pick(:duration_seconds)
  end

  test "a stream's chat opens on its newest lines" do
    stream = Tv::LiveStream.create!(user: @owner, channel: @channel, title: "Fløyen", stream_key: SecureRandom.hex(8))
    rows = Array.new(201) { |i| { live_stream_id: stream.id, user_id: @owner.id, message: "linje #{i}", created_at: i.seconds.from_now, updated_at: Time.current } }
    Tv::StreamChat.insert_all(rows)

    assert_equal [ "linje 1", "linje 200" ], Tv::StreamChat.where(live_stream_id: stream.id).page_log.map(&:message).values_at(0, -1)
  end
end
