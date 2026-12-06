# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/web"

class TestWeb < Minitest::Test
  Request = Struct.new(:request_method, :path, :headers, :body) do
    def [](key) = headers[key]
  end

  Response = Struct.new(:status, :headers, :body) do
    def []=(key, value)
      headers[key] = value
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @provider = ScriptedProvider.new(
      act_reply, { text: "No tools used.\n\nstatus: INCONCLUSIVE", calls: [] }
    )
    @token = SecureRandom.hex(32)
    @app = Master::Web.new(port: 53187, token: @token, root: @dir,
                           provider: @provider, env: { "XDG_STATE_HOME" => @dir })
  end

  def teardown = FileUtils.rm_r(@dir)

  def act_reply
    { text: "", calls: [{ name: "write", id: "w1", args: { "path" => "bad.rb", "content" => "bad" } }] }
  end

  def request(method = "POST", path = "/turn", text: "/status", **overrides)
    body = JSON.generate(text: text)
    headers = {
      "host" => "127.0.0.1:53187", "origin" => "http://127.0.0.1:53187",
      "authorization" => "Bearer #{@token}", "content-type" => "application/json",
      "content-length" => body.bytesize.to_s
    }.merge(overrides.transform_keys(&:to_s))
    response = Response.new(200, {}, nil)
    @app.serve(Request.new(method, path, headers, body), response)
    response
  end

  def test_face_has_no_token_and_uses_hashed_content_policy
    response = request("GET", "/")
    assert_equal 200, response.status
    assert_includes response.body, 'id="face"'
    refute_includes response.body, @token
    assert_includes response.headers.fetch("Content-Security-Policy"), "frame-ancestors 'none'"
    assert_includes response.headers.fetch("Content-Security-Policy"), "'sha256-"
  end

  def test_particle_script_is_served_from_the_canonical_surface
    response = request("GET", "/particles.js")
    assert_equal 200, response.status
    assert_equal "text/javascript; charset=utf-8", response.headers.fetch("Content-Type")
    assert_includes response.body, "gl.drawArrays(gl.POINTS"
    assert_includes response.body, "webglcontextlost"
    assert_includes request("GET", "/").body, 'src="particles.js"'
  end

  def test_origin_host_token_and_body_limits_fail_closed
    assert_equal 403, request(host: "attacker.invalid").status
    assert_equal 403, request(origin: "http://attacker.invalid").status
    assert_equal 401, request(authorization: "Bearer incorrect").status
    assert_equal 413, request("POST", "/turn", "content-length": "1048577").status
    assert_empty @provider.requests
  end

  def test_browser_status_uses_cli_runtime
    response = request
    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal "PASS", payload.fetch("status")
    assert_includes payload.fetch("output"), "constitution"
  end

  def test_browser_refuses_repairs_and_unsolicited_model_tools
    response = request(text: "/fix MASTER")
    assert_equal "REFUSED", JSON.parse(response.body).fetch("status")
    assert_empty @provider.requests
    assert_equal 200, request(text: "hello").status
    assert_empty @provider.requests.first.fetch(:tools)
    refute File.exist?(File.join(@dir, "bad.rb"))
  end

  def test_browser_rejects_remote_provider_configuration
    assert_nil Master::Provider.from_env({ "MASTER_MODEL" => "openai:model" }, local_only: true)
    assert_nil Master::Provider.from_env({
      "MASTER_MODEL" => "gateway:model", "MASTER_GATEWAY_URL" => "http://example.invalid/v1"
    }, local_only: true)
  end
end
