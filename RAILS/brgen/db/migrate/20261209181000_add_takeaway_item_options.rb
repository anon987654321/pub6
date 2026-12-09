# frozen_string_literal: true

class AddTakeawayItemOptions < ActiveRecord::Migration[8.2]
  def change
    create_table :takeaway_item_options do |t|
      t.references :menu_item, null: false, foreign_key: { to_table: :takeaway_menu_items }
      t.string :kind, null: false
      t.string :name, null: false
      t.integer :price_cents, null: false, default: 0
      t.boolean :available, null: false, default: true
      t.timestamps
    end
    add_column :takeaway_order_items, :selected_options, :text
  end
end
