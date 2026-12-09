# frozen_string_literal: true

require "minitest/autorun"

# Each app owns its browser feature policy; relayd must not widen or replace it.
class PermissionsPolicyUnionTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  REPO = File.expand_path("..", ROOT)

  def test_relayd_preserves_backend_permissions_policy
    rails = File.read(File.join(ROOT, "__shared/config/initializers/security_headers.rb"))
    relayd = File.read(File.join(REPO, "OPENBSD/mirror/etc/relayd.conf"))

    rails_header = rails[/Permissions-Policy" => "([^"]+)"/, 1]
    refute_nil rails_header
    refute_match(/^[^#\n]*header (?:set|append|remove) "Permissions-Policy"/, relayd)
    assert_includes rails_header, "accelerometer=(self)"
    assert_includes rails_header, "gyroscope=(self)"
    assert_includes rails_header, "geolocation=(self)"
    assert_includes rails_header, "camera=()"
  end
end
