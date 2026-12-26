# frozen_string_literal: true

require_relative "../../support/check_result"
require_relative "../../support/shared_engine"
require_relative "../../../lib/master/deploy"
require_relative "../../../lib/master/execution"

module Deploy
  class SchemaMigrationCheck
    ROOT = File.expand_path("../../../..", __dir__)

    def self.run(root: ROOT)
      new(root:).run
    end

    def initialize(root: ROOT)
      @root = root
      @rails_root = File.join(root, "RAILS")
    end

    def run
      result = CheckResult.new
      inventory = Inventory.new(root: @root)
      return result.inconclusive!("schema_migration: the inventory lists no apps - nothing was read") if inventory.apps.empty?

      inventory.apps.each do |app|
        app_dir = File.join(@rails_root, app.name)
        unless File.directory?(app_dir)
          result.fail("#{app.name}: missing application directory")
          next
        end

        result.checked!
        versions = migration_versions(app_dir)
        if versions.any? && schema_version(app_dir) != versions.last
          result.fail("#{app.name}: schema version #{schema_version(app_dir) || 'unreadable'} != latest migration #{versions.last}")
        end

        duplicate_create_tables(app_dir, result, app.name)
        route_controllers(app_dir, result, app.name)

        schema = File.join(app_dir, "db", "schema.rb")
        duplicate_columns_per_table(read_utf8(schema), result, app.name) if File.file?(schema)
      end
      result
    end

    private

    def migration_versions(app_dir)
      Dir.glob(File.join(app_dir, "db", "migrate", "*.rb")).map do |path|
        File.basename(path).split("_", 2).first.to_i
      end.sort
    end

    def schema_version(app_dir)
      schema = File.join(app_dir, "db", "schema.rb")
      return unless File.file?(schema)

      # Rails dumps the version with digit separators (2026_09_13_120000), so a
      # bare \d+ never matched a real schema.rb and this comparison never ran.
      read_utf8(schema)[/define\(version:\s*([\d_]+)\)/, 1]&.delete("_")&.to_i
    end

    def read_utf8(path)
      File.read(path, encoding: "UTF-8")
    rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
      File.read(path).force_encoding("UTF-8").scrub
    end

    # A table name is a symbol or a quoted string, and either delimiter closes it.
    CREATE_TABLE = /create_table\s+(?::(\w+)|"(\w+)"|'(\w+)')/

    def create_table_names(body)
      body.scan(CREATE_TABLE).map { |symbol, double, single| symbol || double || single }
    end

    # A second create_table is ordinary when the migration says what it expects
    # to find. Three forms say it, and all three are in use here: `if_not_exists:
    # true` on the call, a `table_exists?` guard anywhere in the file — whether it
    # wraps the call, returns early, or drops the table before recreating it — and
    # a drop of that table first. Sixteen second calls exist across the fleet and
    # every one of them is guarded, which is why this check must read the guard
    # rather than count the calls.
    def guarded_for?(body, table)
      return true if body.match?(/create_table\s+(?::#{table}|["']#{table}["'])[^\n]*if_not_exists/)

      return true if body.match?(/table_exists\?\(\s*[:"']#{table}\b/)

      body.match?(/drop_table\s+[:"']#{table}\b/)
    end

    def duplicate_create_tables(app_dir, result, app_name)
      seen = {}
      Dir.glob(File.join(app_dir, "db", "migrate", "*.rb")).sort.each do |path|
        body = read_utf8(path)
        create_table_names(body).each do |table|
          first = seen[table]

          if first.nil?
            seen[table] = File.basename(path)
            next
          end
          next if guarded_for?(body, table)

          result.fail("#{app_name}: unguarded second create_table #{table} in " \
                      "#{File.basename(path)}, already created in #{first} - " \
                      "add if_not_exists: true or a table_exists? guard")
        end
      end
    end

    # An app that mounts rails-shared also routes to the engine's controllers.
    def controller_exists?(app_dir, controller)
      owners = [app_dir]
      owners << File.join(@rails_root, "__shared") if SharedEngine.mounted?(app_dir)
      owners.any? do |owner|
        Dir.glob(File.join(owner, "app", "controllers", "**", "#{File.basename(controller)}_controller.rb")).any?
      end
    end

    def route_controllers(app_dir, result, app_name)
      routes = File.join(app_dir, "config", "routes.rb")
      return unless File.file?(routes)

      read_utf8(routes).scan(/to:\s*["']([\w#\/]+)["']/).flatten.each do |target|
        next if target.start_with?("rails/")

        controller = target.split("#").first
        next if controller.to_s.strip.empty?
        next if controller_exists?(app_dir, controller)

        result.fail("#{app_name}: route target #{target} missing controller")
      end
    end

    def duplicate_columns_per_table(schema_body, result, app_name)
      # The block closes at an `end` on its own line; "sender_id" also spells one.
      # Match string, symbol and single-quoted column names, plus t.column form.
      schema_body.scan(/create_table\s+(?:"(\w+)"|:(\w+)|'(\w+)').*?do\s*\|t\|(.*?)^\s*end\b/m).each do |table, _double, _single, block|
        table_name = table
        counts = Hash.new(0)
        block.scan(/(?:t\.\w+\s+|t\.column\s+)(?:"(\w+)"|:(\w+)|'(\w+)')/).each do |double, symbol, single|
          column = double || symbol || single
          counts[column] += 1
        end
        counts.each do |column, count|
          next if count == 1

          result.fail("#{app_name}: duplicate column #{column} on #{table_name} in schema.rb")
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "schema_migration: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::SchemaMigrationCheck.run
  exit result.render_exit_code("schema_migration: source checks passed")
end
