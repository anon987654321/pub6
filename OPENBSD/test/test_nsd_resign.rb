# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
load File.expand_path("../mirror/usr/local/bin/nsd-resign", __dir__)

class NsdResignTest < Minitest::Test
  def test_serial_ordering
    assert_equal 2026120702, next_serial(2026120701, 2026120701)
    assert_equal 2026120801, next_serial(2026120801, 2026120701)
    assert_equal 2026120703, next_serial(2026120701, 2026120702)
    assert_equal 0, next_serial(0xffffffff, 0xffffffff)
    assert_equal 1, next_serial(1, 0xffffffff)
    assert_raises(ArgumentError) { next_serial(1 << 31, 0) }
    assert_equal 42, next_serial(42, nil)
  end

  def test_native_soa_parser_rejects_missing_ambiguous_and_invalid_serials
    valid = "example.org. 3600 IN SOA ns.example.org. hostmaster.example.org. 2026120701 1800 900 604800 86400\n"
    stub(:native_output, valid) { assert_equal 2026120701, soa_serial("zone") }
    ["", valid * 2, valid.sub("2026120701", "4294967296")].each do |output|
      stub(:native_output, output) { assert_raises(ArgumentError) { soa_serial("zone") } }
    end
  end
end
