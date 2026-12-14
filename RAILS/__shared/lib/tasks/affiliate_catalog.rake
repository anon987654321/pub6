# frozen_string_literal: true

namespace :affiliate do
  namespace :catalog do
    desc "Refresh and export Tradedoubler inventory off the production host"
    task export: :environment do
      abort "Set AFFILIATE_IMPORT_OFF_HOST=1 on the import machine" unless ENV["AFFILIATE_IMPORT_OFF_HOST"] == "1"
      Shared::AffiliateSnapshot.identity
      abort "Configure the publisher PRODUCTS token" unless Shared::Tradedoubler.configured?
      abort "Snapshot export requires search mode to refresh last-seen evidence" unless Shared::Tradedoubler.import_mode == "search"
      products = Shared::Tradedoubler.import!
      vouchers = Shared::Tradedoubler.import_vouchers!
      abort "No feed rows imported; previous snapshot retained" if products.zero? && vouchers.zero?

      puts Shared::AffiliateSnapshot.export!(ENV.fetch("AFFILIATE_SNAPSHOT")).inspect
    end

    desc "Load a bounded publisher catalogue snapshot without a network request"
    task load: :environment do
      puts Shared::AffiliateSnapshot.load!(ENV.fetch("AFFILIATE_SNAPSHOT")).inspect
    end
  end
end
