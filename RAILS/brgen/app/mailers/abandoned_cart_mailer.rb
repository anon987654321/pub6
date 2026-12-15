# frozen_string_literal: true

class AbandonedCartMailer < ApplicationMailer
  default from: "Brgen <letters@brgen.no>"

  def reminder(checkout)
    @user = checkout.user
    @checkout = checkout
    @orders = Marketplace::Order.strict_loading(false)
                           .where(marketplace_checkout_id: checkout.id)
                           .includes(:listing, :variant)
    @cart_url = cart_url_for(@user)
    if (subscription = EmailSubscription.find_by(email: @user.email_address))
      @preferences_url = email_subscription_url(token: subscription.token, host: mail_host, protocol: "https")
    end
    I18n.with_locale(@user.reading_locale) do
      mail to: @user.email_address, subject: I18n.t("mailer.abandoned_cart_subject", count: @orders.size)
    end
  end

  private

  # The cart belongs to the marketplace engine, on the buyer's city
  # marketplace host; the main app has no cart route of its own.
  def cart_url_for(user)
    domain = City.where(id: user.city_id).pick(:domain).presence || mail_host
    subdomain = Brgen::DomainRegistry::ENTRIES_BY_DOMAIN[domain]&.marketplace_subdomain || "marketplace"
    marketplace.cart_url(host: domain, subdomain:, protocol: "https")
  end

  def mail_host
    ENV.fetch("APP_HOST", "brgen.no")
  end
end
