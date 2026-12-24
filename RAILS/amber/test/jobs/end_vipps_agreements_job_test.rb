# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class EndVippsAgreementsJobTest < ActiveJob::TestCase
  setup do
    @user = User.create!(email_address: "stop-#{SecureRandom.hex(4)}@amber.test", password: "password123")
    @other = User.create!(email_address: "keep-#{SecureRandom.hex(4)}@amber.test", password: "password123")
  end

  test "active and pending agreements for the deleted account are stopped" do
    active = VippsAgreement.create!(
      user: @user, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "ACTIVE",
    )
    pending = VippsAgreement.create!(
      user: @user, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "PENDING",
    )
    stopped = []
    Payments::VippsClient.stub(:configured?, true) do
      Payments::VippsAdapter.stub(:stop_agreement, ->(row) { stopped << row.id }) do
        EndVippsAgreementsJob.perform_now(@user.id)
      end
    end

    assert_equal [ active.id, pending.id ].sort, stopped.sort
  end

  test "one provider failure does not hide the agreements after it" do
    failed = VippsAgreement.create!(
      user: @user, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "ACTIVE",
    )
    later = VippsAgreement.create!(
      user: @user, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "ACTIVE",
    )
    stopped = []
    stop = lambda do |row|
      raise Payments::VippsClient::Error, "provider down" if row.id == failed.id

      stopped << row.id
    end

    Payments::VippsAdapter.stub(:stop_agreement, stop) do
      assert_raises(Payments::VippsClient::Error) do
        EndVippsAgreementsJob.new.send(:stop_agreements, VippsAgreement.where(user_id: @user.id).order(:id))
      end
    end

    assert_equal [ later.id ], stopped
  end

  test "an agreement belonging to someone else is left alone" do
    VippsAgreement.create!(
      user: @other, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "ACTIVE",
    )
    stopped = []
    Payments::VippsClient.stub(:configured?, true) do
      Payments::VippsAdapter.stub(:stop_agreement, ->(row) { stopped << row.id }) do
        EndVippsAgreementsJob.perform_now(@user.id)
      end
    end

    assert_empty stopped
  end

  test "an unconfigured client leaves the row for a configured run" do
    VippsAgreement.create!(
      user: @user, agreement_id: "agr-#{SecureRandom.hex(4)}", entitlement_name: "amber_premium",
      amount_minor: 7900, state: "ACTIVE",
    )

    Payments::VippsClient.stub(:configured?, false) do
      EndVippsAgreementsJob.perform_now(@user.id)
    end

    assert_equal "ACTIVE", VippsAgreement.find_by!(user_id: @user.id).state
  end
end
