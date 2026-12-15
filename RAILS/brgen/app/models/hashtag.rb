# frozen_string_literal: true

class Hashtag < ApplicationRecord
  has_many :taggings, dependent: :destroy

  # normalizes unifies write-side and lookup normalization (find_by(name:) too),
  # so #foo, #FOO and #Foo! all resolve to the one "foo" tag.
  # Letters of any alphabet: an ASCII class cut "blåbær" down to "blbr", and
  # extract stopped at the first å, so the tag became "bl".
  normalizes :name, with: ->(name) { name.to_s.unicode_normalize(:nfc).downcase.gsub(/[^\p{L}\p{N}_]/, "") }

  validates :name, presence: true, uniqueness: { case_sensitive: false }

  # Trending means "used a lot lately", not "used a lot ever" — rank by taggings in
  # the last week so a burst of activity surfaces and stale all-time leaders fade.
  # taggable_type is unfiltered on purpose: a tag hot across posts and videos alike
  # is exactly what "trending" should reward.
  TRENDING_WINDOW = 7.days
  scope :trending, -> {
    joins(:taggings)
      .where(taggings: { created_at: TRENDING_WINDOW.ago.. })
      .group(:id)
      .order(Arel.sql("COUNT(taggings.id) DESC"))
  }

  # Read from the words, not the markup: the editor's HTML holds "&#39;" for an
  # apostrophe and "#" in link addresses, and neither is a tag.
  def self.extract(text)
    plain = Shared::PlainText.call(text).unicode_normalize(:nfc)
    plain.scan(%r{(?<![\p{L}\p{N}_/&])#([\p{L}\p{N}_]+)}).flatten.map(&:downcase).uniq
  end
end
