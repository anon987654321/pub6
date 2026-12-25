# frozen_string_literal: true

require "minitest/autorun"
require "active_record"
require "active_record/connection_adapters/sqlite3_adapter"
require_relative "../config/initializers/sqlite_virtual_tables"

# The shared initializer widens SQLite3Adapter::VIRTUAL_TABLE_REGEX to /m so a
# virtual table declared on several lines survives the schema dump instead of
# yielding nil arguments (NoMethodError on 'split' for nil in db:schema:dump).
class SqliteVirtualTableRegexTest < Minitest::Test
  REGEX = ActiveRecord::ConnectionAdapters::SQLite3Adapter::VIRTUAL_TABLE_REGEX

  def test_multiline_declaration_yields_module_and_arguments
    match = "CREATE VIRTUAL TABLE ports_fts USING fts5(\n  name,\n  comment\n)".match(REGEX).to_a

    assert_equal ["USING fts5(\n  name,\n  comment\n)", "fts5", "\n  name,\n  comment\n"], match
  end

  def test_single_line_declaration_is_unchanged
    match = "CREATE VIRTUAL TABLE emails USING fts5 (sender, title, body)".match(REGEX).to_a

    assert_equal ["USING fts5 (sender, title, body)", "fts5", "sender, title, body"], match
  end

  def test_non_virtual_sql_still_does_not_match
    assert_nil "CREATE TABLE ports (name, comment)".match(REGEX)
  end
end
