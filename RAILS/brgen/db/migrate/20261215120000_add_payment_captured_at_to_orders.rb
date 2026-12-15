# frozen_string_literal: true

# When Vipps was told to take the money it had only reserved.
class AddPaymentCapturedAtToOrders < ActiveRecord::Migration[8.2]
  def change
    add_column :marketplace_orders, :payment_captured_at, :datetime
    add_column :takeaway_orders, :payment_captured_at, :datetime
  end
end
