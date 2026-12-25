# frozen_string_literal: true

class AffiliateLink < ApplicationRecord
  belongs_to :item

  validates :url, :merchant, presence: true
  validates :url, length: { maximum: 2_000 }
  validates :commission_rate, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  # Renders as an href on items/show; only absolute http(s) URLs are honest
  # outbound destinations. javascript:, data: and relative values never ship.
  # Anchored: make_regexp alone matches anywhere in the string, so
  # "javascript:alert(1)//http://x" passed it and shipped as an href.
  validates :url, format: { with: /\A#{URI::DEFAULT_PARSER.make_regexp(%w[http https])}\z/,
                            message: "must be an absolute http(s) URL" }
end
