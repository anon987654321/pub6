# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class GarmentDataSafetyTest < ActionDispatch::IntegrationTest
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==").freeze

  setup do
    @owner = User.create!(email_address: "garment-#{SecureRandom.hex(4)}@example.no", password: "password123", email_verified_at: Time.current)
    @item = Item.create!(user: @owner, title: "Ullfrakk", category: "Outerwear", color: "Navy")
  end

  test "saving the edit form without choosing a photo keeps the photos" do
    add_photos(2)
    sign_in

    get edit_item_path(@item)
    blank = css_select("input[type=hidden][name='item[photos][]']").any? ? [ "" ] : nil
    patch item_path(@item), params: { item: { title: "Frakk", photos: blank }.compact }

    assert_equal "Frakk", @item.reload.title
    assert_equal 2, @item.photos.count
  end

  test "adding a photo keeps the ones there are" do
    add_photos(2)
    sign_in

    patch item_path(@item), params: { item: { photos: [ upload("ny.png") ] } }

    assert_equal 3, @item.reload.photos.count
  end

  test "polishing keeps every photo, in order, and polishes each once" do
    add_photos(3)
    runs = 0
    grade = lambda do |_input, output, _preset|
      runs += 1
      File.binwrite(output, PNG)
      true
    end

    Shared::PostproProcessor.stub(:skip?, false) do
      Shared::PostproProcessor.stub(:run_script, grade) do
        2.times { WardrobeMediaJob.perform_now(@item.id) }
      end
    end

    names = Item.find(@item.id).photos.map { |photo| photo.filename.to_s }
    assert_equal %w[foto0_portrait.jpg foto1_portrait.jpg foto2_portrait.jpg], names
    assert_equal 3, runs
  end

  test "the colour the owner wrote stays" do
    add_photos(1)
    @item.extract_dominant_color!

    assert_equal "Navy", @item.reload.color
  end

  test "a photo's own colour fills the swatch and is never printed as a name" do
    @item.update!(color: "#4a3b2c")
    sign_in

    [ item_path(@item), items_path ].each do |path|
      get path
      assert_response :success
      assert_select "dd, span", text: "#4a3b2c", count: 0
    end
    get item_path(@item)
    assert_select "svg.color_swatch circle[fill='#4a3b2c']"
  end

  test "a post links to a garment only for those who may open it" do
    Post.create!(user: @owner, body: "Se frakken", item: @item)

    get posts_path
    assert_select "a[href=?]", item_path(@item), count: 0
    assert_includes response.body, @item.title

    PrivacySetting.find_by!(user: @owner).update!(wardrobe_visibility: "wardrobe_public")
    get posts_path
    assert_select "a[href=?]", item_path(@item)
  end

  test "a photo is removed when its box is ticked, and only that one" do
    add_photos(3)
    sign_in
    gone = @item.photos_attachments.order(:id).second
    get edit_item_path(@item)
    assert_select "input[name='item[remove_photo_ids][]']", 3

    patch item_path(@item), params: { item: { title: @item.title, photos: [ "" ], remove_photo_ids: [ gone.id ] } }

    assert_equal %w[foto0.png foto2.png], Item.find(@item.id).photos.map { |photo| photo.filename.to_s }
  end

  test "a price is read as a Norwegian writes it, and refused when it is not one" do
    @item.price = "1 299,50"
    assert_equal 129_950, @item.price_cents

    @item.price = "dyr"
    assert_not @item.valid?
    assert @item.errors.include?(:price_cents)
  end

  test "finishing a challenge twice wears the garment once" do
    DeclutterChallenge.create!(user: @owner, item: @item, due_on: 3.days.from_now)
    sign_in

    2.times { post complete_challenge_declutter_path(@item) }

    assert_equal 1, @item.reload.times_worn
  end

  test "an outcome can be recorded again" do
    sign_in
    post outcome_declutter_path(@item), params: { declutter_outcome: { action: "repaired" } }
    post outcome_declutter_path(@item), params: { declutter_outcome: { action: "sold", amount_recovered: "200" } }

    assert_equal "sold", @item.reload.lifecycle_state
  end

  test "the owner chooses who sees the wardrobe" do
    sign_in
    get privacy_setting_path
    assert_select "select[name='privacy_setting[wardrobe_visibility]']"

    patch privacy_setting_path, params: { privacy_setting: { wardrobe_visibility: "wardrobe_public" } }
    assert_predicate PrivacySetting.find_by!(user: @owner), :wardrobe_public?

    patch privacy_setting_path, params: { privacy_setting: { wardrobe_visibility: "nonsense" } }
    assert_response :unprocessable_entity
  end

  test "asking someone who already asked accepts them" do
    asker = User.create!(email_address: "asker-#{SecureRandom.hex(4)}@example.no", password: "password123")
    Connection.create!(requester: asker, addressee: @owner)
    sign_in

    post connections_path, params: { user_id: asker.id }

    assert_equal [ "accepted" ], Connection.where(requester: [ asker, @owner ]).pluck(:status)
  end

  test "erasure reaches pairings and the link page" do
    stranger = User.create!(email_address: "s-#{SecureRandom.hex(4)}@example.no", password: "password123")
    Encounter.pair!(stranger)
    Encounter.pair!(@owner)
    profile = CreatorProfile.create!(user: @owner, handle: "g-#{SecureRandom.hex(3)}", display_name: "Vera")
    page = LinktreePage.create!(creator_profile: profile, slug: profile.handle)
    link = page.linktree_links.create!(title: "Butikk", url: "https://example.com", position: 0)
    LinktreeEvent.create!(linktree_page: page, linktree_link: link, event_type: "link_click", visitor_hash: "x")
    @owner.update_columns(deletion_scheduled_at: 1.minute.ago)

    UserPurgeJob.perform_now

    assert_not LinktreePage.exists?(page.id)
    assert_empty Encounter.where(user_id: @owner.id).or(Encounter.where(partner_id: @owner.id))
  end

  private

  def add_photos(count)
    count.times { |n| @item.photos.attach(io: StringIO.new(PNG), filename: "foto#{n}.png", content_type: "image/png") }
    @item = Item.find(@item.id)
  end

  def upload(name)
    Rack::Test::UploadedFile.new(StringIO.new(PNG), "image/png", original_filename: name)
  end

  def sign_in = post(session_path, params: { email_address: @owner.email_address, password: "password123" })
end
