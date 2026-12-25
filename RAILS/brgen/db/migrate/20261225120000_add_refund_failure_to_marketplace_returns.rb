# frozen_string_literal: true

# A refund on a returned parcel that keeps failing left a log line and nothing
# an operator could list. These columns let the failure digest name the return
# and the count, as it already does for takeaway orders.
class AddRefundFailureToMarketplaceReturns < ActiveRecord::Migration[8.2]
  def change
    add_column :marketplace_returns, :refund_failed_attempts, :integer, default: 0, null: false
    add_column :marketplace_returns, :refund_failed_at, :datetime
  end
end
