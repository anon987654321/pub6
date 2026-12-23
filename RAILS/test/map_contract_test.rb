# frozen_string_literal: true

require "minitest/autorun"

# The map at the repo root routes a fresh session into the tree in one
# screen. Its value dies the day a path it names stops existing, so the map
# is enforced like the rest of the tree's conventions: every path named in
# MAP.md must exist (LLM-ergonomics ledger, item 5).
class MapContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  MAP = File.join(ROOT, "MAP.md")

  TREES = %w[MASTER RAILS OPENBSD STUDIO BIZ].freeze

  # The paths come from the map itself. A list kept here went stale while the
  # map named two ledgers that a merge had deleted.
  def test_every_path_the_map_names_exists
    assert File.file?(MAP), "MAP.md exists at the root — it is the router a fresh session reads first"

    named = File.read(MAP, encoding: "UTF-8").scan(/`([^`]+)`/).flatten.filter_map { |code| code[%r{(?:#{TREES.join('|')})/\S*}] }.uniq
    assert_empty TREES.reject { |tree| named.any? { |path| path.start_with?("#{tree}/") } }, "MAP.md no longer routes into every tree"
    named.each do |relative|
      assert File.exist?(File.join(ROOT, relative)),
             "MAP.md names #{relative}, which does not exist — fix the map or the tree, not the receipt"
    end
  end

  def test_the_fleet_inventory_paths_match_the_map
    # The map names apps.yml and apps.horizon.yml under RAILS; the misspelled
    # row in the table's own inventory would be the same lie the map forbids.
    assert File.file?(File.join(ROOT, "RAILS/apps.yml"))
    assert File.file?(File.join(ROOT, "RAILS/apps.horizon.yml"))
  end
end
