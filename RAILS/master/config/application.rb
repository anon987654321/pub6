# frozen_string_literal: true

require_relative "boot"
require "rails"
require "action_controller/railtie"
require "rails/test_unit/railtie"

module MasterApp
  class Application < Rails::Application
    config.load_defaults 8.2
    # The shared runtime serves the exact face bytes to Rails and native preview.
    # No database, template rendering or separate asset pipeline is needed.
    config.api_only = true
    config.eager_load = Rails.env.production?
    config.public_file_server.enabled = false
    # The shared HTTP boundary checks the exact host on every request,
    # including the narrowly scoped loopback health and ingress routes.
    config.hosts.clear
    config.filter_parameters += %i[text token authorization]
    if Rails.env.production?
      config.log_level = :warn
      config.logger = ActiveSupport::Logger.new($stdout)
      config.secret_key_base = ENV.fetch("SECRET_KEY_BASE")
    end
    config.generators.system_tests = nil
  end
end
