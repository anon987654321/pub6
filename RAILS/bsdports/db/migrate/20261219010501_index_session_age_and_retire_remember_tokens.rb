# frozen_string_literal: true

class IndexSessionAgeAndRetireRememberTokens < ActiveRecord::Migration[8.2]
  def up
    add_index :sessions, :created_at
    remove_index :users, :remember_token
    remove_columns :users, :remember_token, :remember_token_expires_at
  end

  def down
    add_column :users, :remember_token, :string
    add_column :users, :remember_token_expires_at, :datetime
    add_index :users, :remember_token, unique: true
    remove_index :sessions, :created_at
  end
end
