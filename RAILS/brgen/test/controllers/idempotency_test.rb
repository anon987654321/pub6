# frozen_string_literal: true

require "test_helper"

# The offline queue reads 409 as "the server already has it" and drops the
# record, so a write that did not happen must never leave its key claimed.
class IdempotencyTest < ActionDispatch::IntegrationTest
  setup do
    host! "brgen.no"
    @store = ActiveSupport::Cache::MemoryStore.new
    @headers = { "X-Idempotency-Key" => "0123456789abcdef0123456789abcdef" }
    city = City.find_by!(domain: "brgen.no")
    @user = User.create!(email_address: "once-#{SecureRandom.hex(4)}@example.com", password: "password12345", city:, guest: false)
    @post = ActsAsTenant.with_tenant(city) { Post.create!(user: @user, title: "Tråd", content: "…") }
    post session_path, params: { email_address: @user.email_address, password: "password12345" }
  end

  test "a write stopped by a later check can be sent again" do
    with_cache do
      2.times do
        post post_comments_path("no-such-post"), params: { comment: { content: "Hei" } }, headers: @headers
        assert_response :not_found
      end
    end
  end

  test "a completed write is replayed, not run twice" do
    with_cache do
      assert_difference -> { Comment.count }, 1 do
        2.times { post post_comments_path(@post), params: { comment: { content: "Hei" } }, headers: @headers }
      end
      assert_not_equal 409, response.status
    end
  end

  private

  def with_cache
    original = Rails.cache
    Rails.cache = @store
    yield
  ensure
    Rails.cache = original
  end
end
