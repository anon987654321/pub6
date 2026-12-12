# frozen_string_literal: true

module Shared
  # Keep integer minor units exact, including amounts beyond float precision.
  module MoneyDisplay
    module_function

    def format(cents, currency = "NOK")
      cents = cents.to_i
      whole, fraction = cents.abs.divmod(100)
      decimal = fraction.to_s.rjust(2, "0")
      code = currency.to_s.upcase
      unless code.empty? || code == "NOK"
        return "#{cents.negative? ? "-" : ""}#{whole}.#{decimal} #{code}"
      end

      grouped = whole.to_s.reverse.gsub(/(\d{3})(?=\d)/, "\\1\u00A0").reverse
      body = fraction.zero? ? grouped : "#{grouped},#{decimal}"
      "#{cents.negative? ? "−" : ""}kr\u00A0#{body}"
    end
  end
end
