# frozen_string_literal: true

# An upheld report takes the content down by setting removed_at. Posts and
# comments had the column; these are the other things a reader can report.
class AddRemovedAtToReportableContent < ActiveRecord::Migration[8.1]
  def change
    %i[marketplace_listings marketplace_stores marketplace_questions marketplace_reviews stories].each do |table|
      add_column table, :removed_at, :datetime
    end
  end
end
