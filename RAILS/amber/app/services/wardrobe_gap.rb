# frozen_string_literal: true

class WardrobeGap
  ESSENTIALS = {
    "Tops" => 5,
    "Bottoms" => 3,
    "Shoes" => 2,
    "Outerwear" => 1,
    "Accessories" => 2,
  }.freeze

  # `key` names the locale entry under `gaps.connectors`; the display name is
  # translated rather than baked in, because these reasons render beside
  # translated chrome on the Shop smarter page.
  CONNECTORS = [
    { key: :neutral_top, category: "Tops", colors: %w[white black navy grey beige] },
    { key: :dark_bottom, category: "Bottoms", colors: %w[black navy denim charcoal] },
    { key: :weather_layer, category: "Outerwear", colors: %w[black navy beige olive] },
    { key: :versatile_shoe, category: "Shoes", colors: %w[black white brown] },
  ].freeze

  def initialize(user)
    @user = user
  end

  def gaps
    ESSENTIALS.filter_map do |category, minimum|
      count = owned.by_category(category).count
      next if count >= minimum

      {
        kind: "category_minimum",
        key: "category:#{category}",
        category: category,
        owned: count,
        target: minimum,
        missing: minimum - count,
        reason: I18n.t("gaps.category_minimum", count: minimum, category: Item.category_name(category)),
      }
    end + connector_gaps
  end

  # One standing recommendation per gap, and none for a gap since filled. A gap
  # is known by its key: matched on its sentence, a reworded or translated
  # reason was a second recommendation beside the first.
  def create_recommendations!
    standing = @user.recommendations.active.where(kind: "purchase_gap").index_by { |row| row.metadata.to_h["key"] }
    current = gaps.index_by { |gap| gap[:key] }
    current.each do |key, gap|
      row = standing[key] || @user.recommendations.build(kind: "purchase_gap")
      row.update!(reason: gap[:reason], score: gap.fetch(:missing, 1).to_f, metadata: gap)
    end
    filled = standing.except(*current.keys).values
    Recommendation.where(id: filled.map(&:id)).update_all(dismissed_at: Time.current) if filled.any?
  end

  private

  # Not what was sold or given away: a coat that left is a gap again.
  def owned = @user.items.active_wardrobe

  def connector_gaps
    CONNECTORS.filter_map do |connector|
      key, category, colours = connector.values_at(:key, :category, :colors)
      next if connector_colour_present?(category:, colours:)

      label = I18n.t("gaps.connectors.#{key}")
      {
        kind: "connector",
        key: "connector:#{key}",
        category:,
        name: label,
        reason: I18n.t("gaps.connector", name: label),
      }
    end
  end

  # A connector matters when the wardrobe holds no item in its category
  # wearing one of the colours that bridge between clothing groups.
  def connector_colour_present?(category:, colours:)
    owned.by_category(category).any? do |item|
      GarmentWords.english(item.color).split.intersect?(colours)
    end
  end
end
