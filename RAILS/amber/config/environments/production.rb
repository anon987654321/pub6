# frozen_string_literal: true

require "active_support/core_ext/integer/time"
require File.expand_path("../../../__shared/config/environments/production_baseline.rb", __dir__)

Rails.application.configure do
  apply_production_baseline(config,
    # Keep the existing canonical origin while accepting the new domain.
    hosts: [ "amberapp.art", "www.amberapp.art", "amber.nu", "www.amber.nu" ],
    mailer_host: "amberapp.art",
    vapid_note: "AN106: VAPID keys in /etc/master.env when enabling push")
end
