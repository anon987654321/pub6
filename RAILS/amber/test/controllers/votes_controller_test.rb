# frozen_string_literal: true

require "test_helper"

# A vote is plus one or minus one. Anything else is a refused request, not a
# server error, and voting the same way twice takes the vote back.
class VotesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @author = member("author")
    @voter = member("voter")
    @post = Post.create!(user: @author, body: "Ny kåpe til høsten")
    post session_path, params: { email_address: @voter.email_address, password: "password" }
  end

  def member(name)
    User.strict_loading(false).create!(email_address: "#{name}-#{SecureRandom.hex(4)}@example.test", password: "password")
  end

  def vote(value) = post(post_vote_path(@post), params: { vote: { value: value } })

  test "an up vote is recorded" do
    assert_difference -> { Vote.count }, 1 do
      vote(1)
    end
    assert_equal 1, Vote.find_by(user: @voter, votable: @post).value
  end

  test "voting the same way again takes the vote back" do
    vote(1)

    assert_difference -> { Vote.count }, -1 do
      vote(1)
    end
  end

  test "a value that is neither plus nor minus one is refused, not a server error" do
    [ 5, 0, -2, "x" ].each do |bad|
      assert_no_difference -> { Vote.count } do
        vote(bad)
      end
      assert_response :unprocessable_entity, "value #{bad.inspect}"
    end
  end
end
