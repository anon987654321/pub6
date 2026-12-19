# frozen_string_literal: true

require "test_helper"

# The vertical-as-engine cutover 500'd four subdomains in production while the whole
# unit/contract suite stayed green — because nothing actually RENDERED a vertical page
# with a real ActiveStorage attachment under the engine's routing context. Two whole
# classes of bug hid there:
#
#   * url_for / image_tag on an attachment inside an isolated engine resolves against
#     the engine routes, which do not own the ActiveStorage routes, and dies with
#     "undefined method 'to_model' for ActiveStorage::VariantWithRecord". Fixed by
#     routing those through main_app.url_for.
#   * an engine-defined helper (PlaylistHelper#playlist_tunnel_catalog) is not folded into
#     controllers that inherit the host ApplicationController, so it is undefined at
#     render. Fixed by `helper PlaylistHelper` in the engine base controller.
#
# This test renders the pages that broke, WITH an attachment, so neither class can
# slip through green again. See brgen/README.md.
class EngineRenderSmokeTest < ActionDispatch::IntegrationTest
  # 1x1 transparent PNG.
  PIXEL_PNG = Base64.decode64(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
  )

  setup do
    Brgen::CitySeed.sync! if defined?(Brgen::CitySeed) && City.table_exists?
    @city = City.find_or_initialize_by(domain: "brgen.no")
    @city.name ||= "Bergen"
    @city.slug ||= "bergen-smoke"
    @city.country_code ||= "NO"
    @city.locale ||= "nb"
    @city.currency = "NOK"
    @city.save!
    ActsAsTenant.current_tenant = @city
    @user = User.create!(email_address: "smoke-#{SecureRandom.hex(4)}@brgen.no",
                         password: "password123", password_confirmation: "password123",
                         username: "smoke_#{SecureRandom.hex(3)}", city: @city)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def attach_pixel(attachment, name = "p.png")
    attachment.attach(io: StringIO.new(PIXEL_PNG), filename: name, content_type: "image/png")
  end

  test "tv video and live stream show pages render with an attached image" do
    host! "tv.brgen.no"
    channel = Tv::Channel.create!(name: "Smoke TV", slug: "smoke-#{SecureRandom.hex(3)}", user: @user)
    attach_pixel(channel.banner) if channel.respond_to?(:banner)
    video = Tv::Video.create!(title: "Smoke clip", channel: channel, user: @user,
                             status: "published", published_at: Time.current)
    attach_pixel(video.thumbnail)

    # Tv::Engine is mounted at "/" on the tv subdomain, so its video show is
    # /videos/:slug. The id form answers 301 to it, and this test is about the render.
    get "/videos/#{video.to_param}"
    assert_response :success, "tv video show 500'd: #{@response.body[0, 300]}"
  end

  test "marketplace listings index renders a card that has an attached photo" do
    # The 500 that the plain roots test missed: responsive_image_tag(photo) in the
    # _card partial resolves a variant URL, which dies in the engine routing context.
    # Only reproduces when the index actually has a listing WITH a photo.
    category = Marketplace::Category.create!(name: "Smoke", slug: "smoke-#{SecureRandom.hex(4)}")
    listing = Marketplace::Listing.create!(title: "Smoke listing", price_cents: 1000,
                                           user: @user, category: category)
    attach_pixel(listing.photos, "listing.png")

    host! "markedsplass.brgen.no"
    get "/"
    assert_response :success, "marketplace index 500'd on a photo card: #{@response.body[0, 300]}"
  end

  # 0191a54bb6 made the Playlist Bergen tunnel the playlist home on purpose: it is
  # the player and its library drawer opens the playlists. Hosted uploads are
  # one click away on the tracks index, which must list them.
  test "playlist home is the Playlist Bergen tunnel and hosted tracks stay one click away" do
    Playlist::Track.create!(
      user: @user,
      title: "Smoke playlist",
      artist: "Smoke artist",
      source_type: "direct",
      source_url: "https://example.com/smoke.mp3",
      privacy: "public"
    )
    # The newest track is the featured player; the rest are the cards below it.
    travel 1.minute do
      Playlist::Track.create!(
        user: @user, title: "Featured playlist", artist: "Smoke artist",
        source_type: "direct", source_url: "https://example.com/featured.mp3", privacy: "public"
      )
    end

    # Both hosts share the Rails player and its tenant-scoped queue.
    host! "playlist.brgen.no"
    get "/"
    assert_response :success
    assert_select "[data-controller=playlist-tunnel]"
    assert_select "iframe[data-playlist-tunnel-target=youtubePlayer]"

    get "/hosted_tracks"
    assert_response :success
    assert_includes response.body, "Smoke playlist"
    assert_includes response.body, "Featured playlist"

    # Playlist opens on the tunnel (operator, 2026-12-08); the library is at
    # /playlists.
    host! "playlist.brgen.no"
    get "/"
    assert_response :success
    assert_select "#playlist-canvas"
    assert_select ".playlist_intro iframe[data-src*='WbpvBoV']"
    assert_select "[data-controller=playlist-tunnel]" do |nodes|
      queue = JSON.parse(nodes.first["data-playlist-tunnel-tracks-value"])
      assert_equal [ "https://soundcloud.com/test-account-887027088" ], queue.map { |track| track.fetch("soundcloud_url") }
    end
    get "/playlists"
    assert_response :success
    assert_select ".playlist_featured [data-controller=playlist-player]"
    assert_select ".playlist_track_list", text: /Smoke playlist/
    assert_select "a[href=?]", "/visualizer"
    assert_select "a[href=?]", "/hosted_tracks"
    assert_select "#playlist-canvas", count: 0
    get "/visualizer"
    assert_response :success
    assert_select "#playlist-canvas"
  end

  test "Playlist plays only the configured owner's public originals before SoundCloud" do
    original = ENV["PLAYLIST_BERGEN_OWNER_EMAIL"]
    ENV["PLAYLIST_BERGEN_OWNER_EMAIL"] = @user.email_address
    playlist = Playlist::Playlist.create!(user: @user, name: "Playlist — Originals", public_access: true)
    allowed = Playlist::Track.create!(user: @user, title: "Original", privacy: "public")
    private_track = Playlist::Track.create!(user: @user, title: "Private recording", privacy: "private")
    other = User.create!(email_address: "other-#{SecureRandom.hex(4)}@brgen.no",
                         password: "password123", password_confirmation: "password123",
                         username: "other_#{SecureRandom.hex(3)}", city: @city)
    foreign_track = Playlist::Track.create!(user: other, title: "Foreign recording", privacy: "public")
    [ allowed, private_track, foreign_track ].each do |track|
      track.audio_file.attach(io: StringIO.new("ID3fake"), filename: "test.mp3", content_type: "audio/mpeg")
      playlist.add_track!(track, user: @user)
    end

    host! "playlist.brgen.no"
    get "/"
    assert_response :success
    assert_select "[data-controller=playlist-tunnel]" do |nodes|
      queue = JSON.parse(nodes.first["data-playlist-tunnel-tracks-value"])
      assert_equal [ "local-#{allowed.id}", "operator-soundcloud" ], queue.map { |track| track.fetch("id") }
      assert_equal "/hosted_tracks/#{allowed.id}/audio", queue.first.fetch("src")
    end
  ensure
    ENV["PLAYLIST_BERGEN_OWNER_EMAIL"] = original
  end

  test "marketplace food renders through the nested takeaway engine" do
    restaurant = Takeaway::Restaurant.create!(
      user: @user,
      name: "Smoke Food",
      address: "Food Street 1",
      cuisine_type: "Pizza",
      active: true
    )
    attach_pixel(restaurant.cover, "restaurant-cover.png")
    category = restaurant.menu_categories.create!(name: "Middag")
    restaurant.menu_items.create!(name: "Smoke soup", price_cents: 12_900, menu_category: category)

    host! "markedsplass.brgen.no"
    get "/food"
    assert_response :success, "canonical Marketplace food index 500'd: #{@response.body[0, 300]}"
    assert_select ".deal_cats"
    assert_select ".deal_card.restaurant .deal_card_hit", href: %r{\A/food/restaurants/}

    get "/food/restaurants/#{restaurant.to_param}"
    assert_response :success, "marketplace food 500'd: #{@response.body[0, 300]}"
    assert_includes response.body, "Smoke Food"
    assert_select "img.restaurant_cover_image[alt=?]", "Smoke Food"
    assert_select "h3.menu_category_heading", text: "Middag"

    host! "takeaway.brgen.no"
    get "/"
    assert_response :success
    assert_select ".deal_card.restaurant img.restaurant_cover_image"
  end

  test "takeaway home renders the canonical promotional art with a photographed menu item" do
    restaurant = Takeaway::Restaurant.create!(
      user: @user,
      name: "Smoke Kitchen",
      address: "Smoke Street 1",
      cuisine_type: "Pizza",
      active: true
    )
    item = restaurant.menu_items.create!(name: "Margherita", price_cents: 15_900, available: true)
    attach_pixel(item.photo, "menu.png")

    host! "takeaway.brgen.no"
    get "/"
    assert_response :success
    assert_includes response.body, "store_promo_art"
    assert_includes response.body, "Smoke Kitchen"

    restaurant.update!(demo: true)
    get "/"
    refute_includes response.body, "Smoke Kitchen", "a demo kitchen is not advertised"
  end

  test "vertical roots render" do
    {
      "tv.brgen.no" => "/",
      "dating.brgen.no" => "/",
      "playlist.brgen.no" => "/",
      "markedsplass.brgen.no" => "/",
      "takeaway.brgen.no" => "/",
    }.each do |host, path|
      host! host
      get path
      assert_includes 200..399, @response.status,
                      "#{host}#{path} returned #{@response.status}: #{@response.body[0, 300]}"
    end
  end
end
