# frozen_string_literal: true

class RenameAmberDemoAddress < ActiveRecord::Migration[8.2]
  def up
    rename_address("demo@amberapp.art", "demo@amber.nu")
  end

  def down
    rename_address("demo@amber.nu", "demo@amberapp.art")
  end

  private

  def rename_address(from, to)
    old = connection.quote(from)
    new_address = connection.quote(to)
    return unless connection.select_value("SELECT id FROM users WHERE email_address = #{old}")

    if connection.select_value("SELECT id FROM users WHERE email_address = #{new_address}")
      raise ActiveRecord::MigrationError, "Demo address already belongs to another user"
    end

    connection.execute("UPDATE users SET email_address = #{new_address} WHERE email_address = #{old}")
  end
end
