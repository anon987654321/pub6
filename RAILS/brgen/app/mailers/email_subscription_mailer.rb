# frozen_string_literal: true

class EmailSubscriptionMailer < ApplicationMailer
  # brgen.no is the one domain with working mail (MX, SPF, DKIM); a city host
  # in From would fail alignment and land in spam, so every city sends as it.
  default from: "Brgen <letters@brgen.no>"

  def confirm(sub)
    @sub = sub
    host = City.find_by(slug: sub.city)&.domain.presence || ENV.fetch("APP_HOST", "brgen.no")
    @confirm_url = confirm_email_subscription_url(token: sub.token, host:, protocol: "https")
    @preferences_url = email_subscription_url(token: sub.token, host:, protocol: "https")
    # The language they signed up in: the job that sends this runs in none.
    I18n.with_locale(sub.locale.presence || I18n.default_locale) do
      mail to: sub.email, subject: t("mailer.confirm_subscription")
    end
  end
end
