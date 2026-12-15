# frozen_string_literal: true

require "test_helper"

class WatchesControllerTest < ActionDispatch::IntegrationTest
  setup do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel")
    @git, @vim = %w[git vim].map do |name|
      Port.create!(platform:, category:, name:, version: "2.4", pkgpath: "devel/#{name}")
    end
  end

  test "a reader finds the ports they watch, and only those" do
    user = User.strict_loading(false).create!(email_address: "w-#{SecureRandom.hex(4)}@bsdports.test", password: "password")
    post session_path, params: { email_address: user.email_address, password: "password" }
    get watches_path
    assert_select "#watched-ports li", 0

    post watch_port_path(@git)
    get watches_path

    assert_select "#watched-ports a.port_name", text: "git", count: 1
    assert_select "#watched-ports a.port_name", text: "vim", count: 0
    assert_select "nav a[href=?][aria-current=page]", watches_path
  end

  test "a guest is sent to sign in" do
    get watches_path
    assert_redirected_to new_session_path
  end

  test "a port known only from the package index offers no build directory" do
    indexed = Port.create!(platform: @git.platform, category: @git.category, name: "fd", version: "1", pkgpath: "packages/fd")

    get port_path(indexed)
    assert_response :success
    assert_select "input[value*=?]", "make install", 0
    assert_no_match %r{/usr/ports/packages}, response.body
  end
end
