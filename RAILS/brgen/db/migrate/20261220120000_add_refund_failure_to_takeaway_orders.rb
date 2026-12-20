# frozen_string_literal: true

# A Vipps refund the sweep keeps retrying leaves no trace but a log line.
# These columns let the existing failure digest name the order and the count.
class AddRefundFailureToTakeawayOrders < ActiveRecord::Migration[8.2]
  def change
    add_column :takeaway_orders, :refund_failed_attempts, :integer, default: 0, null: false
    add_column :takeaway_orders, :refund_failed_at, :datetime
  end
end
