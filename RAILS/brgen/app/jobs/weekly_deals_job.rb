# frozen_string_literal: true

class WeeklyDealsJob < ApplicationJob
  queue_as :bulk

  def perform
    unless NewsletterEdition.for_today.exists?(kind: "weekly_deals")
      ComposeNewsletterEditionJob.perform_now("weekly_deals")
    end

    NewsletterEdition.for_today.unsent.where(kind: "weekly_deals").find_each(&:send_out!)
  end
end
