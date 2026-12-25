# frozen_string_literal: true

# Rails 8.2 (pinned c9e85dbe297e) parses CREATE VIRTUAL TABLE statements with
# a regex whose dot cannot cross newlines, so a table declared over several
# lines — bsdports' ports_fts — yields nil arguments and db:schema:dump dies
# with NoMethodError ('split' for nil), breaking every fresh checkout. Allow
# multi-line declarations; the dumped schema then loads unchanged. Remove when
# the pin moves past the upstream fix.
ActiveRecord::ConnectionAdapters::SQLite3Adapter.send(:remove_const, :VIRTUAL_TABLE_REGEX)
ActiveRecord::ConnectionAdapters::SQLite3Adapter.const_set(:VIRTUAL_TABLE_REGEX,
  /USING\s+(\w+)\s*\((.*)\)/im)
