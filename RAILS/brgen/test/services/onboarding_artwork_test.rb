# frozen_string_literal: true

require "test_helper"

# The picture was ordered, paid for and thrown away every time: the newsletter
# code that ordered it had no folder to save it in, and answered nil.
class OnboardingArtworkTest < ActiveSupport::TestCase
  PROVIDER_URL = "https://replicate.delivery/picture.webp"

  test "the ordered picture is the one published" do
    published = []
    replace(Shared::NewsletterVisuals, :provider_url, ->(**) { PROVIDER_URL }) do
      replace(Shared::ArtworkPipeline, :publish_remote, ->(**given) { published << given }) do
        url = Shared::OnboardingArtwork.generate(surface: "brgen", city: city)
        assert_match %r{\A/generated/onboarding/.+\.jpg\z}, url.to_s
      end
    end

    assert_equal [ PROVIDER_URL ], published.pluck(:url)
  end

  test "nothing is ordered where the picture could not be graded" do
    ordered = false
    token = ENV["REPLICATE_API_TOKEN"]
    ENV["REPLICATE_API_TOKEN"] = "test"
    replace(Shared::PostproProcessor, :available?, -> { false }) do
      replace(Shared::OutboundHttp, :request, ->(*, **) { ordered = true }) do
        assert_nil Shared::OnboardingArtwork.generate(surface: "brgen", city: city)
      end
    end

    refute ordered
  ensure
    ENV["REPLICATE_API_TOKEN"] = token
  end

  test "a failed attempt holds the next one back" do
    store = ActiveSupport::Cache::MemoryStore.new
    key = Shared::OnboardingArtwork.cache_key(surface: "brgen", city:)
    replace(Rails, :cache, -> { store }) do
      store.write(key, true)
      replace(Shared::OnboardingArtwork, :generate, ->(**) { nil }) do
        Shared::OnboardingArtworkJob.new.perform(surface: "brgen", city_name: city)
      end
    end

    assert store.read(key)
  end

  private

  def city = @city ||= "Prøveby #{SecureRandom.hex(3)}"

  def replace(target, name, body)
    original = target.method(name)
    target.define_singleton_method(name, &body)
    yield
  ensure
    target.define_singleton_method(name, original)
  end
end
