# frozen_string_literal: true

require "test_helper"
require "brgen/demo_mode"

class DemoModeTest < ActiveSupport::TestCase
  test "production seeding requires both explicit demo flags" do
    refute Brgen::DemoMode.seed_allowed?(
      environment: "production",
      env: { "BRGEN_DEMO_MODE" => "1" }
    )
    refute Brgen::DemoMode.seed_allowed?(
      environment: "production",
      env: { "BRGEN_DEMO_NOTICE" => "1" }
    )
    assert Brgen::DemoMode.seed_allowed?(
      environment: "production",
      env: { "BRGEN_DEMO_MODE" => "1", "BRGEN_DEMO_NOTICE" => "1" }
    )
  end

  test "development and tests can seed local demo fixtures without production flags" do
    assert Brgen::DemoMode.seed_allowed?(environment: "development", env: {})
    assert Brgen::DemoMode.seed_allowed?(environment: "test", env: {})
  end

  test "only local fixtures use the shared demo password" do
    assert_equal "password123", Brgen::DemoMode.account_password(environment: "test")
    deployed = Brgen::DemoMode.account_password(environment: "production")
    refute_equal "password123", deployed
    assert_operator deployed.length, :>=, 32
    refute_equal deployed, Brgen::DemoMode.account_password(environment: "production")
  end
end
