# frozen_string_literal: true

require "minitest/autorun"

# The map at the repo root routes a fresh session into the tree in one
# screen. Its value dies the day a path it names stops existing, so the map
# is enforced like the rest of the tree's conventions: every path named in
# MAP.md must exist (LLM-ergonomics ledger, item 5).
class MapContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  MAP = File.join(ROOT, "MAP.md")

  PATHS = %w[
    MASTER
    RAILS
    RAILS/brgen
    RAILS/amber
    RAILS/bsdports
    RAILS/master
    RAILS/__shared
    OPENBSD
    STUDIO
    BIZ
    RAILS/test/run_all.rb
    RAILS/test/run_apps.rb
    RAILS/test/known_failures.yml
    RAILS/test/known_app_failures.yml
    RAILS/test/off_host_lane.md
    RAILS/COUNCIL_LOGS
    RAILS/COUNCIL_LOGS/INDEX.md
    RAILS/apps.yml
    MASTER/tools/lane/bootstrap.sh
    MASTER/tools/lane/receipt.sh
    RAILS/__shared/lib/shared/engine.rb
  ].freeze

  def test_every_path_the_map_names_exists
    assert File.file?(MAP), "MAP.md exists at the root — it is the router a fresh session reads first"

    PATHS.each do |relative|
      path = File.join(ROOT, relative)
      assert File.file?(path) || File.directory?(path),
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
