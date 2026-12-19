# The kind-first entry the posting-flows council asked for (F8): a comment on
# a port can be a note, a port submission, a problem report or an
# announcement, and the fields that matter depend on the kind. Existing rows
# are notes — every comment before this column was freeform conversation.
class AddKindToBsdportsComments < ActiveRecord::Migration[8.2]
  def change
    add_column :comments, :kind, :string, null: false, default: "note"
    add_index :comments, :kind
  end
end
