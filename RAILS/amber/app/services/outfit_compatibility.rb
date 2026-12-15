# frozen_string_literal: true

class OutfitCompatibility
  OCCASION_WEIGHTS = {
    "work" => 0.72,
    "formal" => 0.85,
    "gym" => 0.18,
    "date" => 0.65,
    "travel" => 0.45,
    "casual" => 0.35,
  }.freeze

  # GarmentTaxonomy describes what a material suits, not one exclusive forecast
  # label. Wool is useful in cold weather, cotton can be a mild-weather layer,
  # and leather footwear is not automatically wrong just because it is cold.
  WEATHER_FIT_COMPATIBILITY = {
    "cold" => %w[cold mild dry all_weather],
    "warm" => %w[warm mild dry all_weather],
    "rain" => %w[rain all_weather],
    "dry" => %w[dry cold mild warm all_weather],
  }.freeze

  def initialize(user)
    @user = user
  end

  def score(outfit, occasion: nil, weather: nil)
    score_items(outfit.items.to_a, occasion:, weather:)
  end

  # Score a proposed combination without persisting an Outfit. The daily
  # assistant can compare candidate combinations while remaining read-only.
  def score_items(items, occasion: nil, weather: nil)
    items = Array(items)
    return 0.0 if items.empty?

    average(components(items, occasion:, weather:))
  end

  def explain(outfit, occasion: nil, weather: nil)
    items = outfit.items.to_a
    scores = components(items, occasion:, weather:)
    scores.merge(overall: average(scores))
  end

  private

  def components(items, occasion:, weather:)
    return %i[category_balance color_balance occasion_fit weather_fit preference_fit].to_h { |key| [ key, 0.0 ] } if items.empty?

    {
      category_balance: category_balance(items),
      color_balance: color_balance(items),
      occasion_fit: occasion_fit(items, occasion),
      weather_fit: weather_fit(items, weather),
      preference_fit: preference_fit(items),
    }
  end

  def average(scores)
    (scores.values.sum / scores.size).round(3)
  end

  def category_balance(items)
    categories = items.map(&:category).compact
    required = %w[Tops Bottoms Shoes]
    dress_covers_separates = categories.include?("Dresses")
    coverage = required.count do |category|
      categories.include?(category) || (dress_covers_separates && %w[Tops Bottoms].include?(category))
    end / required.size.to_f
    [ coverage, 1.0 ].min
  end

  def color_balance(items)
    colors = items.map(&:color).compact_blank.map(&:downcase)
    return 0.5 if colors.empty?
    unique = colors.uniq.size
    return 0.9 if unique <= 3
    return 0.7 if unique == 4

    0.45
  end

  def occasion_fit(items, occasion)
    return 0.7 if occasion.blank?
    desired = OCCASION_WEIGHTS.fetch(GarmentWords.occasion(occasion), 0.5)
    avg = items.sum { |item| GarmentTaxonomy.formality_score(item) } / items.size.to_f
    (1.0 - (desired - avg).abs).clamp(0.0, 1.0)
  end

  def weather_fit(items, weather)
    return 0.75 if weather.blank?

    fits = WEATHER_FIT_COMPATIBILITY[weather.to_s.downcase]
    return 0.75 unless fits

    matches = items.count { |item| fits.include?(GarmentTaxonomy.weather_fit(item)) }
    matches / items.size.to_f
  end

  def preference_fit(items)
    preferences = @user.style_preferences.to_a
    return 0.7 if preferences.empty?

    text = items.map(&:embedding_text).join(" ").downcase
    total_weight = preferences.sum { |preference| preference.weight.to_f.abs }
    return 0.7 if total_weight.zero?

    score = preferences.sum do |preference|
      next 0.0 unless text.include?(preference.name.to_s.downcase)

      magnitude = preference.weight.to_f.abs
      preference.avoid? ? -magnitude : magnitude
    end

    ((score / total_weight) + 0.5).clamp(0.0, 1.0)
  end
end
