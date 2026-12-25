# frozen_string_literal: true

module Marketplace
  class OrderPolicy < Shared::RecordPolicy
    def show?
      participant?
    end

    def update?
      owner?
    end

    def confirm_receipt?
      user.present? && record.buyer_id == user.id
    end

    private

    def participant?
      user.present? && (record.buyer == user || record.seller == user)
    end

    # Fail closed: with no user, `nil == nil` must never read as the seller.
    def owner?
      user.present? && record.seller == user
    end
  end
end
