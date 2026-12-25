# frozen_string_literal: true

module Partner
  # Public redirect: /p/:token → listing/store, recording a click for attribution.
  class ClicksController < ApplicationController
    allow_unauthenticated_access only: :show

    def show
      # program and store are read below, and strict loading refuses a lazy read.
      membership = Partner::Membership.includes(program: :store).find_by!(token: params[:token])
      listing = Marketplace::Listing.find_by(id: params[:listing_id]) if params[:listing_id].present?
      if listing && membership.program.store_id && listing.store_id != membership.program.store_id
        listing = nil
      end

      # A link preview, a crawler or a hover prefetch is nobody who clicked: it
      # still reaches the page, but earns no click, so a partner is not credited
      # for an unfurl and click counts stay honest.
      unless passive_request?
        digest = Partner::Click.digest_for(request.remote_ip, request.user_agent)
        Partner::Click.record!(
          membership: membership,
          visitor_digest: digest,
          listing: listing,
          user: Current.user
        )
      end

      # Both helpers return internal relative paths (Rails *_path helpers or the
      # "/listings/:id" / "/shops/:slug" fallbacks), never another host — so the
      # target is always same-origin. allow_other_host: true was therefore unused
      # and read to Brakeman as an open redirect (params-derived value + off-host
      # opt-out). Dropping it keeps the same behaviour and lets Rails' default
      # host guard reject anything that somehow resolves off-site.
      target = if listing
                 marketplace_listing_url_for(listing)
      else
                 marketplace_store_url_for(membership.program.store)
      end
      redirect_to target
    end

    private

    def marketplace_listing_url_for(listing)
      if respond_to?(:marketplace)
        marketplace.listing_path(listing)
      else
        "/listings/#{listing.id}"
      end
    rescue StandardError => e
      Rails.logger.warn("partner click: marketplace listing path fell back: #{e.class}: #{e.message}")
      "/listings/#{listing.id}"
    end

    def marketplace_store_url_for(store)
      if respond_to?(:marketplace)
        marketplace.shop_path(store.slug)
      else
        "/shops/#{store.slug}"
      end
    rescue StandardError => e
      Rails.logger.warn("partner click: marketplace shop path fell back: #{e.class}: #{e.message}")
      "/shops/#{store.slug}"
    end
  end
end
