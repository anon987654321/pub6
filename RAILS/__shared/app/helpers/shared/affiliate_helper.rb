# frozen_string_literal: true

require "digest"

module Shared
  # Reading affiliate deals for a view, memoised for the request.
  #
  # Lifted out of brgen's ApplicationHelper with the rest of the affiliate stack,
  # so amber can render the same in-feed unit.
  #
  # The memo is not an optimisation detail, it is what makes the unit placeable.
  # The in-feed band renders once every Shared::FeedSlots::CADENCE posts, so one
  # home feed asked Shared::Affiliate.deals six times for the same rows and
  # query_budget_test caught it at 21 queries against a ceiling of 20. The
  # sidebar unit asks a seventh time with a different limit. Keyed by the
  # arguments, so the units stay independent of one another without re-querying.
  module AffiliateHelper
    # Kept for callers that already name the rhythm. The value lives in
    # Shared::FeedSlots, where Brgen and amber both read it.
    FEED_EVERY = Shared::FeedSlots::CADENCE
    WOLT_NOR_PROGRAM = "332863".freeze
    CATALOG_POOL_MAX = 120

    def affiliate_deals_for(category: nil, limit: 8)
      @affiliate_deals_cache ||= {}
      @affiliate_deals_cache[[ category, limit ]] ||= begin
        deals = if Rails.env.production?
          terms = Shared::Affiliate.catalog_terms if category == "fashion"
          tracked = affiliate_catalog_for(terms:, category: terms ? nil : category, limit:)
          amazon = Shared::Affiliate.stored_deals(category:, limit:, source: "amazon")
          (tracked + amazon.reject(&:placeholder)).first(limit)
        else
          Shared::Affiliate.stored_deals(category:, limit:)
        end
        deals = affiliate_placeholder_deals(category:, limit:) if deals.empty?
        deals.uniq(&:click_url)
      end
    end

    # One deterministic pool for every band on a page. The daily seed changes
    # the order tomorrow, not between readers, so the page stays cacheable and
    # two bands cannot pick the same product just because both started at the
    # top of the newest-first list.
    def affiliate_pool_for(category: nil, limit: 8, seed: Date.current.jd)
      @affiliate_pool_cache ||= {}
      @affiliate_pool_cache[[ category, limit, seed ]] ||=
        affiliate_deals_for(category:, limit:).shuffle(random: Random.new(seed))
    end

    def affiliate_inventory_version
      @affiliate_inventory_version ||= Shared::AffiliateProduct.inventory_version
    end

    # Until TradeDoubler approves the publisher, the feed still needs
    # something to render. These rows are flagged placeholder: true, so the
    # unit labels them as examples rather than payable offers.
    # Until TradeDoubler approves the publisher, the feed still needs
    # something to render. These rows are flagged placeholder: true, so the
    # unit labels them as examples rather than payable offers — and the
    # merchant name is demoted to a demo label too, so a familiar wordmark
    # cannot out-shout the example notice. Deal is a Data object, so the
    # override is a copy: the database rows keep their seeded merchants, and
    # only the rendered deal carries the label.
    def affiliate_placeholder_deals(category: nil, limit: 8)
      return [] unless Shared::AffiliateProduct.table_exists?

      Shared::AffiliateProduct.sellable
        .where(placeholder: true)
        .for_market(Shared::Affiliate.market)
        .for_category(category)
        .order(last_seen_at: :desc, external_id: :asc)
        .limit(limit)
        .map { |product| Shared::Affiliate.to_deal(product) }
        .map { |deal| deal.with(merchant: I18n.t("affiliate.example_merchant")) }
    rescue ActiveRecord::StatementInvalid => e
      # A broken schema must not render as an ordinary empty catalogue —
      # Shared::VisitCounting's reported-swallow idiom: the failure reaches
      # the log, the page still renders.
      Rails.logger.warn("[affiliate_placeholder] #{e.class}: #{e.message}")
      []
    end

    def affiliate_deals_digest(deals)
      parts = Array(deals).map do |deal|
        [ deal.click_url, deal.title, deal.description, deal.image_url,
          deal.price, deal.currency, deal.merchant, deal.source, deal.placeholder ].join("\u0000")
      end
      Digest::SHA256.hexdigest(parts.join("|"))
    end

    # New catalogue surfaces use approved, local inventory only.
    def affiliate_catalog_for(terms: nil, category: nil, limit: 6, program_id: nil)
      return [] unless affiliate_catalog_host? && Shared::AffiliateProduct.table_exists?

      scope = Shared::AffiliateProduct.sellable.real.tracked.where(
        source: "tradedoubler", market: Shared::Tradedoubler.market.to_s.upcase
      ).where(last_seen_at: 2.days.ago..Time.current).for_category(category)
      scope = affiliate_program_scope(scope, program_id)
      words = Array(terms).flat_map { |term| term.to_s.downcase.scan(/[[:alnum:]]{3,}/) }.uniq
      return [] if terms && words.empty?

      # A term match may reject most of the pool, so that path loads wider.
      # The feed path only needs enough distinct products for its bands.
      pool = terms ? [ limit.to_i * 6, 60 ].max : [ limit.to_i + 6, 12 ].max
      products = scope.reorder(last_seen_at: :desc, external_id: :asc)
                     .limit([ pool, CATALOG_POOL_MAX ].min).to_a
      if terms
        products = products.filter_map do |product|
          title = product.title.to_s.downcase.scan(/[[:alnum:]]{3,}/)
          score = (words & title).size
          [ product, score ] if score.positive?
        end.sort_by { |_, score| -score }.map(&:first)
      end
      products.first(limit).map do |product|
        deal = Shared::Affiliate.to_deal(product)
        affiliate_https_url?(deal.image_url) ? deal : deal.with(image_url: "")
      end
    end

    def affiliate_catalog_vouchers(limit: 8, program_id: nil)
      return [] unless affiliate_catalog_host? && Shared::AffiliateVoucher.table_exists?

      scope = Shared::AffiliateVoucher.live.where(
        source: "tradedoubler", market: Shared::Tradedoubler.market.to_s.upcase
      ).where(last_seen_at: 2.days.ago..Time.current)
      affiliate_program_scope(scope, program_id).order(ends_at: :asc).limit(Shared::AffiliateSnapshot::MAX_VOUCHERS)
        .select { |voucher| affiliate_tracking_url?(voucher.track_url) }.first(limit)
    end

    # Food referrals belong on Takeaway, not in the retail or wardrobe catalogue.
    def affiliate_program_scope(scope, program_id)
      return scope.where(program_id:) if program_id.present?

      scope.where.not(program_id: WOLT_NOR_PROGRAM).or(scope.where(program_id: nil))
    end

    def affiliate_catalog_host?
      Shared::Tradedoubler.publisher_site_id.to_s.match?(/\A\d+\z/) &&
        Shared::Tradedoubler.approved_host?(request.host)
    end

    def affiliate_tracking_url?(url)
      Shared::Tradedoubler.tracking_url?(url, site_id: Shared::Tradedoubler.publisher_site_id)
    end
    def affiliate_https_url?(url) = Shared::Tradedoubler.https_url?(url)

    # Amazon's current Associates licence restricts Product Advertising Content
    # on sites intended for mobile use unless Amazon has granted written approval.
    # Amber and brgen are deliberately mobile-first, so the link survives but
    # Amazon-supplied title/image/price content stays out until the operator
    # records that approval explicitly.
    def affiliate_product_content_allowed?(deal)
      return true unless deal.respond_to?(:source) && deal.source.to_s == "amazon"

      ENV["AMAZON_PRODUCT_CONTENT_MOBILE_APPROVED"] == "1"
    end

    def affiliate_program_label(deal)
      return "Amazon Associates" if deal.respond_to?(:source) && deal.source.to_s == "amazon"

      "TradeDoubler"
    end
  end
end
