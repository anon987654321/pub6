# frozen_string_literal: true

class AddSharedAuthFieldsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_users_column :remember_token, :string
    add_users_column :remember_token_expires_at, :datetime
    add_users_column :magic_link_token, :string
    add_users_column :magic_link_expires_at, :datetime
    add_users_column :deletion_scheduled_at, :datetime
    add_users_column :deleted_at, :datetime
    add_users_column :otp_secret, :string
    add_users_column :two_factor_enabled, :boolean, default: false, null: false

    add_users_index :remember_token, unique: true
    add_users_index :magic_link_token, unique: true
    add_users_index :deletion_scheduled_at
  end

  private

  def add_users_column(name, type, **options)
    add_column :users, name, type, **options unless column_exists?(:users, name)
  end

  def add_users_index(name, **options)
    add_index :users, name, **options unless index_exists?(:users, name)
  end
end
