# frozen_string_literal: true

class AddTakeawayReceiptItemName < ActiveRecord::Migration[8.2]
  def change
    # Old receipts have no historical name. Do not backfill today's menu name
    # as though it were the name at purchase.
    add_column :takeaway_order_items, :item_name, :string
  end
end
