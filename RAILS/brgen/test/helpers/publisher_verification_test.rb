# frozen_string_literal: true

require "test_helper"

# TradeDoubler's local publisher team verifies site ownership by loading a page
# that displays the account's Site ID, alongside a visible contact email and a
# reachable cookie policy (support thread, 2026-08-07). Those three things are
# an external dependency on our markup: if a refactor drops them, nothing else
# in the suite notices and the next verification attempt fails for a reason no
# check reports.
class PublisherVerificationTest < ActionDispatch::IntegrationTest
  # brgen routes through Brgen::DomainRegistry, so an integration request with
  # no host is "Unknown host", not the front page.
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    host! "brgen.no"
    SiteVerification.reload!
  end

  teardown do
    SiteVerification.reload!
  end

  def with_env(vars)
    old = vars.keys.to_h { |k| [ k, ENV[k] ] }
    vars.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    SiteVerification.reload!
    yield
  ensure
    old.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    SiteVerification.reload!
  end

  test "privacy terms and cookies are public" do
    %w[/privacy /terms /cookies].each do |path|
      get path
      assert_response :success, path
      assert_includes response.body, "legal_prose"
    end
  end

  test "the site id and contact email render on the front page for a signed-out visitor" do
    with_env("SITE_VERIFICATION" => "brgen.no:tradedoubler=24680", "SITE_CONTACT_EMAIL" => "verify@example.test") do
      get root_path

      assert_response :success
      assert_select "footer.site_legal" do
        assert_select ".site_verify_id strong", text: "24680",
                      body: "the publisher team reads the Site ID off this page while signed out"
        assert_select ".site_verify_contact a[href=?]", "mailto:verify@example.test"
      end
    end
  end

  # The token is issued after approval; this block is what gets you approved.
  # Gating it on the token would hide it for exactly as long as it is needed.
  test "the site id does not depend on TRADEDOUBLER_TOKEN being present" do
    with_env("SITE_VERIFICATION" => "brgen.no:tradedoubler=24680", "TRADEDOUBLER_TOKEN" => nil) do
      get root_path

      assert_select ".site_verify_id strong", text: "24680"
    end
  end

  test "the verification comment and meta tag belong to the requested host" do
    with_env("SITE_VERIFICATION" => "brgen.no:tradedoubler=123456;oshlo.no:tradedoubler=654321") do
      SiteVerification.reload!
      get root_path

      assert_response :success
      assert_select 'head meta[name="tradedoubler-site-verification"][content="123456"]'
      assert_includes response.body, "<!-- TradeDoubler site verification 123456 -->"
      refute_includes response.body, "<!-- TradeDoubler site verification 654321 -->"
    end
  ensure
    SiteVerification.reload!
  end

  test "registered Brgen proof is present without environment configuration" do
    with_env("SITE_VERIFICATION" => nil, "TRADEDOUBLER_SITE_ID" => nil, "TRADEDOUBLER_TOKEN" => nil) do
      get root_path

      assert_response :success
      assert_select 'head meta[name="tradedoubler-site-verification"][content="3515357"]'
      assert_select ".site_verify_id strong", text: "3515357"
      assert_includes response.body, "<!-- TradeDoubler site verification 3515357 -->"
      refute_includes response.body, "3515359"
    end
  end

  test "an unconfigured site renders no empty labels" do
    host! "oshlo.no"
    with_env("SITE_VERIFICATION" => nil, "TRADEDOUBLER_SITE_ID" => nil, "SITE_CONTACT_EMAIL" => nil) do
      get root_path

      assert_response :success
      assert_select ".site_verify", 0
    end
  end

  # affiliate_honesty reads the partial's source; this reads the page where the
  # affiliate deals sit. markedsplass is an engine on its own host, so its
  # layout is the one that has to carry the footer.
  test "the marketplace listings index discloses affiliate links to a signed-out visitor" do
    host! "markedsplass.brgen.no"
    get marketplace.listings_path

    assert_response :success
    assert_select "footer.site_legal p.affiliate_fine[role=note]",
                  text: /#{Regexp.escape(I18n.t("legal.affiliate_disclosure", locale: :nb))}/
  end

  # "Your site should also have a GDPR cookie policy visible."
  test "the cookie policy is linked from the footer and loads for a signed-out visitor" do
    get root_path

    assert_response :success
    assert_select "footer.site_legal nav a[href=?]", cookies_path

    get cookies_path

    assert_response :success
    assert_select "h1"
  end
end
