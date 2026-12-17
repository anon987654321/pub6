# frozen_string_literal: true

require "test_helper"

# TRYM is Radio's second view: one source in STUDIO/dilla, framed by Radio alone.
class RadioStudioTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    ActsAsTenant.current_tenant = City.find_by!(domain: "brgen.no")
    host! "playlist.brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the front offers TRYM without fetching it, and the studio opens on it" do
    get "/"
    assert_select ".radio_studio[hidden] iframe[data-src='/studio/machine']:not([src])"
    assert_select "button[data-action='click->radio-tunnel#playStudio']"

    get "/studio"
    assert_response :success
    assert_select ".radio_studio:not([hidden])"
    assert_select "[data-radio-tunnel-auto-start-value=false]"
  end

  test "the machine is the studio's own page, framed only by Radio" do
    get "/studio/machine"
    assert_response :success
    assert_equal "text/html", response.media_type
    assert_includes response.body, "TRYM3000"
    policy = response.headers["Content-Security-Policy"]
    assert_includes policy, "frame-ancestors 'self'"
    assert_not_includes policy, "https:"
    assert_equal "noindex", response.headers["X-Robots-Tag"]

    get "/data/dilla.json"
    assert_response :success
    assert response.parsed_body.key?("tonejs_profiles")
  end

  test "no other Brgen site serves the machine" do
    host! "brgen.no"
    get "/studio/machine"
    assert_response :not_found
  end
end
