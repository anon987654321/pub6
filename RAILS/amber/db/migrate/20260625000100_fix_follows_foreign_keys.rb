# frozen_string_literal: true

class FixFollowsForeignKeys < ActiveRecord::Migration[8.1]
  def up
    return unless table_exists?(:follows)

    if sqlite?
      rebuild_follows_without_phantom_keys
    else
      remove_follow_keys
      add_user_keys
    end
  end

  def down
    remove_follow_keys if table_exists?(:follows)
  end

  private

  def sqlite?
    connection.adapter_name.match?(/SQLite/i)
  end

  def rebuild_follows_without_phantom_keys
    connection.disable_referential_integrity do
      create_table :follows_fixed, id: :integer do |t|
        t.integer :followee_id, null: false
        t.integer :follower_id, null: false
        t.timestamps
      end
      execute <<~SQL.squish
        INSERT INTO follows_fixed (id, followee_id, follower_id, created_at, updated_at)
        SELECT id, followee_id, follower_id, created_at, updated_at FROM follows
      SQL
      drop_table :follows
      rename_table :follows_fixed, :follows
    end
    add_index :follows, :followee_id unless index_exists?(:follows, :followee_id)
    add_index :follows, :follower_id unless index_exists?(:follows, :follower_id)
    add_user_keys
  end

  def remove_follow_keys
    remove_foreign_key :follows, column: :follower_id if foreign_key_exists?(:follows, column: :follower_id)
    remove_foreign_key :follows, column: :followee_id if foreign_key_exists?(:follows, column: :followee_id)
  end

  def add_user_keys
    add_foreign_key :follows, :users, column: :follower_id unless foreign_key_exists?(:follows, column: :follower_id)
    add_foreign_key :follows, :users, column: :followee_id unless foreign_key_exists?(:follows, column: :followee_id)
  end
end
