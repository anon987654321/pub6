# frozen_string_literal: true

require "test_helper"

# The AI-analysis switch is the member's consent to send their wardrobe to an
# outside model. The column defaults to on (the starting state, recorded as
# nothing); each change the member makes after that is a recorded decision.
class PrivacySettingTest < ActiveSupport::TestCase
  setup do
    @user = User.strict_loading(false).create!(
      email_address: "consent-#{SecureRandom.hex(4)}@example.test", password: "password"
    )
    @setting = PrivacySetting.find_or_create_by!(user_id: @user.id)
  end

  def events = ConsentEvent.where(user_id: @user.id, purpose: "ai_analysis").order(:id)

  test "the starting state is a default, not a decision, and records nothing" do
    assert_empty events
  end

  test "revoking and granting again each leave one event, in order" do
    @setting.update!(allow_ai_analysis: false)
    @setting.update!(allow_ai_analysis: true)

    assert_equal %w[revoked granted], events.map(&:decision)
  end

  test "saving other settings, or the same value, records nothing" do
    @setting.update!(allow_ai_analysis: false)
    @setting.update!(wardrobe_visibility: "public")
    @setting.update!(allow_ai_analysis: false)

    assert_equal %w[revoked], events.map(&:decision)
  end
end
