# frozen_string_literal: true

class EnableAnonymousPosts < ActiveRecord::Migration[8.1]
  def change
    add_flag :users, :guest
    add_flag :posts, :anonymous

    change_column_null :posts, :outfit_id, true
    change_column_null :posts, :item_id, true

    return if table_exists?(:anonymous_post_quotas)

    create_table :anonymous_post_quotas do |t|
      t.string :fingerprint, null: false
      t.integer :post_count, null: false, default: 0
      t.timestamps
    end

    add_index :anonymous_post_quotas, :fingerprint, unique: true
  end

  private

  def add_flag(table, name)
    add_column table, name, :boolean, default: false, null: false unless column_exists?(table, name)
  end
end
