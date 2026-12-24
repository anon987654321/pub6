# frozen_string_literal: true

require "test_helper"

# IndexNow reads the key from the root of the host, so the key file is a route,
# not a static asset: one deploy serves whatever INDEXNOW_KEY names.
class IndexNowKeysControllerTest < ActionDispatch::IntegrationTest
  KEY = "0123456789abcdef0123456789abcdef"

  def with_key(value)
    previous = ENV["INDEXNOW_KEY"]
    ENV["INDEXNOW_KEY"] = value
    yield
  ensure
    ENV["INDEXNOW_KEY"] = previous
  end

  test "serves the configured key at the root" do
    with_key(KEY) do
      get "/#{KEY}.txt"

      assert_response :success
      assert_equal "text/plain", response.media_type
      assert_equal "#{KEY}\n", response.body
    end
  end

  test "answers 404 for a key that does not match" do
    with_key(KEY) do
      get "/ffffffffffffffffffffffffffffffff.txt"

      assert_response :not_found
    end
  end

  test "answers 404 when no key is configured" do
    with_key(nil) do
      get "/#{KEY}.txt"

      assert_response :not_found
    end
  end

  test "does not shadow llms.txt" do
    get "/llms.txt"

    assert_response :success
    assert_equal "text/plain", response.media_type
  end
end
