# frozen_string_literal: true

# One manual step after a ports-tree import: tell IndexNow which port pages
# changed so Bing, Yandex, Seznam and Naver recrawl them. Google ignores
# IndexNow; its sitemap goes to Search Console instead.
#
#   INDEXNOW_KEY=... bin/rails indexnow:submit
#   INDEXNOW_HOURS=6 INDEXNOW_KEY=... bin/rails indexnow:submit
namespace :indexnow do
  desc "Submit port pages changed in the last INDEXNOW_HOURS (default 24) to IndexNow"
  task submit: :environment do
    abort "Set INDEXNOW_KEY to 8-128 chars of A-Za-z0-9-." unless Shared::IndexNow.enabled?

    host = ENV.fetch("INDEXNOW_HOST", "bsdports.org")
    hours = Integer(ENV.fetch("INDEXNOW_HOURS", "24"))
    ports = Port.where(updated_at: hours.hours.ago..)
                .order(:id)
                .limit(Shared::IndexNow::MAX_URLS)

    urls = ports.map do |port|
      Rails.application.routes.url_helpers.port_url(port, host: host, protocol: "https")
    end
    result = Shared::IndexNow.submit(host: host, urls: urls)

    puts "IndexNow #{result[:status]} for #{urls.size} URLs#{": #{result[:reason]}" if result[:reason]}"
    exit 1 if result[:status].is_a?(Integer) && result[:status] >= 400
  end
end
