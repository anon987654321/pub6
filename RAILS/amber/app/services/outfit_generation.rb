# frozen_string_literal: true

class OutfitGeneration
  def initialize(user)
    @user = user
  end

  def generate!(weather: nil, season: nil, occasion: nil)
    candidates = scoped_items(season:, occasion:)
    grouped = candidates.group_by(&:category)
    picks = [
      least_worn(grouped["Tops"]) || grouped["Dresses"]&.first,
      least_worn(grouped["Bottoms"]),
      grouped["Shoes"]&.first,
      layer_for(weather, grouped),
    ].compact.uniq.first(4)
    return nil if picks.empty?

    outfit = user.outfits.create!(
      name: [ weather, season_name(season), occasion, I18n.t("advice.outfit.generated") ].compact_blank.join(" / "),
      season: season,
      occasion: occasion,
      description: I18n.t("advice.outfit.generated_description")
    )
    picks.each_with_index { |item, index| outfit.outfit_items.create!(item: item, position: index) }
    user.recommendations.create!(
      kind: "outfit",
      outfit: outfit,
      reason: reason_for([ weather, season_name(season), occasion ].compact_blank),
      score: picks.sum { |item| item.underused? ? 1.0 : 0.5 },
      metadata: { weather: weather, season: season, occasion: occasion, item_ids: picks.map(&:id) }
    )
    outfit
  end

  private

  attr_reader :user

  def scoped_items(season:, occasion:)
    # in_rotation, not active_wardrobe — a generated outfit should not reach
    # into the declutter box for a garment you have already decided about.
    scope = user.items.in_rotation
    scope = scope.where(season: [ season, "All-Season", nil, "" ]) if season.present?
    scope = scope.by_occasion(occasion) if occasion.present?
    scope.order(times_worn: :asc, updated_at: :asc).limit(50).to_a
  end

  def reason_for(context)
    return I18n.t("advice.outfit.generated_any") if context.empty?

    I18n.t("advice.outfit.generated_reason", context: context.join(", "))
  end

  def season_name(season)
    I18n.t("outfits.seasons.#{season.to_s.tr("-", "_").downcase}", default: season.to_s) if season.present?
  end

  # The weather is text the reader can edit: "Regn, 7°C", "cold and dry".
  def layer_for(weather, grouped)
    words = GarmentWords.english(weather)
    cold = words[/-?\d+(?=\s*°)/]&.to_i&.<(StyleAssistant::COLD_C)
    return unless cold || words.match?(/cold|rain|shower|thunder|snow|wind/)

    grouped["Outerwear"]&.first
  end

  def least_worn(items)
    items&.min_by { |item| item.times_worn.to_i }
  end
end
