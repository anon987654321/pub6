# frozen_string_literal: true

require "test_helper"

# Shared::PasswordlessAuth signs a member in from a mail-carried token. The
# row stores the token's SHA-256 digest, never the token itself, so the
# boundary under test is: the mailed link signs in, the raw token is nowhere
# in the row, and the digest alone does not open anything.
class MagicLinkBoundaryTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    @user = User.strict_loading(false).create!(
      email_address: "magic-#{SecureRandom.hex(3)}@brgen.no", password: "password123",
      username: "magic_#{SecureRandom.hex(3)}", guest: false, city: @city
    )
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "the mailed token signs in, and the row holds only its digest" do
    perform_enqueued_jobs do
      post "/session/magic", params: { email_address: @user.email_address }
    end
    assert_redirected_to new_session_path

    mail = ActionMailer::Base.deliveries.last
    # Parts carry quoted-printable transfer encoding; body.to_s is the raw
    # stream and would hand back "=3D" for the "=" in the link.
    raw = mail.parts.map { |part| part.body.to_s }.join[/token=([A-Za-z0-9_\-]+)/, 1]
    assert raw.present?, "the mail carried no token to parse"

    stored = @user.reload.magic_link_token
    assert_not_equal raw, stored, "the raw token is stored on the row"
    assert_equal Digest::SHA256.hexdigest(raw), stored

    get "/session/magic", params: { token: raw }
    assert_redirected_to root_path
    assert_not_nil @user.reload.sessions.order(:created_at).last, "the mailed token did not sign in"
  end

  test "a digest cannot be replayed as a token" do
    perform_enqueued_jobs do
      post "/session/magic", params: { email_address: @user.email_address }
    end
    digest = @user.reload.magic_link_token

    get "/session/magic", params: { token: digest }
    assert_redirected_to new_session_path
    assert_predicate flash[:alert], :present?
  end
end
