# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "securerandom"

class FaceTest < ActionDispatch::IntegrationTest
  setup do
    @state = Dir.mktmpdir
    @token = SecureRandom.hex(32)
    @previous = Rails.application.config.x.master_runtime
    runtime = Master::Web.new(port: 53188, token: @token, provider: nil,
      root: File.realpath(Rails.root.join("../..")), state_dir: @state,
      public_origin: "https://ai.brgen.no", env: {
        "MASTER_WEB_EMBED_ORIGINS" => "https://brgen.no",
        "XDG_STATE_HOME" => @state,
      })
    Rails.application.config.x.master_runtime = -> { runtime }
    host! "ai.brgen.no"
  end

  teardown do
    Rails.application.config.x.master_runtime = @previous
    FileUtils.remove_entry(@state)
  end

  test "Rails serves the face with shared tokens and preserves script bytes" do
    get "/"
    assert_response :success
    expected = File.read(Rails.root.join("index.html")).sub(
      "<style>", "<style>\n#{Master::Web.face_styles}").sub(
      'name="master-runtime" content="preview"', 'name="master-runtime" content="connected"')
    assert_equal expected.b, response.body.b
    assert_includes response.headers.fetch("content-security-policy"), "frame-ancestors 'none'"
    refute_includes response.body, @token

    { "particles.js" => Master::Web::PARTICLES, "speech.js" => Master::Web::SPEECH,
      "dot_navigation.js" => Master::Web::DOT_SCRIPT }.each do |name, path|
      get "/#{name}"
      assert_response :success
      assert_equal File.binread(path), response.body.b
    end
  end

  test "about is public and available in both languages" do
    get "/about"
    assert_response :success
    assert_includes response.body, "About MASTER"
    get "/about/nb"
    assert_response :success
    assert_includes response.body, "Om MASTER"
    refute_includes response.body, @token
  end

  test "terminal font is same-origin and served without rewriting bytes" do
    get "/"
    assert_includes response.headers.fetch("content-security-policy"), "font-src 'self'"
    get "/fonts/#{Master::Web::FONT_NAME}"
    assert_response :success
    assert_equal "font/woff2", response.media_type
    assert_equal File.binread(Master::Web::FONT), response.body.b
    assert_nil response.headers["access-control-allow-origin"]
    [ "https://ai.brgen.no", "null", "https://other.example" ].each do |origin|
      get "/fonts/#{Master::Web::FONT_NAME}", headers: { "Origin" => origin }
      assert_response :success
      assert_includes response.headers.fetch("vary").split(/,\s*/), "Origin"
      if origin == "https://other.example"
        assert_nil response.headers["access-control-allow-origin"]
      else
        assert_equal origin, response.headers.fetch("access-control-allow-origin")
      end
    end
  end

  test "embedded preview cannot use operator or device capabilities" do
    get "/preview"
    assert_response :success
    assert_includes response.body, 'name="master-runtime" content="embedded"'
    assert_includes response.headers.fetch("content-security-policy"), "connect-src 'none'"
    assert_includes response.headers.fetch("permissions-policy"), "microphone=()"
  end

  test "public turns preserve token origin and repair restrictions" do
    headers = { "Origin" => "https://ai.brgen.no", "Content-Type" => "application/json" }
    post "/turn", params: JSON.generate(text: "/status"), headers: headers
    assert_response :unauthorized
    headers["Authorization"] = "Bearer #{@token}"
    post "/turn", params: JSON.generate(text: "/fix MASTER"), headers: headers
    assert_response :success
    assert_equal "REFUSED", JSON.parse(response.body).fetch("status")

    headers["Origin"] = "https://invalid.example"
    post "/turn", params: JSON.generate(text: "/status"), headers: headers
    assert_response :forbidden
  end

  test "foreign host and unknown routes fail closed" do
    host! "invalid.example"
    get "/"
    assert_response :forbidden
    host! "ai.brgen.no"
    get "/missing"
    assert_response :not_found
  end

  # The face's clock, reduced-motion and visibility policy live in index.html
  # while particles.js owns rendering; the two files are served separately and
  # couple through globals. Pin the exact seam so a rename cannot break the
  # face silently: every particles.js symbol index.html calls must be defined
  # by particles.js.
  test "the index and particles.js agree on the globals seam" do
    index = File.read(Rails.root.join("index.html"))
    particles = File.read(Rails.root.join("particles.js"))

    %w[particleRenderer idleMaskPhase].each do |symbol|
      assert_includes index, symbol, "index.html no longer calls #{symbol}"
      assert_match(/\b(?:function\s+#{Regexp.escape(symbol)}\b|(?:const|let|var)\s+#{Regexp.escape(symbol)}\b)/, particles,
                   "particles.js no longer defines #{symbol}")
    end
  end
end
