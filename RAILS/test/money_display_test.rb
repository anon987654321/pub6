# frozen_string_literal: true

require "minitest/autorun"
require_relative "../__shared/app/models/concerns/shared/money_display"

class MoneyDisplayTest < Minitest::Test
  M = Shared::MoneyDisplay

  def test_whole_kroner_drop_the_decimal
    assert_equal "kr\u00A03\u00A0500", M.format(350_000)
  end

  def test_ore_use_a_comma
    assert_equal "kr\u00A059,50", M.format(5950)
  end

  def test_large_amounts_keep_the_last_cent
    cents = 9_007_199_254_740_993
    assert_equal "kr\u00A090\u00A0071\u00A0992\u00A0547\u00A0409,93", M.format(cents)
    assert_equal "-90071992547409.93 USD", M.format(-cents, "USD")
  end

  def test_other_currencies_keep_the_iso_code
    assert_equal "12.00 USD", M.format(1200, "USD")
  end
end
