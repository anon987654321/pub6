# frozen_string_literal: true

module MoneyInOre
  extend ActiveSupport::Concern

  # "1 299,50", "1.299,50" and "1299.5" are one amount. Text that is no amount
  # goes to the column as it is, where the numericality validation refuses it.
  def self.cents(value)
    return if value.blank?

    amount = value.to_s.gsub(/[[:space:]]/, "")
    amount = amount.delete(".").tr(",", ".") if amount.include?(",")
    (BigDecimal(amount) * 100).round.to_i
  rescue ArgumentError
    value
  end

  class_methods do
    def money_reader(column)
      cents_col = "#{column}_cents"

      define_method(column) do
        cents = public_send(cents_col)
        cents.nil? ? nil : cents / 100.0
      end

      define_method("#{column}?") do
        public_send(cents_col).present?
      end

      define_method("#{column}=") do |value|
        public_send("#{cents_col}=", MoneyInOre.cents(value))
      end
    end
  end
end
