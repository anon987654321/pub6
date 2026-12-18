# frozen_string_literal: true

# Shared::BillingSyncDrop: the dead letter for subscription events that
# sync! cannot land (unknown user or plan). Stripe was answered 200 and will
# not redeliver; the raw object is preserved verbatim for reconciliation.
class CreateBillingSyncDrops < ActiveRecord::Migration[8.2]
  def change
    create_table :billing_sync_drops do |t|
      t.string :stripe_subscription_id, null: false
      t.string :reason, null: false
      t.json :object, null: false
      t.timestamps
    end
    add_index :billing_sync_drops, :stripe_subscription_id,
              unique: true, name: "index_billing_sync_drops_on_subscription_id"
  end
end
