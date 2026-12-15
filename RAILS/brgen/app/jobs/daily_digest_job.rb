# frozen_string_literal: true

class DailyDigestJob < ApplicationJob
  queue_as :bulk

  def perform
    ComposeNewsletterEditionJob.perform_now("daily") unless NewsletterEdition.for_today.exists?(kind: "daily")

    NewsletterEdition.for_today.unsent.where(kind: "daily").find_each(&:send_out!)
  end
end
