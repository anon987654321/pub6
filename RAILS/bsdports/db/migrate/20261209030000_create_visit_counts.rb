# frozen_string_literal: true

# Shared::VisitCounting counts page views through the shared application setup;
# this is bsdports' copy of the counter table, one migration per app as in amber
# and brgen. Guarded, so re-running is free.
class CreateVisitCounts < ActiveRecord::Migration[8.2]
  def change
    return if table_exists?(:visit_counts)

    create_table :visit_counts do |t|
      t.string :app, null: false
      t.string :host, null: false
      t.string :route, null: false
      t.date :day, null: false
      t.bigint :count, null: false, default: 0
      t.timestamps
    end

    add_index :visit_counts, %i[app host route day], unique: true, name: "index_visit_counts_on_key"
    add_index :visit_counts, %i[day host]
  end
end
