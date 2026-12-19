# frozen_string_literal: true

require "test_helper"

# The kind-first entry (posting-flows council, F8): what a comment is changes
# what its reader expects from it, so the kind is the first question on the
# form and rides with the comment everywhere it renders. A note stays a note
# — the default — and renders no chip, so existing threads read unchanged.
class CommentKindsTest < ActionDispatch::IntegrationTest
  def test_the_form_asks_the_kind_first_and_defaults_to_note
    port = seed_port
    sign_in(seed_user)

    get port_path(port)
    assert_response :success
    assert_select "fieldset.comment_kinds input[type=radio][name='comment[kind]']" do
      assert_select "[value=?]", "note"
      assert_select "[value=?]", "port"
      assert_select "[value=?]", "report"
      assert_select "[value=?]", "announcement"
    end
    assert_select "fieldset.comment_kinds input[checked=checked][value=?]", "note"
  end

  def test_a_problem_report_keeps_its_kind_and_reads_as_one
    port = seed_port
    sign_in(seed_user)

    post port_comments_path(port),
         params: { comment: { kind: "report", content: "devel/git 2.4 fails on sparc64: cc aborts in sha1" } },
         as: :turbo_stream
    assert_response :success
    assert_equal "report", port.comments.last.kind
  end

  def test_a_comment_without_a_kind_stays_a_note
    port = seed_port
    sign_in(seed_user)

    post port_comments_path(port), params: { comment: { content: "builds fine on arm64" } }, as: :turbo_stream
    assert_response :success
    assert_equal "note", port.comments.last.kind
  end

  def test_an_unknown_kind_is_refused_by_the_model_not_silently_stored
    port = seed_port
    sign_in(seed_user)

    post port_comments_path(port),
         params: { comment: { kind: "spam", content: "whatever" } },
         as: :turbo_stream
    assert_response :unprocessable_entity
    assert_not port.comments.exists?(content: "whatever")
  end

  def test_a_non_note_kind_wears_its_chip_and_a_note_wears_none
    port = seed_port
    user = seed_user
    note = Comment.create!(user: user, port: port, content: "builds fine on arm64")
    announced = Comment.create!(user: user, port: port, kind: "announcement", content: "2.5 released")

    get port_path(port)
    assert_response :success
    assert_select "#" + ActionView::RecordIdentifier.dom_id(announced) do
      assert_select "span.chip.comment_kind", text: I18n.t("comments.kinds.announcement")
    end
    assert_select "#" + ActionView::RecordIdentifier.dom_id(note) + " span.chip.comment_kind", count: 0
  end

  private

  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "password" }
  end

  def seed_user
    User.strict_loading(false).create!(email_address: "ck-#{SecureRandom.hex(4)}@bsdports.test", password: "password")
  end

  def seed_port
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel-#{SecureRandom.hex(4)}")
    Port.create!(platform:, category:, name: "git", version: "2.4", pkgpath: "devel/git")
  end
end
