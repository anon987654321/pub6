# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# The importmap audit loads the environment before a fresh clone has run
# db:prepare, so defining a controller must not require the users table. A
# prepared suite always has that table, so the absent-schema states are
# stubbed rather than created.
class GuestSchemaBootTest < ActiveSupport::TestCase
  test "guest support answers false while the users table is absent" do
    User.stub(:table_exists?, false) do
      assert_not ApplicationController.guest_supported?
    end
  end

  test "guest support answers false when the schema read raises" do
    User.stub(:column_names, -> { raise ActiveRecord::StatementInvalid, "no such table: users" }) do
      assert_not ApplicationController.guest_supported?
    end
  end

  test "guest support follows the guest column when the table is there" do
    assert_equal User.column_names.include?("guest"), ApplicationController.guest_supported?
  end
end
