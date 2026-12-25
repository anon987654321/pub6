# frozen_string_literal: true

module Marketplace
  class PayoutsController < Marketplace::BaseController
    before_action :require_real_user
    before_action :set_store
    before_action :authorize_owner

    def create
      payout = @store.payouts.pending.find(params.require(:payout_id))
      payout.release!
      redirect_to shop_path(@store.slug), notice: t("marketplace.payout_sent")
    rescue Marketplace::Payments::NotConfigured
      redirect_to shop_path(@store.slug), alert: t("marketplace.payout_not_configured")
    rescue Marketplace::PayoutHeldError
      redirect_to shop_path(@store.slug), alert: t("marketplace.payout_held")
    rescue Marketplace::PayoutNotPendingError
      redirect_to shop_path(@store.slug), alert: t("marketplace.payout_not_pending")
    # A timeout may have paid; the payout's idempotency key makes a retry safe.
    rescue *CheckoutsController::PAYMENT_ERRORS => error
      Rails.logger.warn("[stripe] payout=#{payout.id}: #{error.class}: #{error.message}")
      redirect_to shop_path(@store.slug), alert: t("marketplace.payout_failed")
    end

    private

    def set_store
      @store = Marketplace::Store.find_by!(slug: params[:shop_id])
    end

    def authorize_owner
      return if Current.user && @store.owner_id == Current.user.id

      redirect_to shop_path(@store.slug), alert: t("marketplace.store_not_allowed")
    end
  end
end
