# frozen_string_literal: true

require "test_helper"

# A reply names its parent in a form field. A parent on another post would put
# the reply inside a thread its writer may not be able to read, so the parent
# has to live on the same post.
class CommentTest < ActiveSupport::TestCase
  def member(name)
    User.strict_loading(false).create!(email_address: "#{name}-#{SecureRandom.hex(4)}@example.test", password: "password")
  end

  setup do
    @author = member("author")
    @post = Post.create!(user: @author, body: "Ny kåpe til høsten")
    @elsewhere = Post.create!(user: @author, body: "Et annet innlegg")
    @root = Comment.create!(user: @author, commentable: @post, content: "Fin!")
    @foreign_root = Comment.create!(user: @author, commentable: @elsewhere, content: "Privat tråd")
  end

  test "a reply under a comment on the same post is valid" do
    reply = Comment.new(user: @author, commentable: @post, content: "Takk", parent_id: @root.id)

    assert_predicate reply, :valid?
  end

  test "a reply cannot name a parent that lives on another post" do
    reply = Comment.new(user: @author, commentable: @post, content: "Snik", parent_id: @foreign_root.id)

    assert_not_predicate reply, :valid?
    assert_includes reply.errors.attribute_names, :parent_id
  end

  test "a top-level comment needs no parent" do
    assert_predicate Comment.new(user: @author, commentable: @post, content: "Hei"), :valid?
  end
end
