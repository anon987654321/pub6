# frozen_string_literal: true

require "active_support/core_ext/integer/time"
require_relative "../trym_site"
require File.expand_path("../../../__shared/config/environments/production_baseline.rb", __dir__)

Rails.application.configure do
  apply_production_baseline(config,
    hosts: [ "amber.nu", "www.amber.nu", "trym.amber.nu" ],
    mailer_host: "amber.nu",
    vapid_note: "AN106: VAPID keys in /etc/master.env when enabling push")

  config.middleware.insert_before 0, TrymSite, Rails.root.join("trym_public")
end
