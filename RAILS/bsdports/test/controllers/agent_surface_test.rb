# frozen_string_literal: true

require "test_helper"

# Answer engines get a plain-text twin beside the HTML page: an llms.txt index
# for the site and a markdown twin for each port. The HTML page stays canonical
# and the twin says so in a Link header.
class AgentSurfaceTest < ActionDispatch::IntegrationTest
  setup do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel")
    @port = Port.create!(platform:, category:, name: "git", version: "2.45.0", pkgpath: "devel/git",
                         comment: "distributed version control", homepage: "https://git-scm.com/")
  end

  test "llms.txt indexes the public surface as plain text" do
    get "/llms.txt"

    assert_response :success
    assert_equal "text/plain", response.media_type
    assert_includes response.body, "# Bsdports"
    assert_includes response.body, "## Search"
  end

  test "a port has a markdown twin that names its HTML page" do
    get "/ports/#{@port.to_param}/markdown"

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_includes response.headers["Link"], %(rel="alternate"; type="text/html")
    assert_includes response.headers["Link"], port_url(@port)
    assert_includes response.body, "# git — OpenBSD port"
    # Self-contained answer, not a pointer at "above".
    assert_includes response.body, "No ports in the indexed tree currently depend on git."
    assert_includes response.body, "No security advisories are currently recorded for git."
  end

  test "the twin also answers at the .md suffix" do
    get "/ports/#{@port.to_param}.md"

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_includes response.body, "# git — OpenBSD port"
  end

  test "the HTML page names its twin in a Link header" do
    get port_path(@port)

    assert_response :success
    assert_equal "text/html", response.media_type
    assert_includes response.headers["Link"], port_markdown_url(@port)
    assert_includes response.headers["Link"], %(type="text/markdown)
  end

  test "an explicit markdown Accept gets the twin instead of the page" do
    get port_path(@port), headers: { "Accept" => "text/markdown" }

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_includes response.body, "# git — OpenBSD port"
  end

  test "a browser Accept still gets the HTML page" do
    get port_path(@port), headers: { "Accept" => "text/html,application/xhtml+xml" }

    assert_response :success
    assert_equal "text/html", response.media_type
  end
end
