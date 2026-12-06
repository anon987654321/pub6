# frozen_string_literal: true

require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module App
  class Application < Rails::Application
    config.load_defaults 8.2

    config.assets.integrity_hash_algorithm = "sha256"

    # lib subdirectories that hold no reloadable Ruby belong in this list.
    config.autoload_lib(ignore: %w[assets tasks])

    # config/environments/*.rb is processed later and overrides this file.
    config.time_zone = "Europe/Oslo"
    config.i18n.default_locale = :nb
    config.i18n.available_locales = %i[nb en]
    config.i18n.fallbacks = { nb: :en }

    config.generators.system_tests = nil

    # The layout renders the shared icon sprite and Shared::UiHelper#icon reads
    # this same flag, so the two agree.
    config.x.icon_sprite = true

    # Empty keeps the canonical inline Caprasimo swoosh; a key from
    # AmberLogoHelper::VARIANT_ASSETS selects one of the reviewed plates.
    config.x.amber_logo_variant = ENV["AMBER_LOGO_VARIANT"]
  end
end
