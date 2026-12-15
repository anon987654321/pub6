# frozen_string_literal: true

# What amber answers with when there is no model to ask.
#
# OPENROUTER_API_KEY is unset on most machines and on vm23 by default, so these
# are not an edge case — they are what the wardrobe pages render most of the
# time, and `available?` being false has to stay a working product rather than
# an error state. Split out of wardrobe_ai.rb when that file passed its
# file-length ceiling, along the seam that was already there: everything here
# is deterministic Ruby over the user's own items, and everything left in
# WardrobeAi either calls a model or decides whether it can.
#
# Included rather than extracted to an object: these read `user` and the item
# scopes off the instance, and threading those through a collaborator would buy
# indirection and nothing else. They stay private to WardrobeAi.
class WardrobeAi
  module Offline
    private

    def fallback_response(prompt)
      return { "outfits" => [] } if prompt.include?("outfit combinations")
      return { "items" => [], "gap_items" => [] } if prompt.include?("capsule wardrobe")
      return {} unless prompt.include?("matching:")

      { "item_ids" => [], "explanation" => I18n.t("amber.ai.search_unavailable") }
    end

    def heuristic_joy(item)
      worn = item.times_worn.to_i
      joy = if item.spark_joy == true
        true
      elsif item.spark_joy == false
        false
      else
        worn >= 3 || item.life_phase == "current"
      end
      {
        "sparks_joy" => joy,
        "reason" => I18n.t("advice.joy.#{joy ? "keep" : "release"}_reason"),
        "suggestion" => I18n.t("advice.joy.#{joy ? "keep" : "release"}_suggestion"),
        "source" => "heuristic",
      }
    end

    def offline_capsule
      built = CapsuleBuilder.new(@user).build
      explained = CapsuleBuilder.new(@user).explain(built)
      keep_ids = built.map(&:id)
      items = @user.items.active_wardrobe.map do |item|
        decision = if keep_ids.include?(item.id)
          "keep"
        elsif item.spark_joy == false || item.underused?
          "consider"
        else
          "keep"
        end
        reason = explained.find { |row| row[:id] == item.id }&.dig(:reason) || I18n.t("advice.capsule.outside")
        { "id" => item.id, "title" => item.title, "decision" => decision, "reason" => reason }
      end
      gaps = WardrobeGap.new(@user).gaps.map { |g|
        g[:reason].presence || I18n.t("advice.capsule.gap", count: g[:missing], category: Item.category_name(g[:category]))
      }
      { "items" => items, "gap_items" => gaps, "source" => "capsule_builder" }
    end

    def offline_palette
      colors = @user.items.where.not(color: [ nil, "" ]).pluck(:color).reject { |color| color.start_with?("#") }
      common = colors.map(&:downcase).tally.sort_by { |color, count| [ -count, color ] }.map(&:first)
      {
        "palette" => common.first(6).join(", ").presence || I18n.t("advice.palette.unknown"),
        "season_type" => I18n.t("advice.palette.unclassified"),
        "harmonious" => common.first(5),
        "clashing" => [],
        "suggestions" => [ I18n.t("advice.palette.tag_colors"), I18n.t("advice.palette.photos") ],
        "source" => "heuristic",
      }
    end

    def offline_search(query)
      q = query.to_s.strip.downcase
      return { "item_ids" => [], "explanation" => I18n.t("advice.search.empty"), "source" => "heuristic" } if q.blank?

      tokens = q.split(/\s+/).reject(&:blank?)
      matched = @user.items.select do |item|
        hay = GarmentWords.english([ item.title, item.category, item.category_name, item.color, item.brand,
                                     item.material, item.occasion_tags, item.season ].join(" "))
        tokens.any? { |token| hay.include?(token) }
      end
      {
        "item_ids" => matched.map(&:id),
        "explanation" => I18n.t("advice.search.matches", count: matched.size),
        "source" => "heuristic",
      }
    end

    def rule_based_outfits(items, occasion: nil, season: nil)
      return [] if items.blank?

      grouped = items.group_by(&:category)
      picks = [
        grouped["Tops"]&.first || grouped["Dresses"]&.first,
        grouped["Bottoms"]&.first,
        grouped["Shoes"]&.first,
      ].compact
      return [] if picks.size < 2

      [ {
        "name" => [ occasion, season, I18n.t("advice.outfit.name") ].compact_blank.join(" · "),
        "items" => picks.map(&:title),
        "item_ids" => picks.map(&:id),
        "description" => I18n.t("advice.outfit.description"),
        "source" => "rule",
      } ]
    end
  end
end
