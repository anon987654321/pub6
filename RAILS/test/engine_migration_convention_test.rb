# frozen_string_literal: true

require "minitest/autorun"

# A migration in the engine runs nowhere, and nothing said so.
#
# shared/lib/shared/engine.rb declared config.paths["db/migrate"] and no app read
# it: db:migrate:status in all three lists only that app's own migrations. The
# three files under shared/db/migrate have per-app equivalents doing the real work.
# On 2026-08-11 a migration for outbound_clicks was written there, created no
# table in any app, and the beacon that writes to it would have failed silently
# behind a rescue — the declaration read as wiring and was decoration.
#
# The convention is one migration per app. This test is what makes the convention
# enforceable rather than remembered.
class EngineMigrationConventionTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  APPS = %w[amber brgen bsdports].freeze

  # The three that predate the convention. They are history, not a pattern to copy.
  HISTORICAL = %w[
    20260524000200_create_shared_social_tables.rb
    20260615120000_add_guest_to_users.rb
    20260625140000_create_anonymous_post_quotas.rb
  ].freeze

  def test_no_new_migration_is_added_to_the_engine
    present = Dir.glob(File.join(ROOT, "__shared/db/migrate/*.rb")).map { |path| File.basename(path) }.sort

    assert_equal HISTORICAL.sort, present,
                 "a migration here runs in no app — db:migrate:status lists only each app's own. " \
                 "Put one file per app in <app>/db/migrate instead, and if this list is genuinely " \
                 "meant to grow, wire the engine path first and prove it with db:migrate:status."
  end

  # The inverse: the declaration must stay gone, or the next reader trusts it.
  def test_the_engine_declares_no_migration_path
    engine = File.read(File.join(ROOT, "__shared/lib/shared/engine.rb"))
    code = engine.lines.reject { |line| line.strip.start_with?("#") }.join

    refute_match(/config\.paths\["db\/migrate"\]/, code,
                 "this path is not read by any app; a declaration nothing reads is worse than " \
                 "no declaration, because it looks like wiring")
  end

  # CommerceLedger is intentionally shared code with per-app databases.
  # Its migration must exist in both consumers and remain structurally identical;
  # a shared-engine migration would run nowhere under this repository's topology.
  def test_commerce_ledger_migration_and_schema_match_both_consuming_apps
    apps = %w[brgen amber]
    migrations = apps.to_h do |app|
      path = File.join(ROOT, app, "db/migrate/20261122170000_create_commerce_ledger_entries.rb")
      assert File.file?(path), "#{app} has no CommerceLedger migration"
      [app, File.binread(path)]
    end
    assert_equal migrations.fetch("brgen"), migrations.fetch("amber"),
                 "the shared ledger migration differs between its two app databases"

    apps.each do |app|
      schema = File.read(File.join(ROOT, app, "db/schema.rb"))
      table = schema[/^  create_table "commerce_ledger_entries".*?^  end/m]
      refute_nil table, "#{app}/db/schema.rb is missing commerce_ledger_entries"
      %w[actor_id amount_minor currency expires_at entry_type entitlement
         idempotency_key metadata source_id source_type user_id].each do |column|
        assert_match(/t\.(?:bigint|integer|string|datetime|json) "#{column}"/, table,
                     "#{app} ledger schema is missing #{column}")
      end
      assert_match(/idempotency_key.*unique: true/m, table,
                   "#{app} ledger schema must enforce idempotency in the database")
    end
  end

  # What replaced it: every app carries each shared table's migration itself, and
  # its schema knows the table. A missing one is a counter writing to nothing:
  # Shared::ApplicationSetup counts visits in every app, behind a rescue.
  SHARED_TABLES = %w[outbound_clicks visit_counts].freeze

  def test_every_app_carries_the_shared_tables_it_needs
    APPS.product(SHARED_TABLES).each do |app, table|
      migration = Dir.glob(File.join(ROOT, app, "db/migrate/*_create_#{table}.rb"))
      refute_empty migration, "#{app} has no #{table} migration"

      schema = File.read(File.join(ROOT, app, "db/schema.rb"))
      assert_includes schema, "create_table \"#{table}\"",
                      "#{app}/db/schema.rb has no #{table} table — the migration was " \
                      "written but never run, so the shared setup writes to nothing"
    end
  end

  # Migration timestamps are the date plus the UTC HH:MM of writing (the
  # convention paragraph in shared/lib/shared/engine.rb). Two migrations
  # sharing a stamp collide in db:migrate, which exits 0 and silently
  # migrates nothing. The deliberate exception is the commerce-ledger
  # migration: one basename, carried byte-identical by both consumers.
  #
  # Eight stamps already collide and predate the rule. Renaming a deployed
  # migration changes its identity in that app's schema_migrations, so the
  # next db:migrate would run it again — a data migration twice is worse
  # than a silent no-op. They are history, listed here the way the engine's
  # own historical migrations are: not a pattern to copy.
  HISTORICAL_STAMP_COLLISIONS = %w[
    20260528000100
    20260602123000
    20260625120000
    20260708120000
    20260801160000
    20260817140000
    20260827140000
    20260914120000
  ].freeze

  def test_migration_timestamps_stay_unique_across_apps
    files = APPS.flat_map do |app|
      Dir.glob(File.join(ROOT, app, "db/migrate/*.rb")).map { |path| [app, File.basename(path), path] }
    end

    collisions = files.group_by { |_app, name, _path| name[/\A\d{14}/] }
                      .select { |_stamp, group| group.size > 1 }
                      .select do |_stamp, group|
      names = group.map { |_app, name, _path| name }.uniq
      contents = group.map { |_app, _name, path| File.binread(path) }.uniq
      names.size > 1 || contents.size > 1
    end.keys - HISTORICAL_STAMP_COLLISIONS

    assert_empty collisions,
                 "migrations share a timestamp with different content: db:migrate collides, " \
                 "exits 0 and silently does nothing. Take the stamp from the date plus the UTC " \
                 "HH:MM of writing and check `ls <app>/db/migrate | tail` first."
  end
end
