# frozen_string_literal: true

class NewsletterEdition < ApplicationRecord
  KINDS = %w[daily weekly_deals].freeze

  validates :kind, inclusion: { in: KINDS }
  validates :edition_date, :subject, :lede, presence: true

  scope :for_today, -> { where(edition_date: Date.current) }
  scope :unsent, -> { where(sent_at: nil) }

  # One job per reader, and the edition marked sent before any of them runs: a
  # second run the same day, or a retry after one bad address, mailed everybody
  # who already had it again.
  def send_out!
    return unless self.class.unsent.where(id:).update_all(sent_at: Time.current, updated_at: Time.current) == 1

    readers = EmailSubscription.delivery_eligible
    readers = readers.where(city: city == self.class.home_city ? [ city, nil, "" ] : city) if city.present?
    readers.ids.each_slice(200) do |ids|
      ActiveJob.perform_all_later(ids.map { |id| NewsletterEditionDeliveryJob.new(self.id, [ id ]) })
    end
  end

  # The main site's city. It writes to readers who signed up before the form
  # recorded a city, who belonged to no letter at all.
  def self.home_city = City.where(domain: ENV.fetch("APP_HOST", "brgen.no")).pick(:slug)

  # The city's language, which is what the letter was written in.
  def locale
    Brgen::LocaleBridge.resolve(City.where(slug: city).pick(:locale).presence || I18n.default_locale)
  end

  def to_edition
    Shared::NewsletterComposer::Edition.new(
      kind: kind.to_sym,
      app_name: app_name,
      city_name: city_label,
      locale:,
      subject: subject,
      preheader: preheader,
      lede: lede,
      sign_off: sign_off,
      hero_url: hero_url,
      hero_alt: hero_alt,
      hero_caption: hero_caption,
      artworks: Array(artworks).map { |row| artwork_from_json(row) },
      stories: Array(stories).map { |row| story_from_json(row) },
      deals: Array(deals).map { |row| deal_from_json(row) },
      cta_label: cta_label,
      cta_url: cta_url,
      permission_line: permission_line,
      edition_date: edition_date
    )
  end

  def city_label = city.presence&.titleize || "Brgen"

  private

  def artwork_from_json(row)
    Shared::NewsletterVisuals::Artwork.new(
      url: row["url"],
      alt: row["alt"],
      caption: row["caption"],
      source: (row["source"] || "replicate").to_sym
    )
  end

  def story_from_json(row)
    Shared::NewsletterComposer::Story.new(
      title: row["title"],
      url: row["url"],
      teaser: row["teaser"],
      meta: row["meta"],
      image_url: row["image_url"]
    )
  end

  def deal_from_json(row)
    Shared::NewsletterComposer::Deal.new(
      title: row["title"],
      url: row["url"],
      description: row["description"],
      price: row["price"],
      currency: row["currency"],
      merchant: row["merchant"],
      image_url: row["image_url"],
      source: row["source"].to_s
    )
  end
end
