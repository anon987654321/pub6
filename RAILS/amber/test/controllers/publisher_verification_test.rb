# frozen_string_literal: true

require "test_helper"

class PublisherVerificationTest < ActionDispatch::IntegrationTest
  test "registered Amber proof renders without an affiliate token" do
    host! "amber.nu"
    previous = ENV.delete("SITE_VERIFICATION")
    SiteVerification.reload!

    get root_path

    assert_response :success
    assert_select 'head meta[name="tradedoubler-site-verification"][content="3515359"]'
    assert_select ".site_verify_id strong", text: "3515359"
    assert_includes response.body, "<!-- TradeDoubler site verification 3515359 -->"
    refute_includes response.body, "3515357"
  ensure
    ENV["SITE_VERIFICATION"] = previous
    SiteVerification.reload!
  end
end
