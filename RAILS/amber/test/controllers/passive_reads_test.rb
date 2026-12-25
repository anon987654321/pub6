# frozen_string_literal: true

require "test_helper"

# A GET that writes asks passive_request? first. A hover prefetch or a crawler
# opens the link-in-bio page, follows a link and opens the inbox without anyone
# looking, so none of the three may count a view, count a click or mark a
# message read.
class PassiveReadsTest < ActionDispatch::IntegrationTest
  BROWSER = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15" }.freeze
  PREFETCH = BROWSER.merge("Sec-Purpose" => "prefetch").freeze
  CRAWLER = { "User-Agent" => "Googlebot/2.1 (+http://www.google.com/bot.html)" }.freeze

  setup do
    owner = User.strict_loading(false).create!(email_address: "pr-#{SecureRandom.hex(4)}@amber.test", password: "password123")
    profile = CreatorProfile.create!(user: owner, handle: "pr#{SecureRandom.hex(3)}", display_name: "Passiv", bio: "<p>hei</p>")
    @page = LinktreePage.create!(creator_profile: profile, slug: "passiv-#{SecureRandom.hex(3)}")
    @page.update!(published: true) if @page.respond_to?(:published=)
    @link = LinktreeLink.create!(linktree_page: @page, title: "Ut", url: "https://example.com/ut")
  end

  test "a person opening the link-in-bio page is counted once" do
    assert_difference -> { LinktreeEvent.where(event_type: "page_view").count }, 1 do
      get linktree_path(@page.slug), headers: BROWSER
    end
  end

  test "a prefetch or a crawler opening the page is not counted" do
    assert_no_difference -> { LinktreeEvent.count } do
      get linktree_path(@page.slug), headers: PREFETCH
      get linktree_path(@page.slug), headers: CRAWLER
    end
  end

  test "a person following a link is counted, and a prefetch is sent on without a count" do
    assert_difference -> { LinktreeEvent.where(event_type: "link_click").count }, 1 do
      get linktree_link_path(@link), headers: BROWSER
    end
    assert_redirected_to "https://example.com/ut"

    assert_no_difference -> { LinktreeEvent.count } do
      get linktree_link_path(@link), headers: PREFETCH
    end
    assert_redirected_to "https://example.com/ut"
  end

  test "a prefetch of the inbox leaves the unread messages unread" do
    alice = User.strict_loading(false).create!(email_address: "pa-#{SecureRandom.hex(4)}@amber.test", password: "password123")
    bob = User.strict_loading(false).create!(email_address: "pb-#{SecureRandom.hex(4)}@amber.test", password: "password123")
    Connection.create!(requester: alice, addressee: bob, status: "accepted")
    message = Message.create!(sender: bob, recipient: alice, body: "Hei")
    post session_path, params: { email_address: alice.email_address, password: "password123" }

    get messages_path, headers: PREFETCH
    assert_nil message.reload.read_at

    get messages_path, headers: BROWSER
    assert_not_nil message.reload.read_at
  end
end
