# frozen_string_literal: true

require "test_helper"

class PostTest < ActiveSupport::TestCase
  test "a community post keeps its rich text body" do
    user = User.create!(email_address: "poster@example.com", password: "correct horse battery staple")
    category = Category.create!(name: "Mat", slug: "mat-post-test", type_of: "food")
    post = Post.create!(user:, category:, title: "Overskudd", body: "<p>Brød til henting</p>")

    assert_equal "Brød til henting", post.reload.body.to_plain_text
  end
end
