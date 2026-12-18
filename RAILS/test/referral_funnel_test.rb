# frozen_string_literal: true

#
# Law: TRUTHFUL_STATUS — a funnel that is not counted cannot be claimed.

require "minitest/autorun"

# An invitation seen and an invitation accepted are the two ends of the growth
# funnel. Both now write a row through Shared::VisitCount, which already owns
# the upsert, so the count needs no new table. The public path says invitation;
# the splinter path redirects, because tokens are already in circulation.
class ReferralFunnelTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  CONTROLLER = File.join(ROOT, "brgen/app/controllers/referral_splinters_controller.rb")
  ROUTES = File.join(ROOT, "brgen/config/routes.rb")

  def controller = File.read(CONTROLLER)
  def routes = File.read(ROUTES)

  def test_an_invitation_seen_is_counted
    assert_includes controller, %(count_referral_visit("referral_show"))
    assert_includes controller, %(Shared::VisitCount.record(app: "brgen", host: request.host, route:))
  end

  def test_an_invitation_accepted_is_counted
    assert_includes controller, %(count_referral_visit("referral_redeem"))
  end

  def test_a_failed_count_does_not_stop_the_page
    assert_match(/rescue StandardError => error\n\s+Rails\.logger\.warn/, controller)
  end

  def test_new_shares_are_addressed_as_invitations
    assert_includes controller, "invitation_url(@token)"
    refute_includes controller, "referral_splinter_url("
  end

  def test_the_invitation_path_is_public_and_the_old_path_still_answers
    assert_includes routes, %(get "invitations/:token" => "referral_splinters#show")
    assert_includes routes, %(post "invitations/:token/redeem")
    assert_includes routes, %(get "referral_splinters/:token" => redirect("/invitations/%{token}"))
  end
end
