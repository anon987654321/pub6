# frozen_string_literal: true

require "minitest/autorun"
require_relative "../__shared/app/models/site_verification"

class PublisherSiteCatalogueTest < Minitest::Test
  def setup
    @previous = ENV.delete("SITE_VERIFICATION")
    SiteVerification.reload!
  end

  def teardown
    ENV["SITE_VERIFICATION"] = @previous
    SiteVerification.reload!
  end

  def test_public_ids_are_scoped_to_registered_hosts
    assert_equal "3515357", SiteVerification.token_for("brgen.no", "tradedoubler")
    assert_equal "3515359", SiteVerification.token_for("WWW.AMBER.NU", "tradedoubler")
    %w[oshlo.no markedsplass.brgen.no bsdports.org amber.nu.example].each do |host|
      assert_nil SiteVerification.token_for(host, "tradedoubler")
    end
  end

  def test_private_environment_overrides_merge_by_network_and_host
    ENV["SITE_VERIFICATION"] = "brgen.no:google=custom123;amber.nu:tradedoubler=24680"
    SiteVerification.reload!
    assert_equal "3515357", SiteVerification.token_for("brgen.no", "tradedoubler")
    assert_equal "custom123", SiteVerification.token_for("brgen.no", "google")
    assert_equal "24680", SiteVerification.token_for("amber.nu", "tradedoubler")
  end
end
