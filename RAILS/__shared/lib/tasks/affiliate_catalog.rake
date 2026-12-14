# frozen_string_literal: true

namespace :affiliate do
  namespace :catalog do
    desc "Refresh and export Tradedoubler inventory off the production host"
    task export: :environment do
      abort "Set AFFILIATE_IMPORT_OFF_HOST=1 on the import machine" unless ENV["AFFILIATE_IMPORT_OFF_HOST"] == "1"
      require File.join(ENV.fetch("PUB6_ROOT", Rails.root.join("../..").to_s), "MASTER/lib/master/production_host")
      abort "Production host: catalogue export prohibited" if Master::ProductionHost.detected?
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
      path = ENV.fetch("AFFILIATE_SNAPSHOT")
      counts = if path == "-"
        Shared::AffiliateSnapshot.load_bytes!($stdin.read(Shared::AffiliateSnapshot::MAX_BYTES + 1))
      else
        Shared::AffiliateSnapshot.load!(path)
      end
      puts "catalogue0: PASS products: #{counts.fetch(:products)} vouchers: #{counts.fetch(:vouchers)}"
    end
  end
end
