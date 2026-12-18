# frozen_string_literal: true
#
# Law: ONE_OWNER — a migration name means one change, wherever it is filed.

require "minitest/autorun"

# Each app keeps its own database and its own migrate directory, so a shared
# change is filed once per app under the same name. Nothing stopped the copies
# from drifting: two of the nine shared names already differ in content, and
# both differences are prose, which is the drift that does no harm. The harm is
# the other kind — a column added in one app and not the other — and that is
# what this test refuses. Comments are compared as the owner's own words and
# are allowed to differ; the code is not.
class SharedMigrationParityTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  APPS = %w[brgen amber bsdports master].freeze

  def migrations
    APPS.flat_map { |app| Dir.glob(File.join(ROOT, app, "db/migrate/*.rb")) }
  end

  def code(path)
    File.readlines(path).reject { |line| line.strip.empty? || line.strip.start_with?("#") }.join
  end

  def test_a_shared_migration_name_carries_one_change
    drifted = migrations.group_by { |path| File.basename(path) }
                        .select { |_name, paths| paths.size > 1 }
                        .reject { |_name, paths| paths.map { |path| code(path) }.uniq.size == 1 }

    assert_empty drifted.keys, "same migration name, different code: #{drifted.keys.join(', ')}"
  end

  def test_the_comparison_reads_code_and_not_prose
    first = File.join(ROOT, "brgen/db/migrate/20260801160000_index_guest_users_for_pruning.rb")
    second = File.join(ROOT, "amber/db/migrate/20260801160000_index_guest_users_for_pruning.rb")

    assert File.read(first) != File.read(second), "the fixture pair is expected to differ in prose"
    assert_equal code(first), code(second)
  end
end
