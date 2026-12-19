# Brgen::CommunityTwinMerge folds the seed-twin communities older seeders
# created (the English-slug generations) into their canonical sibling, so the
# /posts/new picker stops offering "Food" and "Mat", "Music" and "Musikk" as
# separate entries. Data migration; the merge is not invertible, and the twins
# were seed rows — see lib/brgen/community_twin_merge.rb for the conservative
# rule set (slug aliases, same-name groups, seed provenance).
class MergeTwinSeedCommunities < ActiveRecord::Migration[8.2]
  def up
    Brgen::CommunityTwinMerge.run!
  end

  def down
    # A merge is not invertible: posts moved to the canonical community keep
    # their canonical home. The folded rows were seeds, re-creatable by the
    # seeders that wrote them.
  end
end
