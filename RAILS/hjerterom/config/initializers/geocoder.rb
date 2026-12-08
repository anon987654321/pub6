# frozen_string_literal: true

Geocoder.configure(
  lookup: :nominatim,
  timeout: 5,
  units: :km,
  cache: Rails.cache,
  cache_prefix: "geocoder:"
)

# Tests never reach the public geocoder; each test stubs the addresses it needs.
if Rails.env.test?
  Geocoder.configure(lookup: :test)
  Geocoder::Lookup::Test.set_default_stub([])
end
