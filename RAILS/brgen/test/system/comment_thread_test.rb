# frozen_string_literal: true

require "application_system_test_case"

# The comment thread on posts#show in a browser: the Reply disclosure, a
# finished reply, the collapse toggle, and live comments that arrive while the
# reader is above the end of the thread (comment_thread_controller,
# live_comments_controller).
class CommentThreadTest < ApplicationSystemTestCase
  include CityHostSystemTest

  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    @city = City.find_by!(domain: "brgen.no")
    @author = User.strict_loading(false).create!(
      email_address: "thread-#{SecureRandom.hex(4)}@brgen.no", username: "traad_#{SecureRandom.hex(3)}",
      password: "password123", city: @city, guest: false, email_verified_at: Time.current,
    )
    @post = ActsAsTenant.with_tenant(@city) { Post.create!(user: @author, title: "Tråd", content: "…", city: @city) }
    @root = Comment.create!(user: @author, commentable: @post, content: "<p>Første kommentar</p>")
  end

  def sign_in
    visit_city(nil, "/")
    decline_optional_cookies
    sign_in_on_city(@author)
  end

  # Comment#broadcast_to_thread reaches the page once its stream is subscribed.
  def await_live_thread
    assert_selector "turbo-cable-stream-source[connected]", visible: :all, wait: 10
  end

  def active_element_inside?(selector)
    page.evaluate_script("document.activeElement && document.activeElement.closest(#{selector.to_json}) !== null")
  end

  test "opening Reply puts the caret in the reply editor" do
    sign_in
    visit_city(nil, post_path(@post))

    find("#reply_disclosure_comment_#{@root.id} > summary").click

    assert wait_until { active_element_inside?("#reply_form_#{@root.id}") }, "focus stayed off the reply editor"
  end

  test "a finished reply closes its disclosure and takes focus" do
    sign_in
    visit_city(nil, post_path(@post))

    find("#reply_disclosure_comment_#{@root.id} > summary").click
    editor = find("#reply_form_#{@root.id} .tiptap_area[contenteditable=true]", wait: 10)
    editor.send_keys("Et svar")
    find("#reply_form_#{@root.id} input[type=submit]").click

    reply = nil
    assert wait_until { reply = Comment.find_by(parent_id: @root.id) }, "the reply was not saved"
    assert_selector "#replies_comment_#{@root.id} #comment_#{reply.id}", wait: 5
    assert_no_selector "#reply_disclosure_comment_#{@root.id}[open]"
    assert wait_until { active_element_inside?("#comment_#{reply.id}") }, "the new reply did not take focus"
  end

  # The writer gets a comment twice: their own copy, and the neutral one everyone
  # gets. Either can land first, or both within a frame, before either is drawn.
  test "the writer keeps their own copy and is not told their comment is new" do
    [ %w[own neutral], %w[neutral own] ].each do |order|
      [ 300, 3000 ].each do |height|
        visit_city(nil, post_path(@post))
        assert_selector "#comment_#{@root.id}"
        append_copies(order, height:)

        assert_no_selector "turbo-stream", visible: :all
        assert_selector "#comment_0", text: "own", count: 1
        assert_no_selector ".comments_new_chip", visible: true
      end
    end
  end

  test "the collapse toggle hides a comment and its replies and counts them" do
    first = Comment.create!(user: @author, commentable: @post, content: "<p>Svar én</p>", parent_id: @root.id)
    Comment.create!(user: @author, commentable: @post, content: "<p>Svar to</p>", parent_id: first.id)
    visit_city(nil, post_path(@post))

    toggle = find("#comment_#{@root.id} > article > header > button.comment_collapse")
    assert_equal "true", toggle["aria-expanded"]
    toggle.click

    assert_equal "false", toggle["aria-expanded"]
    assert_equal I18n.t("comments.expand_replies.other").sub("%{count}", "2"), toggle.text
    assert_no_selector "#comment_#{@root.id} > article > .comment_body", visible: true
    assert_no_selector "#replies_comment_#{@root.id}", visible: true
    status = find("#comment_#{@root.id} > article > header > [role=status]", visible: :all)
    assert_equal I18n.t("comments.hidden_replies.other").sub("%{count}", "2"), status.text(:all)

    toggle.click
    assert_selector "#comment_#{@root.id} > article > .comment_body", text: "Første kommentar"
    assert_selector "#replies_comment_#{@root.id}", visible: true
  end

  test "a live comment waits behind a chip while the reader is above the end" do
    long = "<p>#{"Lang kommentar. " * 20}</p>"
    25.times { Comment.create!(user: @author, commentable: @post, content: long) }
    visit_city(nil, post_path(@post))
    decline_optional_cookies
    page.execute_script("window.scrollTo(0, 0)")

    await_live_thread
    late = Comment.create!(user: @author, commentable: @post, content: "<p>Kom sent</p>")

    label = I18n.t("comments.new_comments.one").sub("%{count}", "1")
    chip = find("button.comments_new_chip", text: label, wait: 5)
    assert_no_selector "#comment_#{late.id}"

    chip.click
    assert_selector "#comment_#{late.id}", text: "Kom sent", wait: 5
    assert_no_selector "button.comments_new_chip", visible: true
  end

  test "a live comment lands straight away when the reader is at the end" do
    visit_city(nil, post_path(@post))
    decline_optional_cookies
    scroll_to(find("#comments", visible: :all), align: :bottom)
    # The controller holds a comment back when the thread's bottom edge is below
    # the viewport, so this test is only about a reader at the end. The page
    # scrolls inside .app_shell, and content that loads late above the thread
    # grows the page after a single scroll: this keeps scrolling to the bottom
    # until the end is really in view, which is what a reader does.
    scrolled = wait_until(5) do
      evaluate_script(<<~JS)
        (() => {
          const shell = document.querySelector(".app_shell")
          if (shell) shell.scrollTo(0, shell.scrollHeight)
          window.scrollTo(0, document.body.scrollHeight)
          return document.querySelector("[data-live-comments-target=thread]").getBoundingClientRect().bottom <= innerHeight
        })()
      JS
    end
    assert scrolled, "the thread's end did not come into view"
    await_live_thread
    late = Comment.create!(user: @author, commentable: @post, content: "<p>Rett inn</p>")

    assert_selector "#comment_#{late.id}", text: "Rett inn", wait: 5
    assert_no_selector "button.comments_new_chip", visible: true
  end

  # A thread `height` pixels tall, so its end is in view or below it.
  def append_copies(order, height:)
    page.execute_script(<<~JS)
      document.querySelector("[data-live-comments-target=thread]").style.cssText =
        "position: absolute; top: 0; height: #{height}px"
      for (const copy of #{order.to_json}) {
        document.body.insertAdjacentHTML("beforeend",
          `<turbo-stream action="append" target="replies_comment_#{@root.id}" ` +
          `${copy === "neutral" ? "data-viewer-neutral" : ""}><template>` +
          `<div id="comment_0">${copy}</div></template></turbo-stream>`)
      }
    JS
  end
end
