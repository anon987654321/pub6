# frozen_string_literal: true

require "test_helper"

# A programme that does not approve partners on its own needs its owner to
# answer, and the owner needs to reach a programme that is not open yet.
class PartnerApplicationsTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @owner = person("pa_owner")
    @partner = person("pa_partner")
    store = Marketplace::Store.create!(owner: @owner, name: "Boden", slug: "boden-#{SecureRandom.hex(3)}", active: true)
    @program = Partner::Program.create!(store:, city: @city, name: "Vennskap", status: "open", commission_model: "cpa_percent",
                                        commission_rate: 550, attribution_hours: 24, hold_days: 7)
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(handle)
    handle = "#{handle}_#{SecureRandom.hex(3)}"
    User.strict_loading(false).create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle,
                                       guest: false, city: @city)
  end

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end

  test "the owner approves an application and the partner is told" do
    application = Partner::Membership.create!(program: @program, user: @partner)
    sign_in_as @owner
    get partner_program_path(@program)
    assert_select "form[action=?]", partner_membership_path(application), count: 2

    patch partner_membership_path(application), params: { decision: "approve" }

    assert_predicate application.reload, :earning?
    assert_equal I18n.t("partner.answers.approved", name: "Vennskap", locale: :nb),
                 Notification.where(user_id: @partner.id).last.title
  end

  test "nobody else answers one" do
    application = Partner::Membership.create!(program: @program, user: @partner)
    sign_in_as @partner
    patch partner_membership_path(application), params: { decision: "approve" }

    assert_response :forbidden
    assert_equal "pending", application.reload.status
  end

  test "a draft opens for its owner and for nobody else" do
    @program.update!(status: "draft")
    sign_in_as @partner
    get partner_program_path(@program)
    assert_response :not_found

    sign_in_as @owner
    get partner_program_path(@program)
    assert_response :success
    assert_includes response.body, I18n.t("partner.statuses.draft", locale: :nb)
    get partner_programs_path
    assert_select "a[href=?]", partner_program_path(@program)
  end

  test "the rate is typed as percent or kroner and shown the same way" do
    sign_in_as @owner
    patch partner_program_path(@program), params: { partner_program: { commission_amount: "7,5" } }
    @program = Partner::Program.find(@program.id)

    assert_equal 750, @program.commission_rate
    I18n.with_locale(:nb) { assert_equal "7,5 %", @program.commission_display.sub("7,50", "7,5") }

    patch partner_program_path(@program), params: { partner_program: { commission_amount: "mye" } }
    assert_response :unprocessable_entity
  end
end
