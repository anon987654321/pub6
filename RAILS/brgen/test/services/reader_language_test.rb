# frozen_string_literal: true

require "test_helper"

# A notification or a letter is read by somebody other than whoever caused it,
# so it is written in the reader's language.
class ReaderLanguageTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(locale: nil)
    User.strict_loading(false).create!(email_address: "leser-#{SecureRandom.hex(4)}@brgen.no",
                                       password: "password123", city: @city, locale:)
  end

  def told(reader)
    BusinessVerification.deliver_notification(reader, title: -> { I18n.t("marketplace.return_approved_title") },
                                      body: -> { I18n.t("marketplace.return_approved_body") }, kind: "order")
    Notification.where(user: reader).last.title
  end

  test "a notification speaks the reader's language, not the sender's" do
    nb = I18n.t("marketplace.return_approved_title", locale: :nb)
    en = I18n.t("marketplace.return_approved_title", locale: :en)

    assert_equal en, I18n.with_locale(:nb) { told(person(locale: "en")) }
    assert_equal nb, I18n.with_locale(:en) { told(person) }, "with no choice made, the city's language"
  end

  test "a Norwegian city's letter is in Norwegian and its deals can be sent" do
    edition = Shared::NewsletterComposer.weekly_deals(city_name: "Bergen", deals: [], locale: "nb")
    assert_equal I18n.t("newsletter_letter.deals_lede", city: "Bergen", locale: :nb), edition.lede

    record = NewsletterEdition.create!(kind: "weekly_deals", city: @city.slug, edition_date: Date.current, subject: "Bergen",
                                       lede: "Tilbud", deals: [ { "title" => "Genser", "url" => "https://example.com" } ])
    assert_equal "nb", record.to_edition.locale.to_s
    assert_equal "Genser", record.to_edition.deals.first.title
  end

  test "an edition goes out once, one job per reader" do
    2.times do |n|
      EmailSubscription.create!(email: "brev#{n}@example.no", city: @city.slug, agreed_to_marketing: true, confirmed: true)
    end
    NewsletterEdition.create!(kind: "daily", city: @city.slug, edition_date: Date.current, subject: "Bergen", lede: "I dag")

    assert_enqueued_jobs(2, only: NewsletterEditionDeliveryJob) { DailyDigestJob.perform_now }
    assert_no_enqueued_jobs(only: NewsletterEditionDeliveryJob) { DailyDigestJob.perform_now }
  end
end
