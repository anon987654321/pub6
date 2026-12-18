# frozen_string_literal: true

require "json"
require "time"
require "tempfile"

module Shared
  # A small publisher-specific catalogue, prepared away from the production host.
  # Loading never contacts an affiliate network or changes the original freshness.
  module AffiliateSnapshot
    MAX_BYTES = 4 * 1024 * 1024
    PRODUCTS = %w[
      external_id title description merchant program_id price_cents currency
      image_url click_url category in_stock last_seen_at
    ].freeze
    VOUCHERS = %w[
      external_id program_id program_name code title short_description description
      voucher_type_id track_url landing_url discount_amount percentage
      site_specific exclusive currency starts_at ends_at last_seen_at
    ].freeze
    MAX_PRODUCTS = 500
    MAX_VOUCHERS = 100

    module_function

    def identity
      site_id = Tradedoubler.publisher_site_id
      hosts = Tradedoubler.approved_hosts
      market = Tradedoubler.market.to_s.upcase
      raise ArgumentError, "publisher site ID, exact approved hosts and market required" unless
        site_id.to_s.match?(/\A\d+\z/) && hosts.any? && market.match?(/\A[A-Z]{2}\z/)

      { "version" => 1, "site_id" => site_id.to_s, "hosts" => hosts, "market" => market }
    end

    def export!(path)
      metadata = identity
      products = rows(AffiliateProduct.sellable.real.tracked, PRODUCTS, MAX_PRODUCTS, "click_url")
      vouchers = rows(AffiliateVoucher.live, VOUCHERS, MAX_VOUCHERS, "track_url")
      raise ArgumentError, "no fresh tracked inventory" if products.empty? && vouchers.empty?

      payload = JSON.generate(metadata.merge("products" => products, "vouchers" => vouchers))
      raise ArgumentError, "snapshot exceeds size limit" if payload.bytesize > MAX_BYTES

      Tempfile.create("affiliate-catalogue", File.dirname(File.expand_path(path))) do |file|
        file.write(payload)
        file.flush
        file.fsync
        File.rename(file.path, path)
      end
      { products: products.size, vouchers: vouchers.size }
    end

    def load!(path)
      raw = File.open(path, "rb") { |file| file.read(MAX_BYTES + 1) }
      load_bytes!(raw)
    end

    def load_bytes!(raw)
      metadata = identity
      raise ArgumentError, "snapshot missing or too large" if raw.nil? || raw.bytesize > MAX_BYTES

      payload = JSON.parse(raw)
      unless payload.is_a?(Hash) && payload.slice(*metadata.keys) == metadata
        raise ArgumentError, "snapshot publisher mismatch"
      end

      products = checked_rows(payload.fetch("products"), PRODUCTS, MAX_PRODUCTS, "click_url")
      vouchers = checked_rows(payload.fetch("vouchers"), VOUCHERS, MAX_VOUCHERS, "track_url")
      raise ArgumentError, "empty snapshot" if products.empty? && vouchers.empty?

      ApplicationRecord.transaction do
        {
          # The export refused every row whose click URL was not a tracked
          # TradeDoubler URL, so loading the snapshot is the proof. Persist it
          # rather than asking the read path to parse the same URLs again.
          products: upsert(
            AffiliateProduct,
            products.map { |row| row.merge("placeholder" => false, "tracked" => true) },
            metadata
          ),
          vouchers: upsert(AffiliateVoucher, vouchers, metadata),
        }
      end
    end

    def rows(scope, fields, limit, link)
      scope.where(source: "tradedoubler", market: identity.fetch("market"), last_seen_at: 2.days.ago..Time.current)
           .reorder(last_seen_at: :desc, external_id: :asc).limit(limit)
           .filter_map do |record|
        row = record.attributes.slice(*fields).as_json
        row[link] = Tradedoubler.secure_tracking_url(row[link])
        row if Tradedoubler.tracking_url?(row[link], site_id: identity.fetch("site_id"))
      end
    end

    def checked_rows(list, fields, limit, link)
      raise ArgumentError, "invalid catalogue rows" unless list.is_a?(Array) && list.size <= limit

      ids = []
      list.each do |row|
        title_limit = link == "track_url" ? 120 : 300
        valid = row.is_a?(Hash) && row.keys.sort == fields.sort &&
          row["external_id"].is_a?(String) && row["external_id"].present? && row["external_id"].size <= 128 &&
          row["title"].is_a?(String) && row["title"].present? && row["title"].size <= title_limit &&
          row[link].is_a?(String) && row[link].size <= 2_000 &&
          Tradedoubler.tracking_url?(row[link], site_id: identity.fetch("site_id")) &&
          row["last_seen_at"].is_a?(String) && Time.iso8601(row["last_seen_at"]).between?(2.days.ago, Time.current)
        raise ArgumentError, "invalid or stale catalogue row" unless valid && valid_attributes?(row, link)

        ids << row["external_id"]
      end
      raise ArgumentError, "duplicate catalogue IDs" unless ids.uniq.size == ids.size

      list
    end

    def valid_attributes?(row, link)
      if link == "click_url"
        price = row["price_cents"]
        return false unless price.nil? || (price.is_a?(Integer) && price >= 0)
        return false unless row["in_stock"] == true
      else
        return false unless AffiliateVoucher::TYPES.key?(row["voucher_type_id"])
        boolean = [ true, false, nil ]
        return false unless %w[percentage site_specific exclusive].all? { |key| boolean.include?(row[key]) }
      end
      row.values.all? do |value|
        value.nil? || value.is_a?(String) || value.is_a?(Numeric) || value == true || value == false
      end
    end

    def upsert(model, rows, metadata)
      return 0 if rows.empty?

      existing = model.where(source: "tradedoubler", external_id: rows.map { |row| row.fetch("external_id") })
                      .pluck(:external_id, :last_seen_at, :market).to_h { |id, seen, market| [ id, [ seen, market ] ] }
      market = metadata.fetch("market")
      records = rows.filter_map do |row|
        seen, old_market = existing[row.fetch("external_id")]
        raise ArgumentError, "catalogue ID belongs to another market" if old_market.present? && old_market != market
        next if seen && seen > Time.iso8601(row.fetch("last_seen_at"))

        row.merge("source" => "tradedoubler", "market" => market)
      end
      records.each_slice(100) do |batch|
        model.upsert_all(batch, unique_by: %i[source external_id], record_timestamps: true)
      end
      records.size
    end
  end
end
