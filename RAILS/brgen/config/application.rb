# frozen_string_literal: true

require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "action_cable/engine"

Bundler.require(*Rails.groups)
require_relative "../lib/brgen/locale_bridge"
require_relative "../app/lib/fediverse/inbox_body_limit"

module App
  class Application < Rails::Application
    config.load_defaults 8.2

    config.assets.integrity_hash_algorithm = "sha256"

    config.autoload_lib(ignore: %w[assets tasks])

    config.middleware.insert_before 0, Fediverse::InboxBodyLimit

    # Draw icons from one <symbol> sprite rather than inlining the paths at every
    # call site: the feed renders 147 icons from 22 shapes, so the sprite saves
    # ~30KB on the homepage. Shared::UiHelper#icon_sprite? owns the mechanism.
    config.x.icon_sprite = true

    # The new-stream form and its create answer 404 while this is false: vm23
    # runs no media server, so a saved stream has nothing to broadcast to.
    config.x.tv_live_streaming = false

    config.time_zone = "Europe/Oslo"
    config.i18n.default_locale = :nb
    # Only fully translated locales ship; Brgen::LocaleBridge holds why.
    config.i18n.available_locales = %i[nb en]
    config.i18n.fallbacks = Brgen::LocaleBridge.fallbacks_map

    config.generators.system_tests = nil

    # `bin/rails test` must mean what CI means. Rails globs test/**/*_test.rb
    # from the app root and never reaches engines/*/test, so the local command
    # was the weaker one and reported green on trees the VPS check failed. ||=
    # so an explicit DEFAULT_TEST on the command line still wins.
    if Rails.env.test?
      require File.expand_path("../../__shared/config/test_scope", __dir__)
      ENV["DEFAULT_TEST"] ||= Pub5TestScope::GLOB
      ENV["DEFAULT_TEST_EXCLUDE"] ||= Pub5TestScope::EXCLUDE
    end
  end
end
