# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "minitest/mock"

# What a reader's browser receives for a post that embeds a link: a facade on
# the front page and the post page, no player until it is pressed, the plain
# link when the provider gave no answer, and provider text as text.
class LinkEmbedRenderTest < ActionDispatch::IntegrationTest
  FIXTURES = Shared::Engine.root.join("test/fixtures/link_embed")
  AURORA = "https://youtu.be/d_HlPboLRL8"

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    host! "brgen.no"
  end

  teardown do
    ActsAsTenant.current_tenant = nil
  end

  def embedded_post(link, answer, cache_thumbnail: false)
    ActsAsTenant.with_tenant(@city) do
      author = User.strict_loading(false).create!(
        email_address: "render-#{SecureRandom.hex(4)}@brgen.no", password: "password123", city: @city
      )
      resolved = Shared::LinkEmbed.resolve(Shared::LinkEmbed.find(link), fetch: ->(_uri) { answer })
      post = Post.create!(user: author, title: "Kveldens låt #{SecureRandom.hex(2)}", content: "Hør: #{link}",
                          link_embed: resolved.to_h)
      seed_thumbnail_cache(resolved) if cache_thumbnail
      post
    end
  end

  def recorded(name)
    JSON.parse(FIXTURES.join("#{name}.json").read)
  end

  test "the front page shows the facade and loads no player" do
    Dir.mktmpdir do |dir|
      Shared::LinkEmbed.stub(:thumbnail_cache_dir, Pathname.new(dir)) do
        embedded_post(AURORA, recorded("youtube"), cache_thumbnail: true)

        get root_path
      end
    end
    assert_response :success

    assert_select "body[data-controller~='media-exclusive']"
    # shared-029: the image is this app's own cached copy — the digest-named
    # endpoint — and no provider image host is contacted on a page view.
    assert_select "figure.link_embed" do
      assert_select "img[src^='/link_embeds/thumbnails/'][loading='lazy'][referrerpolicy='no-referrer']"
      assert_select "img[src*='i.ytimg.com']", count: 0
      assert_select "button.link_embed_play[data-action='click->media-exclusive#playEmbed']" do |buttons|
        button = buttons.first
        assert_equal "https://www.youtube-nocookie.com/embed/d_HlPboLRL8?autoplay=1", button["data-media-exclusive-src-param"]
        assert_equal I18n.t("link_embed.play", title: "AURORA - Runaway", provider: "YouTube"), button["aria-label"]
      end
      assert_select "figcaption a[href='https://www.youtube.com/watch?v=d_HlPboLRL8']",
                    text: I18n.t("link_embed.open", provider: "YouTube")
      # One block per line, no <br>; and the link says it leaves for a new tab.
      assert_select "figcaption br", count: 0
      assert_select "figcaption > p", count: 3
      assert_select "figcaption a[target='_blank']", text: /ny fane/
      # Provider and author are two facts in two elements, not one dotted string.
      assert_select "figcaption small", count: 2
      assert_no_match(/ · /, css_select("figcaption").text)
    end
    assert_select "iframe[src*='youtube']", count: 0
  end

  test "the post page carries the same facade" do
    post = embedded_post("https://soundcloud.com/kygo/stars-will-align", recorded("soundcloud"))

    get post_path(post)
    assert_response :success

    assert_select "figure.link_embed button.link_embed_play[data-media-exclusive-allow-param='autoplay']"
    assert_select "iframe[src*='soundcloud']", count: 0
  end

  test "a provider that gave no answer leaves the plain link and no facade" do
    embedded_post("https://vimeo.com/1084537", nil)

    get root_path
    assert_response :success

    assert_select "p.link_embed a[href='https://vimeo.com/1084537'][rel='nofollow noopener noreferrer']"
    assert_select "figure.link_embed", count: 0
  end

  # The title reaches three places — an attribute, an aria-label and the
  # caption — and in each it has to arrive escaped.
  test "provider text is escaped wherever it lands" do
    hostile = recorded("youtube").merge("title" => %(<img src=x onerror="alert(1)">"'), "author_name" => "<b>x</b>")
    embedded_post(AURORA, hostile)

    get root_path
    assert_response :success

    refute_includes response.body, %(<img src=x onerror)
    refute_includes response.body, "<b>x</b>"
    assert_select "figcaption strong", text: %(<img src=x onerror="alert(1)">"')
    assert_select "button.link_embed_play[data-media-exclusive-title-param=?]", %(<img src=x onerror="alert(1)">"')
  end
  test "thumbnail endpoint serves cached bytes and does not fetch a cache miss" do
    embed = Shared::LinkEmbed
    url = "https://i.ytimg.com/vi/example/hqdefault.jpg"
    digest = embed.thumbnail_digest(url)
    bytes = "\xFF\xD8\xFF\xE0 fixture".b

    Dir.mktmpdir do |dir|
      embed.stub(:thumbnail_cache_dir, Pathname.new(dir)) do
        assert embed.cache_thumbnail!(url, fetch: ->(_) { [ bytes, "image/jpeg" ] })
        Shared::OutboundHttp.stub(:request, ->(*) { flunk "thumbnail GET contacted provider" }) do
          get link_embed_thumbnail_path(digest)
          assert_response :success
          assert_equal "image/jpeg", response.media_type
          assert_equal bytes, response.body.b
          assert_match(/inline/, response.headers["Content-Disposition"])
          assert_match(/public/, response.headers["Cache-Control"])

          get link_embed_thumbnail_path("0" * 32)
          assert_response :not_found
        end
      end
    end
  end

  private

  # The facade's image is served first-party (shared-029): seed the cache the
  # way the job would have, without contacting the provider.
  def seed_thumbnail_cache(resolved)
    return unless resolved.ok? && resolved.thumbnail_url

    Shared::LinkEmbed.cache_thumbnail!(resolved.thumbnail_url,
                                       fetch: ->(_uri) { [ "\xFF\xD8\xFF\xE0 seeded", "image/jpeg" ] })
  end
end
