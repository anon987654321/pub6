# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/rails/operator/capture"

# An onion skin needs at least two layers. The guard runs before vips loads,
# so a thin request fails on its own terms instead of on a missing library.
class TestOnion < Minitest::Test
  def test_no_layer_is_refused_without_loading_the_image_library
    error = assert_raises(ArgumentError) { Master::Onion.compose([], "/tmp/onion") }

    assert_includes error.message, "at least two layers"
  end

  def test_one_layer_is_refused_as_a_thin_request
    error = assert_raises(ArgumentError) { Master::Onion.compose(["/tmp/one.png"], "/tmp/onion") }

    assert_includes error.message, "at least two layers"
  end
end
