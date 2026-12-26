# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class ReferralSplinterTest < ActiveSupport::TestCase
  setup do
    @referrer = User.create!(email_address: "referrer-#{SecureRandom.hex(4)}@example.test", password: "password123")
    @invitee = User.create!(email_address: "invitee-#{SecureRandom.hex(4)}@example.test", password: "password123")
  end

  test "token is opaque and redemption grants one expiring vertical credit" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "playlist")
    refute_includes token, %("ref":#{@referrer.id})
    splinter = Shared::ReferralSplinter.redeem!(token:, user: @invitee)

    assert_equal @invitee, splinter.redeemed_by
    credit = Shared::ReferralCredit.find_by!(user: @referrer, vertical: "playlist")
    assert_equal "playlist_pro", credit.entitlement
    assert_in_delta 30.days.from_now.to_i, credit.expires_at.to_i, 5
    ledger = Shared::CommerceLedgerEntry.find_by!(idempotency_key: "referral-credit:#{credit.id}")
    assert_equal "credit_granted", ledger.entry_type
    assert_equal @referrer.id, ledger.user_id
    assert_equal @invitee.id, ledger.actor_id
    assert_equal "Shared::ReferralCredit", ledger.source_type
    assert_equal credit.id, ledger.source_id
    assert_equal "playlist_pro", ledger.entitlement
    assert_equal "playlist", ledger.metadata.fetch("vertical")
    assert_equal credit.expires_at, ledger.expires_at
    assert @referrer.reload.entitled?(:playlist_pro)
  end

  test "a failed ledger append rolls back the referral redemption and credit" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "playlist")
    splinter = Shared::ReferralSplinter.find_by!(referrer: @referrer, redeemed_by: nil)
    failure = Shared::Commerce::Ledger::IdempotencyConflict.new("forced ledger failure")

    Shared::Commerce::Ledger.stub(:record_credit!, ->(_credit) { raise failure }) do
      raised = assert_raises(Shared::Commerce::Ledger::IdempotencyConflict) do
        Shared::ReferralSplinter.redeem!(token:, user: @invitee)
      end
      assert_same failure, raised
    end

    assert_nil splinter.reload.redeemed_at
    assert_nil splinter.redeemed_by_id
    assert_equal 0, Shared::ReferralCredit.where(referral_splinter: splinter).count
    assert_equal 0, Shared::CommerceLedgerEntry.where("idempotency_key LIKE ?", "referral-credit:%").count
  end

  test "a failure after the ledger insert rolls back all three writes and allows a clean retry" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "playlist")
    splinter = Shared::ReferralSplinter.find_by!(referrer: @referrer, redeemed_by: nil)
    append = Shared::Commerce::Ledger.method(:record_credit!)
    attempted_key = nil
    failure = IOError.new("interrupted after ledger insert")

    Shared::Commerce::Ledger.stub(:record_credit!, lambda { |credit|
      entry = append.call(credit)
      attempted_key = entry.idempotency_key
      assert Shared::CommerceLedgerEntry.exists?(entry.id)
      raise failure
    }) do
      assert_same failure, assert_raises(IOError) { Shared::ReferralSplinter.redeem!(token:, user: @invitee) }
    end

    assert_nil splinter.reload.redeemed_at
    assert_nil splinter.redeemed_by_id
    assert_not Shared::ReferralCredit.exists?(referral_splinter: splinter)
    assert_not Shared::CommerceLedgerEntry.exists?(idempotency_key: attempted_key)
    assert_not @referrer.reload.entitled?(:playlist_pro)

    assert_difference -> { Shared::CommerceLedgerEntry.count }, 1 do
      assert_difference -> { Shared::ReferralCredit.count }, 1 do
        Shared::ReferralSplinter.redeem!(token:, user: @invitee)
      end
    end
    assert_equal @invitee.id, splinter.reload.redeemed_by_id
    assert @referrer.reload.entitled?(:playlist_pro)
    assert_no_difference [ -> { Shared::CommerceLedgerEntry.count }, -> { Shared::ReferralCredit.count } ] do
      assert_raises(ArgumentError) { Shared::ReferralSplinter.redeem!(token:, user: @invitee) }
    end
  end

  test "same token and same invitee cannot redeem twice" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "dating")
    Shared::ReferralSplinter.redeem!(token:, user: @invitee)
    assert_raises(ArgumentError) { Shared::ReferralSplinter.redeem!(token:, user: @invitee) }
    assert_equal 1, Shared::ReferralCredit.count
  end

  test "self referrals are rejected" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "playlist")
    assert_raises(ArgumentError) { Shared::ReferralSplinter.redeem!(token:, user: @referrer) }
  end

  test "tampering is rejected" do
    token = Shared::ReferralSplinter.generate!(referrer: @referrer, vertical: "playlist")
    tampered = token.sub(/.$/, token.end_with?("a") ? "b" : "a")
    assert_raises(ArgumentError) { Shared::ReferralSplinter.redeem!(token: tampered, user: @invitee) }
  end
end
