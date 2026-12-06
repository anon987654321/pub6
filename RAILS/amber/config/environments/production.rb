# frozen_string_literal: true

require "active_support/core_ext/integer/time"
require File.expand_path("../../../__shared/config/environments/production_baseline.rb", __dir__)

Rails.application.configure do
  apply_production_baseline(config,
    # amberapp.art and its www name are the only hosts accepted here, and the
    # only ones relayd forwards to amber.
    hosts: [ "amberapp.art", "www.amberapp.art" ],
    mailer_host: "amberapp.art",
    # The app process reads /etc/amber.env (rc.d/amber); VAPID is per app.
    vapid_note: "AN106: VAPID keys in /etc/amber.env when enabling push")
end
