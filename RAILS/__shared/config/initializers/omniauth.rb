# frozen_string_literal: true

%w[vipps bankid].each do |strategy|
  path = Shared::Engine.root.join("lib/omniauth/strategies/#{strategy}.rb")
  require path.to_s if File.exist?(path)
end

Rails.application.config.x.oauth_provider_slugs = []
# POST only. shared/_oauth_links renders every provider with button_to.
OmniAuth.config.allowed_request_methods = %i[post]
OmniAuth.config.silence_get_warning = true

# A provider registers only when both credentials are present, so an app without
# them shows no button that cannot work; the slug list is what the views render.
register_provider = lambda do |builder, name, client_id:, client_secret:, **options|
  id = ENV[client_id].presence
  secret = ENV[client_secret].presence
  return unless id && secret

  builder.provider name, id, secret, options
  Rails.application.config.x.oauth_provider_slugs << name.to_s
rescue LoadError, NameError, NoMethodError => error
  Rails.logger.warn("omniauth provider #{name} unavailable: #{error.class}: #{error.message}")
end

Rails.application.config.middleware.use OmniAuth::Builder do
  register_provider.call(self, :google_oauth2,
    client_id: "GOOGLE_CLIENT_ID", client_secret: "GOOGLE_CLIENT_SECRET",
    scope: "email,profile", prompt: "select_account")
  register_provider.call(self, :facebook,
    client_id: "FACEBOOK_CLIENT_ID", client_secret: "FACEBOOK_CLIENT_SECRET",
    scope: "email,public_profile")
  register_provider.call(self, :vipps,
    client_id: "VIPPS_CLIENT_ID", client_secret: "VIPPS_CLIENT_SECRET",
    scope: "openid email name phoneNumber")

  bankid_environment = ENV.fetch("BANKID_OIDC_ENV", "production").downcase
  if %w[production current].include?(bankid_environment)
    register_provider.call(self, :bankid,
      client_id: "BANKID_CLIENT_ID", client_secret: "BANKID_CLIENT_SECRET",
      scope: "openid profile", environment: bankid_environment)
  else
    Rails.logger.warn("omniauth provider bankid unavailable: BANKID_OIDC_ENV must be production or current")
  end
end
