# frozen_string_literal: true

require "minitest/autorun"
require "rails"
require "logger"
require "action_view"

Rails.logger ||= Logger.new(File::NULL)
require_relative "../../app/services/shared/plain_text"
require_relative "../../app/services/shared/strunk_white_pass"
require_relative "../../app/services/shared/newsletter_composer"

I18n.load_path |= Dir[File.expand_path("../../config/locales/newsletter_letter.*.yml", __dir__)]

class NewsletterComposerTest < Minitest::Test
  def test_daily_edition_has_godin_voice_fields
    story = Data.define(:title, :content, :community, :author_name).new(
      title: "New café on Torget",
      content: "<p>I think that perhaps you should try the cinnamon bun &amp; coffee.</p>",
      community: Data.define(:name).new(name: "Mat"),
      author_name: "local",
    )

    edition = Shared::NewsletterComposer.daily(
      city_name: "Bergen",
      stories: [ story ],
      app_name: "Brgen",
    )

    assert_equal "Brgen", edition.app_name
    assert_match(/Bergen/, edition.subject)
    refute_match(/perhaps/i, edition.lede)
    assert edition.permission_line.include?("subscribed")
    assert_equal 1, edition.stories.size
    refute_match(/I think that/i, edition.stories.first.teaser)
    assert_match(/bun & coffee\.\z/, edition.stories.first.teaser)
    refute_includes edition.stories.first.teaser, "<"
  end

  def test_weekly_deals_edition_curates_offers
    deal = Data.define(:title, :click_url, :description, :price, :currency, :merchant, :image_url).new(
      title: "Wool sweater",
      click_url: "https://example.com/deal",
      description: "Perhaps the best price this week.",
      price: "499",
      currency: "NOK",
      merchant: "Norrøna",
      image_url: "https://example.com/img.jpg",
    )

    edition = Shared::NewsletterComposer.weekly_deals(city_name: "Bergen", deals: [ deal ])

    assert_equal :weekly_deals, edition.kind
    assert_equal 1, edition.deals.size
    refute_match(/perhaps/i, edition.deals.first.description)
  end
end
