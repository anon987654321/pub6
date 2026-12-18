# frozen_string_literal: true

# The snapshot export already proves every click URL is a TradeDoubler
# tracking URL. The read path used to prove it again for up to 500 rows on
# every request. Persist the proof at write time instead, so the feed can ask
# the database for tracked rows and load only the pool it needs.
class AddTrackedToAffiliateProducts < ActiveRecord::Migration[8.1]
  def up
    add_column :affiliate_products, :tracked, :boolean, default: false, null: false
    add_index :affiliate_products, [ :source, :tracked, :last_seen_at ],
              name: "index_affiliate_products_on_source_tracked_freshness"

    # Existing rows predate the column. This is deliberately conservative:
    # the site-id check stays in the importer and snapshot identity, which
    # have the publisher's own ID.
    execute <<~SQL
      UPDATE affiliate_products
      SET tracked = 1
      WHERE source = 'tradedoubler'
        AND (click_url LIKE 'https://%.tradedoubler.com/%'
             OR click_url LIKE 'https://tradedoubler.com/%')
    SQL
  end

  def down
    remove_index :affiliate_products, name: "index_affiliate_products_on_source_tracked_freshness"
    remove_column :affiliate_products, :tracked
  end
end
