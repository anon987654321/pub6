# frozen_string_literal: true

class ConvertMoneyToOre < ActiveRecord::Migration[8.1]
  def up
    to_cents :items, :price
    to_cents :declutter_outcomes, :amount_recovered
    to_cents :sustainability_metrics, :repair_cost_estimate
    to_cents :sustainability_metrics, :resale_value
  end

  def down
    from_cents :items, :price
    from_cents :declutter_outcomes, :amount_recovered, precision: 10, scale: 2
    from_cents :sustainability_metrics, :repair_cost_estimate, precision: 10, scale: 2
    from_cents :sustainability_metrics, :resale_value, precision: 10, scale: 2
  end

  private

  def to_cents(table, money)
    cents = :"#{money}_cents"
    add_column table, cents, :integer
    execute "UPDATE #{quote_table_name(table)} " \
            "SET #{quote_column_name(cents)} = CAST(ROUND(#{quote_column_name(money)} * 100) AS INTEGER) " \
            "WHERE #{quote_column_name(money)} IS NOT NULL"
    remove_column table, money
  end

  def from_cents(table, money, **decimal)
    cents = :"#{money}_cents"
    add_column table, money, :decimal, **decimal
    execute "UPDATE #{quote_table_name(table)} " \
            "SET #{quote_column_name(money)} = #{quote_column_name(cents)} / 100.0 " \
            "WHERE #{quote_column_name(cents)} IS NOT NULL"
    remove_column table, cents
  end
end
