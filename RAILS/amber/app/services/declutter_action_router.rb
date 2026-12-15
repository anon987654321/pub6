# frozen_string_literal: true

class DeclutterActionRouter
  def initialize(item)
    @item = item
  end

  def action
    score = @item.declutter_score
    recommendation = score[:recommendation]

    {
      recommendation: recommendation,
      destination: destination_for(recommendation),
      copy: I18n.t("advice.declutter.copy.#{recommendation}"),
      score:,
    }
  end

  private

  def destination_for(recommendation)
    case recommendation
    when "keep" then "active_wardrobe"
    when "wear_this_week" then "challenge"
    when "replace_gradually" then "replacement_watchlist"
    when "repair" then "repair_queue"
    when "sell" then "resale"
    when "donate" then donation_bucket
    when "sentimental_archive" then "memory_box"
    else "declutter_box"
    end
  end

  def donation_bucket
    return "winter_clothing_donation" if @item.category == "Outerwear"
    return "workwear_donation" if @item.occasions.include?("work")
    return "textile_recycling" if @item.lifecycle_state == "repair"

    "general_donation"
  end
end
