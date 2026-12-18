# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/rails/layout_harness"

# A probe that cannot see its grid reads the same column count at every width.
# It would confirm any conversion by staying still, so the harness refuses it.
class TestLayoutHarness < Minitest::Test
  def rows(*counts)
    counts.each_with_index.map { |tracks, index| [320 + index, { "tracks" => tracks }] }
  end

  def test_a_probe_that_sees_one_column_everywhere_is_an_error
    error = assert_raises(RuntimeError) { LayoutHarness.check!("deal_grid", rows(1, 1, 1)) }

    assert_includes error.message, "deal_grid"
    assert_includes error.message, "cannot see the grid"
  end

  def test_a_probe_that_sees_a_break_point_passes
    assert_equal 3, LayoutHarness.check!("item_detail", rows(1, 1, 2)).size
  end

  def test_missing_chromium_names_the_recovery
    original = ENV["CHROMIUM"]
    ENV["CHROMIUM"] = "/nonexistent/chromium"

    error = assert_raises(RuntimeError) { LayoutHarness.chromium }

    assert_includes error.message, "set CHROMIUM"
  ensure
    ENV["CHROMIUM"] = original
  end

  def test_every_probe_marks_a_node_to_measure
    refute_empty LayoutHarness::PROBES

    LayoutHarness::PROBES.each_value do |probe|
      assert_includes probe.fetch(:markup), "data-measure"
    end
  end
end
