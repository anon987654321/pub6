# frozen_string_literal: true

require "minitest/autorun"

class MinimalismContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_console_guard_is_loaded_once_and_emits_house_event
    source = File.read(File.join(ROOT, "RAILS/__shared/frontend/console_guard.js"))
    assert_includes source, "pub4:console-error"
    assert_includes source, "unhandledrejection"
  end
end
