# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/web"
require_relative "../../RAILS/master/probe"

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

  def test_about_is_public_localized_and_inert
    { "/about" => "en", "/about/nb" => "nb" }.each do |path, locale|
      response = request("GET", path, authorization: nil)
      assert_equal 200, response.status
      assert_includes response.body, %Q(<html lang="#{locale}">)
      assert_includes response.body, %Q(<link rel="canonical" href="http://127.0.0.1:53187#{path}">)
      assert_includes response.body, 'hreflang="nb" href="http://127.0.0.1:53187/about/nb"'
      assert_includes response.headers.fetch("Content-Security-Policy"), "default-src 'none'"
      refute_includes response.body, @token
      refute_includes response.body, "<script"
      assert_equal "", request("HEAD", path, authorization: nil).body
    end
    assert_equal 403, request("GET", "/about", host: "invalid.example").status
  end

  def test_face_with_an_unhashed_inline_block_refuses_to_start
    face = File.read(Master::Web::FACE, encoding: "UTF-8").sub("</body>", "<script>alert(1)</script></body>")
    read = File.method(:read)
    File.stub(:read, ->(path, *args, **kw) { path == Master::Web::FACE ? face : read.call(path, *args, **kw) }) do
      error = assert_raises(ArgumentError) { Master::Web.new(port: 53187, token: @token, root: @dir, provider: @provider) }
      assert_includes error.message, "exactly one inline <script>"
    end
  end

  def act_reply
    { text: "", calls: [{ name: "write", id: "w1", args: { "path" => "bad.rb", "content" => "bad" } }] }
  end

  def request(method = "POST", path = "/turn", text: "/status", session: nil, turn_id: nil, cursor: nil, speech_language: nil, **overrides)
    payload = { text: text, session: session }
    payload[:turn_id] = turn_id unless turn_id.nil?
    payload[:cursor] = cursor unless cursor.nil?
    payload[:speech_language] = speech_language unless speech_language.nil?
    body = JSON.generate(payload)
    headers = {
      "host" => "127.0.0.1:53187", "origin" => "http://127.0.0.1:53187",
      "authorization" => "Bearer #{@token}", "content-type" => "application/json",
      "content-length" => body.bytesize.to_s
    }.merge(overrides.transform_keys(&:to_s))
    response = Response.new(200, {}, nil)
    @app.serve(Request.new(method, path, headers, body), response)
    response
  end

  def test_cookie_session_restores_terminal_and_is_revoked_on_logout
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    headers = { host: "ai.brgen.no", origin: "https://ai.brgen.no" }
    assert_equal 401, request("POST", "/session", **headers, authorization: "Bearer wrong").status
    assert_equal 403, request("POST", "/session", host: "ai.brgen.no", origin: "https://other.example").status
    response = request("POST", "/session", **headers)
    assert_equal 200, response.status
    cookie = response.headers.fetch("Set-Cookie")
    assert_match(/\A__Host-master_session=[0-9a-f]{64};/, cookie)
    %w[HttpOnly Secure SameSite=Strict Path=/ Max-Age=43200].each { |flag| assert_includes cookie, flag }
    refute_includes cookie, @token
    refute_includes response.body, @token
    auth = headers.merge(authorization: nil, cookie: cookie.split(";").first)
    assert_equal 200, request(**auth).status
    fresh = request(text: "/new", **auth)
    assert_equal "PASS", JSON.parse(fresh.body).fetch("status")
    refute fresh.headers.key?("Set-Cookie"), "new conversation must not revoke authentication"
    assert_equal 200, request(**auth).status
    assert_session_revoked(auth)
  end

  def assert_session_revoked(auth)
    assert_equal 401, request(**auth.merge(authorization: "Bearer wrong")).status
    assert_equal 403, request(**auth.merge(origin: "https://other.example")).status
    assert_equal 401, request(**auth.merge(cookie: "__Host-master_session")).status
    assert_equal 401, request(**auth.merge(cookie: auth[:cookie] + "; " + auth[:cookie])).status
    assert_equal 401, request(**auth, "x-master-upstream" => "1").status
    logout = request(text: "/quit", **auth)
    assert_equal 200, logout.status
    assert_includes logout.headers.fetch("Set-Cookie"), "Max-Age=0"
    assert_equal 401, request(**auth).status
  end

  def test_cookie_session_expires_without_extending_on_use
    assert_equal 401, request("POST", "/session", authorization: nil).status, "the local surface still requires the token"
    @app.stub(:session_clock, 10) do
      response = request("POST", "/session")
      @cookie = response.headers.fetch("Set-Cookie").split(";").first
    end
    @app.stub(:session_clock, 10 + Master::Web::SESSION_TTL - 1) do
      assert_equal 200, request(authorization: nil, cookie: @cookie).status
    end
    @app.stub(:session_clock, 10 + Master::Web::SESSION_TTL) do
      assert_equal 401, request(authorization: nil, cookie: @cookie).status
    end
  end

  def test_production_never_discovers_models_even_when_requested
    env = { "XDG_STATE_HOME" => @dir, "MASTER_PRODUCTION" => "1", "MASTER_WEB_AUTO_MODEL" => "1" }
    Master::Provider.stub(:from_env, ->(*) { flunk "production model discovery" }) do
      @app = Master::Web.new(port: 53187, token: @token, root: @dir,
                             public_origin: "https://ai.brgen.no", env: env)
    end
    assert_equal "INCONCLUSIVE", JSON.parse(request(text: "hello", host: "ai.brgen.no", origin: "https://ai.brgen.no").body).fetch("status")
  end

  def test_visitors_without_a_model_get_a_free_public_reply
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir, "MASTER_PRODUCTION" => "1" })
    asked = []
    free = Object.new
    free.define_singleton_method(:reply) { |line| asked << line; "Hei, jeg er MASTER." }
    free.define_singleton_method(:available?) { true }
    free.define_singleton_method(:routes) { [] }
    @app.instance_variable_get(:@cli).instance_variable_set(:@public_compute, free)
    headers = { host: "ai.brgen.no", origin: "https://ai.brgen.no" }
    cookie = request("POST", "/session", **headers, authorization: nil).headers.fetch("Set-Cookie").split(";").first
    body = JSON.parse(request(text: "snakker du norsk?", **headers, authorization: nil, cookie: cookie).body)
    assert_equal ["PASS", "Hei, jeg er MASTER.", "public"], body.values_at("status", "reply", "lane")
    assert_equal ["snakker du norsk?"], asked
  end

  def visitor(asked: [], answer: ->(_line) { "Svar." })
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir, "MASTER_PRODUCTION" => "1" })
    free = Object.new
    free.define_singleton_method(:reply) { |line| asked << line; answer.call(line) }
    free.define_singleton_method(:available?) { true }
    free.define_singleton_method(:routes) { [] }
    @app.instance_variable_get(:@cli).instance_variable_set(:@public_compute, free)
    new_visitor
  end

  def new_visitor
    headers = { host: "ai.brgen.no", origin: "https://ai.brgen.no", authorization: nil }
    headers.merge(cookie: request("POST", "/session", **headers).headers.fetch("Set-Cookie").split(";").first)
  end

  def test_a_visitor_is_greeted_without_paths_or_configuration
    body = JSON.parse(request(**visitor).body)
    assert_includes body.fetch("output"), "the assistant of Brgen"
    assert_includes body.fetch("output"), "free public model"
    ["/", "constitution", "MASTER_MODEL", "receipts"].each { |part| refute_includes body.fetch("output").sub("/new", ""), part }

    operator = JSON.parse(request(host: "ai.brgen.no", origin: "https://ai.brgen.no").body)
    assert_includes operator.fetch("output"), "constitution"
  end

  def test_a_visitor_follow_up_carries_only_that_visitors_recent_turns
    asked = []
    first = visitor(asked: asked)
    second = new_visitor
    request(text: "hvor er Torget?", **first)
    request(text: "og åpningstider?", **first)
    request(text: "hei", **second)
    assert_equal "hvor er Torget?", asked[0]
    assert_includes asked[1], "Visitor: hvor er Torget?\nMASTER: Svar."
    assert asked[1].end_with?("og åpningstider?")
    assert_equal "hei", asked[2]
    8.times { |n| request(text: "spørsmål #{n}", **first) }
    assert_equal Master::CLI::PUBLIC_MEMORY, asked.last.scan("Visitor: ").size
    request(text: "x" * 9_000, **first)
    request(text: "kort", **first)
    assert_operator asked.last.bytesize, :<, 9_500
    request(text: "/new", **first)
    request(text: "ny", **first)
    assert_equal "ny", asked.last
  end

  def test_simultaneous_visitors_are_answered_in_turn_and_a_full_queue_is_refused
    gate = Queue.new
    first = visitor(answer: ->(line) { gate.pop; "svar på #{line}" })
    others = Array.new(Master::Web::TURN_WAITERS) { new_visitor }
    running = Thread.new { request(text: "a", **first) }
    sleep 0.01 until gate.num_waiting == 1
    queued = others.map.with_index do |who, index|
      Thread.new { request(text: "b#{index}", **who) }.tap do
        sleep 0.01 until @app.instance_variable_get(:@waiting).size == index + 1
      end
    end
    refused = request(text: "c", **first)
    assert_equal 409, refused.status
    assert_includes refused.body, "try again in a minute"
    (others.size + 1).times { gate << true }
    assert_equal "svar på a", JSON.parse(running.value.body).fetch("reply")
    assert_equal others.each_index.map { |index| "svar på b#{index}" }, queued.map { |thread| JSON.parse(thread.value.body).fetch("reply") }
  end

  def test_a_waiting_turn_gives_up_when_its_time_is_over
    who = visitor
    @app.instance_variable_get(:@lock).lock
    clock = [0, Master::Web::TURN_WAIT + 1]
    @app.stub(:session_clock, -> { clock.size > 1 ? clock.shift : clock.first }) do
      refute @app.send(:take_turn)
    end
    assert_empty @app.instance_variable_get(:@waiting)
    @app.instance_variable_get(:@lock).unlock
    assert_equal 200, request(**who).status
  end

  def test_face_has_no_token_and_uses_hashed_content_policy
    response = request("GET", "/")
    assert_equal 200, response.status
    assert_includes response.body, 'id="face"'
    refute_includes response.body, @token
    assert_includes response.headers.fetch("Content-Security-Policy"), "frame-ancestors 'none'"
    assert_includes response.headers.fetch("Content-Security-Policy"), "'sha256-"
  end

  def test_installable_face_caches_only_public_static_assets
    offline = request("GET", "/offline", authorization: nil)
    assert_equal 200, offline.status
    assert_includes offline.body, 'name="master-runtime" content="offline"'
    assert_includes offline.headers.fetch("Content-Security-Policy"), "connect-src 'none'"
    assert_includes offline.headers.fetch("Content-Security-Policy"), "worker-src 'none'"
    assert_includes offline.headers.fetch("Permissions-Policy"), "microphone=()"
    manifest = request("GET", "/manifest.webmanifest", authorization: nil)
    assert_equal "standalone", JSON.parse(manifest.body).fetch("display")
    assert_equal "image/svg+xml", request("GET", "/icon.svg", authorization: nil).headers.fetch("Content-Type")
    worker = request("GET", "/worker.js", authorization: nil)
    assert_match(/master-static-[a-f0-9]{64}/, worker.body)
    assert_includes worker.body, 'request.method !== "GET"'
    assert_includes worker.body, 'credentials: "omit"'
    refute_includes worker.body, @token
    refute_includes offline.body, @token
  end

  def test_shared_terminal_font_is_served_locally
    response = request("GET", "/fonts/#{Master::Web::FONT_NAME}")
    assert_equal 200, response.status
    assert_equal "font/woff2", response.headers.fetch("Content-Type")
    assert_equal File.binread(Master::Web::FONT), response.body.b
    assert_equal "http://127.0.0.1:53187", response.headers.fetch("Access-Control-Allow-Origin")
    assert_equal "Origin", response.headers.fetch("Vary")
    refute request("GET", "/fonts/#{Master::Web::FONT_NAME}", origin: "https://untrusted.invalid").headers.key?("Access-Control-Allow-Origin")
    assert_includes request("GET", "/").headers.fetch("Content-Security-Policy"), "font-src 'self'"
  end

  def test_particle_script_is_served_from_the_canonical_surface
    response = request("GET", "/particles.js")
    assert_equal 200, response.status
    assert_equal "text/javascript; charset=utf-8", response.headers.fetch("Content-Type")
    assert_includes response.body, "gl.drawArrays(gl.POINTS"
    assert_includes response.body, "webglcontextlost"
    assert_includes response.body, "const count = 3800;"
    assert_includes response.body, "let gpu = webgl(gpuCanvas, points);"
    assert_includes response.body, "for (const p of points)", "Canvas fallback uses the same point field"
    page = request("GET", "/").body
    assert_includes page, "((turnBusy ? 1 : 0) - signal)"
    assert_includes page, "signal = still ? 0 :"
    # Resting-face scheduling is interval-bound now (motionInterval), not the
    # old hardcoded 32 ms throttle the pin used to carry.
    assert_includes page, "now - lastDraw >= interval - 1"
    assert_includes page, "const interval = motionInterval(now);"
    assert_includes request("GET", "/").body, 'src="particles.js"'
    assert_includes request("GET", "/").body, 'src="speech.js"'
    assert_includes request("GET", "/").body, 'src="voice_dsp.js"'
    assert_includes request("GET", "/").body, 'src="dot_navigation.js"'
    assert_equal File.read(Master::Web::DOT_SCRIPT), request("GET", "/dot_navigation.js").body
    assert_includes request("GET", "/speech.js").body, "processLocally: true"
  end

  def test_voice_payload_declares_the_browser_buildable_lanes
    payload = JSON.parse(request("GET", "/voice.json").body)
    assert_equal %w[archivist archivist_nb engineer], payload.fetch("characters").keys.sort
    assert_equal({ "rate" => 0.92, "pitch" => 0.94 }, payload.fetch("characters").fetch("archivist"))
    assert_equal({ "rate" => 1.02, "pitch" => 1.08 }, payload.fetch("characters").fetch("engineer"))
    room = payload.fetch("room")
    assert_equal 116, room.fetch("carrier_hz")
    assert_equal 2.0, room.fetch("ratio")
    assert_equal 0.06, room.fetch("index")
    assert_equal({ "hz" => 0.18, "cents" => 7 }, room.fetch("wow"))
    assert_equal 0.035, room.fetch("gain")
    refute_includes request("GET", "/voice.json").body, @token
    assert_equal File.read(Master::Web::VOICE_DSP), request("GET", "/voice_dsp.js").body
    assert_includes request("GET", "/voice_dsp.js").body, "function roomTone"
  end

  def test_embedded_preview_does_not_expose_operator_surface
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no", env: {
                             "XDG_STATE_HOME" => @dir, "MASTER_WEB_EMBED_ORIGINS" => "https://brgen.no,https://amber.nu"
                           })
    preview = request("GET", "/preview", host: "ai.brgen.no")
    assert_equal 200, preview.status
    assert_includes preview.body, 'name="master-runtime" content="embedded"'
    refute_includes preview.body, @token
    assert_includes preview.headers.fetch("Content-Security-Policy"), "frame-ancestors https://brgen.no https://amber.nu"
    assert_includes preview.headers.fetch("Content-Security-Policy"), "connect-src 'none'"
    assert_includes preview.headers.fetch("Content-Security-Policy"), "form-action 'none'"
    assert_includes preview.headers.fetch("Permissions-Policy"), "microphone=()"
    root = request("GET", "/", host: "ai.brgen.no")
    assert_includes root.headers.fetch("Content-Security-Policy"), "frame-ancestors 'none'"
    assert_equal 403, request("POST", "/turn", host: "ai.brgen.no", origin: "https://brgen.no").status
  end

  def test_preview_origins_are_explicit_and_fail_closed
    assert_empty Master::Web.embed_origins({})
    %w[https://*.brgen.no http://brgen.no https://brgen.no/ https://brgen.no;].each do |origin|
      assert_raises(ArgumentError, URI::InvalidURIError) do
        Master::Web.embed_origins("MASTER_WEB_EMBED_ORIGINS" => origin)
      end
    end
    assert_includes request("GET", "/preview").headers.fetch("Content-Security-Policy"), "frame-ancestors 'none'"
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

  def test_browser_shares_safe_cli_commands_without_model_or_git
    ["/prompt", "/law", "/law PRESERVE_FIRST", "/help", "/quit"].each do |command|
      response = request(text: command)
      assert_equal 200, response.status
      assert_equal "PASS", JSON.parse(response.body).fetch("status"), command
    end
    ["/law --diff HEAD", "/law --audit", "/auth", "/fix MASTER"].each do |command|
      assert_equal "REFUSED", JSON.parse(request(text: command).body).fetch("status"), command
    end
    assert_empty @provider.requests
  end

  def test_browser_refuses_repairs_and_unsolicited_model_tools
    response = request(text: "/fix MASTER")
    assert_equal "REFUSED", JSON.parse(response.body).fetch("status")
    assert_empty @provider.requests
    assert_equal 200, request(text: "hello").status
    assert_equal Master::Agent::FILE_TOOLS, @provider.requests.first.fetch(:tools).map { |spec| spec[:name] },
                 "the operator is offered only read-only file tools"
    refute File.exist?(File.join(@dir, "bad.rb"))
  end

  def test_the_pasted_token_unlocks_the_read_only_commands_and_a_visitor_stays_out
    @provider = ScriptedProvider.new
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: @provider,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    visitor = { host: "ai.brgen.no", origin: "https://ai.brgen.no", authorization: nil }
    session = request("POST", "/session", **visitor)
    auth = visitor.merge(cookie: session.headers.fetch("Set-Cookie").split(";").first)

    assert_equal "REFUSED", JSON.parse(request(text: "/doctor", **auth).body).fetch("status")
    assert_equal "REFUSED", JSON.parse(request(text: "/todo", **auth).body).fetch("status")

    assert_equal "PASS", JSON.parse(request(text: " #{@token} ", **auth).body).fetch("status")
    ran = JSON.parse(request(text: "/doctor", **auth).body)
    refute_equal "REFUSED", ran.fetch("status")
    refute_empty ran.fetch("output"), "the command printed nothing to the transcript"
    assert_includes JSON.parse(request(text: "/help", **auth).body).fetch("reply"), "/todo"
    assert_equal "REFUSED", JSON.parse(request(text: "/fix MASTER", **auth).body).fetch("status")
    assert_equal "REFUSED", JSON.parse(request(text: "/dmesg --follow", **auth).body).fetch("status")
  end

  def test_public_visitors_connect_without_a_token_and_paste_it_for_file_tools
    @provider = ScriptedProvider.new({ text: "one\n\nstatus: PASS", calls: [] }, { text: "two\n\nstatus: PASS", calls: [] })
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: @provider,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    visitor = { host: "ai.brgen.no", origin: "https://ai.brgen.no", authorization: nil }
    session = request("POST", "/session", **visitor)
    assert_equal 200, session.status
    auth = visitor.merge(cookie: session.headers.fetch("Set-Cookie").split(";").first)
    assert_equal 200, request(text: "hello", **auth).status
    assert_empty @provider.requests.last.fetch(:tools), "visitors get no tools"
    assert_includes JSON.parse(request(text: "/help", **auth).body).fetch("reply"), "paste the operator token"

    wrong = request(text: "f" * 64, **auth)
    assert_equal "REFUSED", JSON.parse(wrong.body).fetch("status")
    granted = request(text: " #{@token} ", **auth)
    assert_equal "PASS", JSON.parse(granted.body).fetch("status")
    refute_includes granted.body, @token
    assert_equal 200, request(text: "hello again", **auth).status
    last = @provider.requests.last
    assert_equal Master::Agent::FILE_TOOLS, last.fetch(:tools).map { |spec| spec[:name] }
    assert_equal 1, last.fetch(:history).count { |message| message.to_s.include?("hello") }, "operator access starts a fresh conversation"
    refute @provider.requests.any? { |entry| entry.to_s.include?(@token) || entry.to_s.include?("f" * 64) }, "a pasted token never reaches a model"
  end

  def test_visitor_sessions_never_crowd_out_the_operator
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    headers = { host: "ai.brgen.no", origin: "https://ai.brgen.no" }
    first = request("POST", "/session", **headers, authorization: nil).headers.fetch("Set-Cookie").split(";").first
    Master::Web::VISITOR_LIMIT.times { assert_equal 200, request("POST", "/session", **headers, authorization: nil).status }
    assert_equal 401, request(**headers, authorization: nil, cookie: first).status, "the oldest visitor gives way"
    Master::Web::SESSION_LIMIT.times { assert_equal 200, request("POST", "/session", **headers).status }
    assert_equal 429, request("POST", "/session", **headers).status
  end

  def test_browser_refuses_native_release_staging_and_verification
    ["/deploy master --stage /nonexistent", "/deploy master --verify-stage /nonexistent #{'a' * 40}"].each do |command|
      response = request(text: command)
      assert_equal 200, response.status
      assert_equal "REFUSED", JSON.parse(response.body).fetch("status")
    end
    assert_empty @provider.requests
  end

  def test_public_rack_adapter_authenticates_and_disables_production_scans
    app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                          public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    body = JSON.generate(text: "/check MASTER")
    env = { "REQUEST_METHOD" => "POST", "PATH_INFO" => "/turn",
            "HTTP_HOST" => "ai.brgen.no", "HTTP_ORIGIN" => "https://ai.brgen.no",
            "HTTP_AUTHORIZATION" => "Bearer #{@token}", "CONTENT_TYPE" => "application/json",
            "CONTENT_LENGTH" => body.bytesize.to_s, "rack.input" => StringIO.new(body) }
    status, headers, payload = app.call(env)
    assert_equal 200, status
    assert_equal "REFUSED", JSON.parse(payload.join).fetch("status")
    assert_equal "application/json; charset=utf-8", headers.fetch("content-type")
    assert_equal 403, app.call(env.merge("HTTP_ORIGIN" => "https://example.invalid")).first
    assert_equal 401, app.call(env.merge("HTTP_AUTHORIZATION" => nil)).first
    assert_equal 403, app.call(env.merge("HTTP_HOST" => "127.0.0.1:53187")).first
    assert_equal 200, app.call(env.merge("REQUEST_METHOD" => "GET", "PATH_INFO" => "/up",
                                         "HTTP_HOST" => "127.0.0.1:53187")).first
  end

  def test_head_is_header_only_in_shared_dispatch
    get = request("GET", "/up")
    head = request("HEAD", "/up")
    assert_equal get.status, head.status
    assert_equal get.body.bytesize.to_s, head.headers.fetch("Content-Length")
    assert_equal "", head.body
    assert_equal "", request("HEAD", "/turn").body
    assert_equal 404, request("HEAD", "/turn").status
    assert_empty @provider.requests
  end

  def test_public_preview_font_allows_only_its_opaque_origin
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                           public_origin: "https://ai.brgen.no",
                           env: { "MASTER_WEB_EMBED_ORIGINS" => "https://brgen.no" })
    path = "/fonts/#{Master::Web::FONT_NAME}"
    assert_equal "null", request("GET", path, host: "ai.brgen.no", origin: "null").headers.fetch("Access-Control-Allow-Origin")
    refute request("GET", path, host: "ai.brgen.no", origin: "https://untrusted.invalid").headers.key?("Access-Control-Allow-Origin")
    refute request("GET", "/up", host: "ai.brgen.no", origin: "null").headers.key?("Access-Control-Allow-Origin")
  end

  def test_public_health_answers_relayd_head_probe
    app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                          public_origin: "https://ai.brgen.no", env: { "XDG_STATE_HOME" => @dir })
    status, _headers, body = app.call("REQUEST_METHOD" => "HEAD", "PATH_INFO" => "/up")
    assert_equal 200, status
    assert_equal "", body.join
    assert_equal 404, app.call("REQUEST_METHOD" => "HEAD", "PATH_INFO" => "/turn", "HTTP_HOST" => "ai.brgen.no").first
  end

  def test_rack_bodyless_requests_and_missing_post_body
    env = {"REQUEST_METHOD" => "GET", "PATH_INFO" => "/up", "HTTP_HOST" => "127.0.0.1:53187"}
    assert_equal 200, @app.call(env).first
    post = env.merge("REQUEST_METHOD" => "POST", "PATH_INFO" => "/turn",
                     "HTTP_ORIGIN" => "http://127.0.0.1:53187", "HTTP_AUTHORIZATION" => "Bearer #{@token}",
                     "CONTENT_TYPE" => "application/json", "CONTENT_LENGTH" => "12")
    assert_equal 413, @app.call(post).first
  end

  def test_public_runtime_uses_release_root_and_stable_external_state
    path = File.join(@dir, "access")
    File.write(path, "#{@token}\n")
    File.chmod(0o600, path)
    env = { "MASTER_WEB_ORIGIN" => "https://ai.brgen.no",
            "MASTER_WEB_TOKEN_FILE" => path, "XDG_STATE_HOME" => @dir,
            "MASTER_PRODUCTION" => "1", "MASTER_MODEL" => "not-a-provider" }
    app = Master::Web.public_from_env(env)
    cli = app.instance_variable_get(:@cli)
    assert_equal File.realpath(File.dirname(Master::ROOT)), cli.instance_variable_get(:@root)
    assert_equal File.join(File.realpath(@dir), "master", "web"), cli.send(:state_dir)
    assert_nil cli.instance_variable_get(:@provider)
    assert_raises(ArgumentError) { Master::Web.public_from_env(env.merge("XDG_STATE_HOME" => ".")) }
    assert_raises(ArgumentError) { Master::Web.public_from_env(env.merge("XDG_STATE_HOME" => Master::ROOT)) }
  end

  def test_public_configuration_requires_private_token_and_https_origin
    path = File.join(@dir, "access")
    File.write(path, "#{@token}\n")
    File.chmod(0o600, path)
    assert_equal @token, Master::Web.public_token(path)
    File.chmod(0o644, path)
    assert_raises(ArgumentError) { Master::Web.public_token(path) }
    %w[http://ai.brgen.no https://ai.brgen.no/ https://ai.brgen.no:444 https://user@ai.brgen.no].each do |origin|
      assert_raises(ArgumentError) { Master::Web.public_host(origin) }
    end
  end

  def test_staging_probe_requires_exact_source_and_inline_hashes
    response = Response.new(200, {}, "<script>example()</script><style>body { margin: 0 }</style>")
    def response.code = status.to_s
    def response.fetch(key) = headers.fetch(key)
    script = Digest::SHA256.base64digest("example()")
    style = Digest::SHA256.base64digest("body { margin: 0 }")
    response["content-security-policy"] = "script-src 'sha256-#{script}'; style-src 'sha256-#{style}'"
    output, = capture_io do
      FaceProbe.verify_asset(response, response.body.dup, "/")
      FaceProbe.verify_inline_policy(response)
    end
    assert_includes output, Digest::SHA256.hexdigest(response.body)
    capture_io do
      assert_raises(RuntimeError) { FaceProbe.verify_asset(response, "stale source", "/") }
    end
    response["content-security-policy"] = "script-src 'self'"
    assert_raises(RuntimeError) { FaceProbe.verify_inline_policy(response) }
  end

  def test_falcon_rehearsal_uses_the_host_configuration
    assert_equal ["bundle", "exec", "falcon", "host"], FaceProbe.rehearsal_command("falcon")
    config = File.read(File.join(FaceProbe::WEB, "falcon.rb"))
    assert_includes config, "count 1"
    assert_includes config, "127.0.0.1"
    assert_includes config, "Master::ProductionHost.detected?"
    assert_includes config, "port == 53188"
  end

  def test_staging_transport_rejects_unknown_adapter
    assert_raises(ArgumentError) { FaceProbe.rehearse({}, transport: "unknown") }
  end

  def test_staging_probe_refuses_production_port_before_reading_credentials
    error = assert_raises(ArgumentError) do
      FaceProbe.run("MASTER_WEB_ORIGIN" => "https://ai.brgen.no", "MASTER_WEB_PORT" => "53187")
    end
    assert_includes error.message, "53188"
  end

  def ingress_request(message: "hello", session_key: "amber:1", channel: "messenger", **overrides)
    body = JSON.generate(message: message, session_key: session_key, channel: channel)
    headers = {
      "host" => "127.0.0.1:53187", "authorization" => "Bearer #{@ingress_token}",
      "content-type" => "application/json", "content-length" => body.bytesize.to_s
    }.merge(overrides.transform_keys(&:to_s))
    response = Response.new(200, {}, nil)
    @app.serve(Request.new("POST", "/ingress/webhook/rails_master", headers, body), response)
    response
  end

  def enable_ingress(provider)
    @ingress_token = SecureRandom.hex(32)
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           public_origin: "https://ai.brgen.no", env: {
                             "XDG_STATE_HOME" => @dir, "MASTER_WEB_INGRESS" => "1",
                             "MASTER_INGRESS_TOKEN" => @ingress_token
                           })
  end

  def test_public_face_never_relays_third_party_messages
    @ingress_token = SecureRandom.hex(32)
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, public_origin: "https://ai.brgen.no", env: {
                             "XDG_STATE_HOME" => @dir, "MASTER_WEB_INGRESS" => "1", "MASTER_INGRESS_TOKEN" => @ingress_token,
                             "MASTER_MODEL" => "relay:claude", "MASTER_RELAY_DIR" => File.join(@dir, "relay")
                           })
    assert_equal 503, request("GET", "/ingress/health").status
    assert_equal 503, ingress_request.status
    refute Dir.exist?(File.join(@dir, "relay"))
  end

  def test_ingress_is_disabled_by_default
    assert_equal 404, request("GET", "/ingress/health").status
    assert_empty @provider.requests
  end

  def test_ingress_uses_separate_credential_and_independent_transcripts
    model = ScriptedProvider.new({text: "first answer", calls: []}, {text: "second answer", calls: []})
    enable_ingress(model)
    assert_equal 200, request("GET", "/ingress/health").status
    assert_equal 401, ingress_request(authorization: "Bearer #{@token}").status
    assert_equal 403, ingress_request(origin: "https://ai.brgen.no").status
    assert_equal 403, ingress_request(message: "/fix MASTER").status
    assert_equal 400, ingress_request(session_key: "").status
    assert_empty model.requests
    first = ingress_request(message: "private first transcript")
    second = ingress_request(message: "different transcript", session_key: "brgen:2")
    assert_equal "first answer", JSON.parse(first.body).fetch("output")
    assert_equal "second answer", JSON.parse(second.body).fetch("output")
    assert_equal [{role: :user, text: "private first transcript"}], model.requests.first.fetch(:history)
    assert_equal [{role: :user, text: "different transcript"}], model.requests.last.fetch(:history)
    model.requests.each { |entry| assert_empty entry.fetch(:tools) }
    assert_equal 401, request("POST", "/turn", host: "ai.brgen.no", origin: "https://ai.brgen.no",
                              authorization: "Bearer #{@ingress_token}").status
  end

  def test_ingress_rejects_tool_bearing_response
    model = ScriptedProvider.new(act_reply)
    enable_ingress(model)
    response = ingress_request
    assert_equal 502, response.status
    refute JSON.parse(response.body).fetch("ok")
    refute File.exist?(File.join(@dir, "bad.rb"))
  end

  def test_ingress_admission_is_bounded
    model = ScriptedProvider.new
    enable_ingress(model)
    Master::WebIngress::RATE.times { assert_equal 200, ingress_request.status }
    assert_equal 429, ingress_request.status
    assert_equal Master::WebIngress::RATE, model.requests.size
  end

  def test_ingress_rejects_shared_operator_credential
    assert_raises(ArgumentError) do
      Master::Web.new(port: 53187, token: @token, root: @dir, provider: @provider,
                      env: {"XDG_STATE_HOME" => @dir, "MASTER_WEB_INGRESS" => "1", "MASTER_INGRESS_TOKEN" => @token})
    end
  end

  def test_browser_conversations_are_isolated_and_logout_resets_only_one
    provider = ScriptedProvider.new(*Array.new(4) { { text: "Hello.\n\nstatus: INCONCLUSIVE", calls: [] } })
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           env: { "XDG_STATE_HOME" => @dir })
    first, second = "a" * 32, "b" * 32
    request(text: "first message", session: first)
    request(text: "second message", session: second)
    request(text: "first follow-up", session: first)
    request(text: "/new", session: first)
    request(text: "fresh message", session: first)
    histories = provider.requests.map { |entry| entry.fetch(:history).select { |row| row[:role] == :user }.map { |row| row[:text] } }
    assert_equal [["first message"], ["second message"], ["first message", "first follow-up"], ["fresh message"]], histories
  end

  def test_turn_identity_rejects_non_string_values_and_requires_session
    [false, true, 1, [], {}, "", "x" * 32].each do |identity|
      response = request(text: "/status", session: "a" * 32, turn_id: identity)
      assert_equal 400, response.status, "invalid identity #{identity.inspect}"
    end
    assert_equal 400, request(text: "/status", turn_id: "a" * 32).status
    assert_equal 200, request(text: "/status", session: "a" * 32, turn_id: "b" * 32).status
  end

  def test_speech_is_opt_in_and_uses_the_native_prose_shaping_without_changing_reply
    reply = "Version v1.2.3, 12/12.\n\nstatus: INCONCLUSIVE"
    provider = ScriptedProvider.new(*Array.new(2) { { text: reply, calls: [] } })
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           env: { "XDG_STATE_HOME" => @dir })
    plain = JSON.parse(request(text: "first").body)
    refute plain.key?("spoken")
    shaped = JSON.parse(request(text: "second", speech_language: "nb").body)
    assert_equal reply, shaped.fetch("reply")
    assert_equal Master::Voice.spoken(reply, language: "nb"), shaped.fetch("spoken")
    assert_includes shaped.fetch("spoken"), "12 av 12"
    assert_equal 400, request(text: "invalid", speech_language: "xx").status
    assert_equal 2, provider.requests.size
  end

  def test_expired_browser_session_cannot_receive_completed_reply
    entered, release = Queue.new, Queue.new
    provider = ScriptedProvider.new
    provider.define_singleton_method(:chat) do |system:, history:, tools:|
      entered << true
      release.pop
      { text: "Private reply.\n\nstatus: INCONCLUSIVE", calls: [] }
    end
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           env: { "XDG_STATE_HOME" => @dir })
    now = 0
    @app.define_singleton_method(:session_clock) { now }
    cookie = request("POST", "/session").headers.fetch("Set-Cookie").split(";").first
    pending = Thread.new { request(text: "question", authorization: nil, cookie: cookie) }
    Timeout.timeout(5) { entered.pop }
    now = Master::Web::SESSION_TTL + 1
    release << true
    response = Timeout.timeout(5) { pending.value }
    assert_equal 401, response.status
    refute_includes response.body, "Private reply."
  ensure
    if pending&.alive?
      release << true
      pending.join(5)
    end
  end

  def test_progress_is_session_scoped_and_uses_utf8_byte_cursors
    entered, release = Queue.new, Queue.new
    provider = blocking_stream_provider(entered, release)
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           env: { "XDG_STATE_HOME" => @dir })
    session, turn_id = "a" * 32, "c" * 32
    pending = Thread.new { request(text: "hello", session: session, turn_id: turn_id) }
    Timeout.timeout(5) { entered.pop }
    assert_equal 404, request(text: "/progress", session: "b" * 32, turn_id: turn_id, cursor: 0).status
    assert_equal 404, request(text: "/progress", session: session, turn_id: "d" * 32, cursor: 0).status
    assert_equal 400, request(text: "/progress", session: session, turn_id: turn_id, cursor: -1).status
    assert_equal 409, request(text: "/progress", session: session, turn_id: turn_id, cursor: 5).status
    progress = JSON.parse(request(text: "/progress", session: session, turn_id: turn_id, cursor: 0).body)
    assert_equal({ "delta" => "Hei å", "cursor" => 6, "state" => "running" }, progress)
    release << true
    assert_includes JSON.parse(Timeout.timeout(5) { pending.value }.body).fetch("reply"), "Hei å verden"
    assert_equal 404, request(text: "/progress", session: session, turn_id: turn_id, cursor: 6).status
  ensure
    if pending&.alive?
      release << true
      pending.join(5)
    end
  end

  def blocking_stream_provider(entered, release)
    provider = ScriptedProvider.new
    provider.define_singleton_method(:chat_stream) do |system:, history:, tools:, control:|
      control.publish("Hei å")
      entered << true
      release.pop
      control.publish(" verden")
      { text: "Hei å verden\n\nstatus: INCONCLUSIVE", calls: [] }
    end
    provider
  end

  def test_stop_is_turn_and_session_scoped_and_rolls_back_only_cancelled_history
    entered, release = Queue.new, Queue.new
    histories = []
    provider = stop_history_provider(entered, release, histories)
    @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: provider,
                           env: { "XDG_STATE_HOME" => @dir })
    session, turn_id = "a" * 32, "c" * 32
    request(text: "first", session: session)
    pending = Thread.new { request(text: "cancel this", session: session, turn_id: turn_id) }
    Timeout.timeout(5) { entered.pop }
    assert_stop_scope_refused(session, turn_id)
    stopped = request(text: "/stop", session: session, turn_id: turn_id)
    assert_equal "PASS", JSON.parse(stopped.body).fetch("status")
    assert_match(/provider may still be computing/, JSON.parse(stopped.body).fetch("reason"))
    release << true
    final = JSON.parse(Timeout.timeout(5) { pending.value }.body)
    assert_cancelled_result(final)
    request(text: "next", session: session)
    assert_equal [["first"], ["first", "cancel this"], ["first", "next"]], histories
    assert_equal "REFUSED", JSON.parse(request(text: "/stop", session: session, turn_id: turn_id).body).fetch("status")
  ensure
    if pending&.alive?
      release << true
      pending.join(5)
    end
  end

  def stop_history_provider(entered, release, histories)
    provider = ScriptedProvider.new
    provider.define_singleton_method(:chat) do |system:, history:, tools:|
      histories << history.select { |row| row[:role] == :user }.map { |row| row[:text] }
      if histories.size == 2
        entered << true
        release.pop
      end
      { text: "Answer.\n\nstatus: INCONCLUSIVE", calls: [] }
    end
    provider
  end

  def assert_stop_scope_refused(session, turn_id)
    wrong = request(text: "/stop", session: "b" * 32, turn_id: turn_id)
    assert_equal "REFUSED", JSON.parse(wrong.body).fetch("status")
    wrong = request(text: "/stop", session: session, turn_id: "d" * 32)
    assert_equal "REFUSED", JSON.parse(wrong.body).fetch("status")
  end

  def assert_cancelled_result(final)
    assert_equal "INCONCLUSIVE", final.fetch("status")
    assert_empty final.fetch("reply")
    assert_match(/provider-side cancellation unverified/, final.fetch("reason"))
  end

  def test_offhost_transport_only_admits_conversation_and_logout
    requests = []
    transport = ->(body) do
      requests << JSON.parse(body)
      { "status" => "PASS", "reason" => "reply received", "reply" => "Hello", "output" => "private diagnostics" }
    end
    upstream = Master::WebUpstream.new(origin: "https://worker.example", token: "private", transport: transport)
    session = "a" * 32
    assert_equal "REFUSED", upstream.turn("/fix MASTER", session: session).status
    assert_empty requests
    assert_equal "Hello", upstream.turn("hello", session: session).reply
    assert_equal "PASS", upstream.turn("/quit", session: session).status
    assert_equal [{ "text" => "hello", "session" => session }, { "text" => "/quit", "session" => session }], requests
    assert_equal "REFUSED", upstream.turn("/stop", session: session).status
    assert_equal "PASS", upstream.turn("/stop", session: session, turn_id: "d" * 32).status
    assert_equal({ "text" => "/stop", "session" => session, "turn_id" => "d" * 32 }, requests.last)
    assert_raises(ArgumentError) { Master::WebUpstream.new(origin: "http://worker.example", token: "private") }
  end

  def test_offhost_transport_fails_closed
    [->(_) { raise Timeout::Error }, ->(_) { nil }, ->(_) { { "status" => "PASS" } }].each do |transport|
      upstream = Master::WebUpstream.new(origin: "https://worker.example", token: "private", transport: transport)
      assert_equal "INCONCLUSIVE", upstream.turn("hello", session: nil).status
    end
  end

  def test_public_upstream_requires_separate_private_credential_and_routes_only_text
    path = write_upstream_token(@dir, "b" * 64)
    env = { "XDG_STATE_HOME" => @dir, "MASTER_WEB_UPSTREAM_ORIGIN" => "https://worker.example",
            "MASTER_WEB_UPSTREAM_TOKEN_FILE" => path }
    calls = []
    upstream = Master::WebUpstream.new(origin: "https://worker.example", token: "b" * 64, transport: ->(body) do
      calls << JSON.parse(body)
      { "status" => "PASS", "reason" => "remote reply", "reply" => "Hello" }
    end)
    Master::WebUpstream.stub(:new, upstream) do
      @app = Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                             public_origin: "https://ai.brgen.no", env: env)
    end
    headers = { host: "ai.brgen.no", origin: "https://ai.brgen.no" }
    assert_upstream_rejects_bad_requests(headers)
    assert_upstream_routes_text(headers, calls)
    File.write(path, "#{@token}\n")
    assert_raises(ArgumentError) do
      Master::Web.new(port: 53187, token: @token, root: @dir, provider: nil,
                      public_origin: "https://ai.brgen.no", env: env)
    end
  end

  def write_upstream_token(dir, token)
    path = File.join(dir, "upstream-token")
    File.open(path, "w", 0o600) { |file| file.puts(token) }
    path
  end

  def assert_upstream_rejects_bad_requests(headers)
    assert_equal 401, request(text: "hello", **headers, authorization: "Bearer wrong").status
    assert_equal 400, request(text: "hello", **headers, session: "bad").status
    assert_equal 400, request(text: "hello", **headers).status
    assert_equal 403, request(text: "hello", session: "c" * 32, **headers, "x-master-upstream" => "1").status
  end

  def assert_upstream_routes_text(headers, calls)
    assert_equal "REFUSED", JSON.parse(request(text: "/fix MASTER", **headers).body).fetch("status")
    assert_includes JSON.parse(request(**headers).body).fetch("output"), "availability unverified"
    assert_empty calls
    assert_equal "Hello", JSON.parse(request(text: "hello", session: "c" * 32, **headers).body).fetch("reply")
    assert_equal [{ "text" => "hello", "session" => "c" * 32 }], calls
  end

  def test_browser_rejects_remote_provider_configuration
    assert_nil Master::Provider.from_env({ "MASTER_MODEL" => "openai:model" }, local_only: true)
    assert_nil Master::Provider.from_env({
      "MASTER_MODEL" => "gateway:model", "MASTER_GATEWAY_URL" => "http://example.invalid/v1"
    }, local_only: true)
  end
end
