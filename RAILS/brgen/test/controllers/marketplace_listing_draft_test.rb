# frozen_string_literal: true

require "test_helper"

# The listing stepper keeps one draft affordance on every step, not only on
# the review step: composition is an interrupted activity, and a poster who
# bails at the photos step still asked to keep the work (posting-flows
# council, F5, the explicit-button half).
class MarketplaceListingDraftTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    @lister = User.strict_loading(false).create!(
      email_address: "draft_lister@brgen.no", password: "password123",
      username: "draft_lister", guest: false
    )
    ActsAsTenant.current_tenant = @city
  end
  teardown { ActsAsTenant.current_tenant = nil }

  test "every step of the listing form carries the save-draft button and its own status line" do
    host! "brgen.no"
    post session_path, params: { email_address: @lister.email_address, password: "password123" }
    host! "markedsplass.brgen.no"

    get marketplace.new_listing_path(kind: "goods")
    assert_response :success

    steps = %w[photos details location review].size
    # The button is one per step; the status line is one per step, so the
    # confirmation appears where the poster is rather than on the review step.
    assert_equal steps, response.body.scan("listing-form#saveDraft").size
    assert_equal steps, response.body.scan('data-listing-form-target="draftStatus"').size
    assert_includes response.body, I18n.t("marketplace.save_draft")
  end
end
