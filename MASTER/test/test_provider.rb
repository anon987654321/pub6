# frozen_string_literal: true

require_relative "helper"

class TestProvider < Minitest::Test
  def setup
    Master::Provider.circuit_clear!
  end

  def teardown
    Master::Provider.circuit_clear!
  end
  HISTORY = [
    { role: :user, text: "fix" },
    { role: :assistant, text: "", calls: [{ id: "t1", name: "read", args: { "path" => "a.rb" } }] },
    { role: :tool, id: "t1", name: "read", result: "x = 1" }
  ].freeze

  def provider(format, http)
    Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: format, http: http)
  end

  def ollama_provider(http)
    Master::Provider.new(name: "ollama", model: "fixture", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai, http: http)
  end

  def ollama_reply(http, tools:)
    Master::Provider.stub(:installed_local_models, ["fixture:latest"]) do
      ollama_provider(http).chat(system: "S", history: [], tools: tools)
    end
  end

  def test_schema_reaches_the_openai_body_only_when_supported
    schema = { "type" => "object" }
    seen = nil
    http = ->(_url, body, _headers) do
      seen = body
      { "choices" => [{ "message" => { "content" => "ok" } }] }
    end
    provider(:openai, http).chat(system: "S", history: [], tools: [], schema: schema)
    assert_equal({ type: "json_schema", json_schema: schema }, seen[:response_format])
    refute provider(:anthropic, http).supports_schema?
  end


  def retry_response(code, retry_after: nil)
    response = Net::HTTPResponse.new("1.1", code.to_s, "fixture")
    response["Retry-After"] = retry_after if retry_after
    response.body = "fixture body"
    response.instance_variable_set(:@read, true)
    response
  end

  def ok_response
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response.body = JSON.generate("choices" => [{ "message" => { "content" => "ok" } }])
    response.instance_variable_set(:@read, true)
    response
  end

  def post_http(responses)
    posts = []
    http = Object.new
    http.define_singleton_method(:post) do |_path, _body, _headers|
      posts << 1
      response = responses.shift
      response.is_a?(StandardError) ? raise(response) : response
    end
    [http, posts]
  end

  def run_post(model, http)
    waits = []
    Master::Provider.stub(:retry_wait, ->(seconds) { waits << seconds }) do
      Net::HTTP.stub(:start, ->(*_args, **_kwargs, &block) { block.call(http) }) do
        yield model
      end
    end
    waits
  end

  def test_post_honors_a_bounded_provider_retry_after
    http, posts = post_http([retry_response(429, retry_after: "0.02"), ok_response])
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    waits = run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    assert_equal 2, posts.size
    assert_in_delta 0.02, waits.first, 1e-6
    assert Master::Provider.circuits.fetch("p:m").fetch(:failures).zero?
  end

  def test_retry_after_is_capped
    http, = post_http([retry_response(429, retry_after: "120"), ok_response])
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    waits = run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    assert_operator waits.first, :<=, Master::Provider::RETRY_AFTER_CAP_S
  end

  def test_permanent_responses_are_never_retried_or_counted
    http, posts = post_http([retry_response(400)])
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    error = assert_raises(Master::Provider::Error) do
      run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    end
    assert_match(/HTTP 400/, error.message)
    assert_equal 1, posts.size
    assert_nil Master::Provider.circuits["p:m"]
  end

  def test_transient_failures_retry_then_record_a_circuit_failure
    http, posts = post_http([retry_response(500)] * 3)
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    error = assert_raises(Master::Provider::Error) do
      run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    end
    assert_match(/HTTP 500/, error.message)
    assert_equal Master::Provider::RETRIES + 1, posts.size
    assert_equal 1, Master::Provider.circuits.fetch("p:m").fetch(:failures)
  end

  def test_repeated_failures_open_a_circuit_that_refuses_new_calls
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    3.times { Master::Provider.circuit_failure(model.label) }
    http, posts = post_http([ok_response])
    error = assert_raises(Master::Provider::Error) do
      run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    end
    assert_match(/circuit open/, error.message)
    assert_empty posts
  end

  def test_a_cooled_circuit_recovers_after_a_successful_call
    model = Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: :openai)
    Master::Provider.circuits[model.label] = { failures: Master::Provider::CIRCUIT_THRESHOLD, opened_at: nil }
    refute Master::Provider.circuit_open?(model.label)
    http, posts = post_http([ok_response])
    run_post(model, http) { model.chat(system: "S", history: [], tools: []) }
    assert_equal 1, posts.size
    assert_equal 0, Master::Provider.circuits.fetch(model.label).fetch(:failures)
  end

  def test_ollama_recovers_tool_calls_embedded_in_content
    read = { name: "read", description: "read", parameters: {} }
    http = ->(*) do
      { "choices" => [{ "message" => { "content" => JSON.generate(
        { "name" => "read", "arguments" => { "path" => "a.rb" } }
      ) } }] }
    end
    reply = ollama_reply(http, tools: [read])
    assert_equal 1, reply.fetch(:calls).size
    assert_equal "read", reply.fetch(:calls).first[:name]
    assert_equal({ "path" => "a.rb" }, reply.fetch(:calls).first[:args])
    assert_equal "", reply.fetch(:text)
  end

  def test_ollama_keeps_surrounding_text_around_recovered_tool_call
    read = { name: "read", description: "read", parameters: {} }
    content = "checking\n" + JSON.generate({ "name" => "read", "arguments" => { "path" => "a.rb" } }) + "\ndone"
    http = ->(*) { { "choices" => [{ "message" => { "content" => content } }] } }
    reply = ollama_reply(http, tools: [read])
    assert_equal ["read"], reply.fetch(:calls).map { |call| call[:name] }
    assert_equal "checking\ndone", reply.fetch(:text)
  end

  def test_ollama_strips_tool_json_only_when_no_tools_were_offered
    content = "status: PASS\n" + JSON.generate({ "name" => "read", "arguments" => { "path" => "a.rb" } }) + "\nend"
    http = ->(*) { { "choices" => [{ "message" => { "content" => content } }] } }
    reply = ollama_reply(http, tools: [])
    assert_equal [], reply.fetch(:calls)
    assert_equal "status: PASS\nend", reply.fetch(:text)
  end

  def test_free_policy_disables_paid_provider_construction_and_ollama_discovery
    %w[MASTER_FREE_MODEL MASTER_FIX_FREE_ONLY].each do |marker|
      env = { marker => "1", "MASTER_AUTO_INSTALL_MODELS" => "1",
              "MASTER_LOCAL_MODELS" => "old", "ANTHROPIC_API_KEY" => "fixture" }
      refute Master::Provider.local_models?(env)
      assert_nil Master::Provider.from_env(env)
      assert_raises(Master::Provider::Error) do
        Master::Provider.from_env(env.merge("MASTER_MODEL" => "anthropic:paid"))
      end
      assert_raises(Master::Provider::Error) do
        Master::Provider.from_env(env.merge("MASTER_MODEL" => "ollama:old"))
      end
    end
    assert Master::Provider.free_policy?("MASTER_MODEL" => "oxllm:smart")
    assert Master::Provider.free_policy?("MASTER_MODEL" => "freellmapi:auto")
    refute Master::Provider.free_policy?("MASTER_MODEL" => "relay:glm")
  end

  def test_gateway_uses_only_its_explicit_key_and_secure_endpoint
    env = { "MASTER_MODEL" => "gateway:fixture", "MASTER_LLM_GATEWAY_KEY" => "other" }
    assert_empty Master::Provider.from_env(env).send(:openai_headers)
    env["MASTER_GATEWAY_API_KEY"] = "fixture"
    expected = { "Authorization" => "Bearer fixture" }
    assert_equal expected, Master::Provider.from_env(env).send(:openai_headers)
    assert_equal expected, Master::Provider.from_env(env.merge("MASTER_GATEWAY_URL" => "https://example.invalid/v1")).send(:openai_headers)
    assert_raises(Master::Provider::Error) do
      Master::Provider.from_env(env.merge("MASTER_GATEWAY_URL" => "http://example.invalid/v1"))
    end
  end

  def test_free_gateway_repository_access_requires_both_explicit_permissions
    env = { "MASTER_MODEL" => "oxllm:smart", "MASTER_FIX_FREE_ONLY" => "1" }
    model = Master::Provider.from_env(env)
    refute model.repository_access?(env)
    env["MASTER_ALLOW_EXTERNAL_REPAIR"] = "1"
    refute model.repository_access?(env)
    env["MASTER_FREE_GATEWAYS_ONLY"] = "1"
    assert model.repository_access?(env)
    paid = Master::Provider.new(name: "openai", model: "paid", key: "fixture",
      base: "https://api.openai.com/v1", format: :openai)
    refute paid.repository_access?(env)
    pool = Master::Provider.new(name: "freellmpool", model: "auto", key: nil,
      base: "http://127.0.0.1:8081/v1", format: :openai)
    refute pool.repository_access?(env)
    assert Master::Provider.from_env(env.merge("MASTER_MODEL" => "freellmapi:auto",
      "FREELLMAPI_API_KEY" => "fixture")).repository_access?(env)
  end

  def test_paid_remote_repair_requires_a_named_host
    env = { "MASTER_ALLOW_EXTERNAL_REPAIR" => "1", "MASTER_GATEWAY_UPSTREAM" => "paid" }
    deepseek = Master::Provider.new(name: "deepseek", model: "deepseek-chat", key: "fixture",
      base: "https://api.deepseek.com", format: :openai)
    refute deepseek.repository_access?(env)
    env["MASTER_GATEWAY_DISCLOSURE_HOST"] = "api.deepseek.com"
    assert deepseek.repository_access?(env)
    refute deepseek.repository_access?(env.merge("MASTER_GATEWAY_DISCLOSURE_HOST" => "example.invalid"))
    refute deepseek.repository_access?(env.merge("MASTER_GATEWAY_UPSTREAM" => "free"))
    refute deepseek.repository_access?(env.merge("MASTER_ALLOW_EXTERNAL_REPAIR" => "0"))
    keyless = Master::Provider.new(name: "deepseek", model: "deepseek-chat", key: nil,
      base: "https://api.deepseek.com", format: :openai)
    refute keyless.repository_access?(env)
    loopback = Master::Provider.new(name: "gateway", model: "fixture", key: "fixture",
      base: "http://127.0.0.1:60000/v1", format: :openai)
    refute loopback.repository_access?(env.merge("MASTER_GATEWAY_DISCLOSURE_HOST" => "127.0.0.1"))
  end

  def test_injected_and_nonlocal_transports_keep_complete_reply_contract
    http = ->(*) { { "choices" => [{ "message" => { "content" => "ok" } }] } }
    assert_equal({ text: "ok", calls: [] }, provider(:openai, http).chat_stream(system: "S", history: [], tools: [], control: Object.new))
  end

  def stream_fixture(frames, control:)
    chunks = frames.join.b.bytes.each_slice(7).map { |bytes| bytes.pack("C*") }
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response["content-type"] = "text/event-stream"
    response.define_singleton_method(:read_body) { |&block| chunks.each(&block) }
    http = Object.new
    http.define_singleton_method(:max_retries=) { |value| raise "retry not disabled" unless value.zero? }
    http.define_singleton_method(:request) do |request, &block|
      raise "stream not requested" unless JSON.parse(request.body)["stream"] == true
      block.call(response)
    end
    model = Master::Provider.new(name: "gateway", model: "fixture", key: nil, base: "http://127.0.0.1:8080/v1", format: :openai)
    Net::HTTP.stub(:start, ->(*args, **kwargs, &block) { block.call(http) }) do
      model.chat_stream(system: "S", history: [], tools: [], control: control)
    end
  end

  def stream_control(parts, cancelled: false)
    Object.new.tap do |control|
      control.define_singleton_method(:cancelled?) { cancelled }
      control.define_singleton_method(:publish) { |part| parts << part; true }
    end
  end

  def test_stream_preserves_split_utf8_and_ignores_reasoning
    parts = []
    frames = [
      "data: #{JSON.generate(choices: [{ delta: { reasoning_content: "private", content: "Hei å" } }])}\r\n\r\n",
      "data: #{JSON.generate(choices: [{ delta: { content: " verden" } }])}\n\n",
      "data: #{JSON.generate(choices: [{ delta: {}, finish_reason: "stop" }])}\n\n",
      "data: [DONE]\n\n"
    ]
    assert_equal({ text: "Hei å verden", calls: [] }, stream_fixture(frames, control: stream_control(parts)))
    assert_equal ["Hei å", " verden"], parts
  end

  def test_stream_refuses_incomplete_and_tool_bearing_replies
    incomplete = ["data: #{JSON.generate(choices: [{ delta: { content: "partial" } }])}\n\n"]
    assert_raises(Master::Provider::Error) { stream_fixture(incomplete, control: stream_control([])) }
    tools = ["data: #{JSON.generate(choices: [{ delta: { tool_calls: [{ id: "t" }] } }])}\n\n"]
    assert_raises(Master::Provider::Error) { stream_fixture(tools, control: stream_control([])) }
    assert_raises(Master::Provider::Error) { stream_fixture(incomplete, control: stream_control([], cancelled: true)) }
  end

  def test_anthropic_wire_format_round_trip
    sent = nil
    http = lambda do |url, body, headers|
      sent = [url, body, headers]
      { "content" => [{ "type" => "text", "text" => "ok" },
                      { "type" => "tool_use", "id" => "t2", "name" => "run", "input" => { "command" => "ls" } }] }
    end
    reply = provider(:anthropic, http).chat(system: "S", history: HISTORY, tools: Master::Tools::SPECS)
    url, body, headers = sent
    assert_equal "https://example.invalid/v1/messages", url
    assert_equal "k", headers["x-api-key"]
    assert_equal "tool_result", body[:messages].last[:content].first[:type]
    assert_equal({ text: "ok", calls: [{ id: "t2", name: "run", args: { "command" => "ls" } }] }, reply)
  end

  def test_openai_wire_format_round_trip
    sent = nil
    http = lambda do |_url, body, headers|
      sent = [body, headers]
      { "choices" => [{ "message" => { "content" => nil, "tool_calls" => [
        { "id" => "t2", "function" => { "name" => "read", "arguments" => "{\"path\":\"b.rb\"}" } }
      ] } }] }
    end
    reply = provider(:openai, http).chat(system: "S", history: HISTORY, tools: Master::Tools::SPECS)
    body, headers = sent
    assert_equal "Bearer k", headers["Authorization"]
    assert_equal %w[system user assistant tool], body[:messages].map { |m| m[:role] }
    assert_equal({ "path" => "b.rb" }, reply[:calls].first[:args])
  end

  def test_openai_reports_cache_reads_as_part_of_input
    http = ->(*) do
      { "choices" => [{ "message" => { "content" => "ok" } }],
        "usage" => { "prompt_tokens" => 100, "completion_tokens" => 3,
                     "prompt_tokens_details" => { "cached_tokens" => 80 } } }
    end
    _, log = capture_io do
      assert_equal({ text: "ok", calls: [] }, provider(:openai, http).chat(system: "S", history: [], tools: []))
    end
    assert_includes log, "tokens0: p:m: input 100; cache_read 80; output 3 (provider reported)"
    assert_includes log, "80/100 input tokens reused (80.0%)"
  end

  def test_anthropic_reports_separate_input_and_cache_counts
    http = ->(*) do
      { "content" => [{ "type" => "text", "text" => "ok" }],
        "usage" => { "input_tokens" => 20, "cache_read_input_tokens" => 80,
                     "cache_creation_input_tokens" => 0, "output_tokens" => 3 } }
    end
    _, log = capture_io { provider(:anthropic, http).chat(system: "S", history: [], tools: []) }
    assert_includes log, "tokens0: p:m: uncached_input 20; cache_read 80; cache_write 0; output 3 (provider reported)"
    assert_includes log, "80/100 input tokens reused (80.0%)"
  end

  def test_cache_share_needs_consistent_counts_and_includes_writes
    a = provider(:anthropic, nil)
    b = provider(:openai, nil)
    _, log = capture_io do
      a.send(:log_usage, "input_tokens" => 10, "cache_read_input_tokens" => 10)
      b.send(:log_usage, "prompt_tokens" => 0, "prompt_tokens_details" => { "cached_tokens" => 0 })
      b.send(:log_usage, "prompt_tokens" => 3, "prompt_tokens_details" => { "cached_tokens" => 4 })
    end
    refute_includes log, "input tokens reused"
    _, log = capture_io do
      a.send(:log_usage, "input_tokens" => 10, "cache_read_input_tokens" => 10, "cache_creation_input_tokens" => 20)
    end
    assert_includes log, "10/40 input tokens reused (25.0%)"
  end

  def test_missing_or_malformed_usage_is_not_invented_or_logged
    [nil, [], { "prompt_tokens" => -1, "completion_tokens" => "private response", "prompt_tokens_details" => [] }].each do |usage|
      http = ->(*) { { "choices" => [{ "message" => { "content" => "ok" } }], "usage" => usage } }
      _, log = capture_io { provider(:openai, http).chat(system: "S", history: [], tools: []) }
      refute_includes log, "tokens0:"
      refute_includes log, "private response"
    end
  end

  def test_environment_selects_the_provider
    assert_nil Master::Provider.from_env({})
    assert_equal "anthropic:claude-opus-5-6", Master::Provider.from_env("ANTHROPIC_API_KEY" => "k").label
    assert_equal "ollama:qwen3.5:0.8b", Master::Provider.from_env("MASTER_MODEL" => "ollama:qwen3.5:0.8b").label
    assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => "openai:gpt") }
    assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => "nope:x") }
  end

  def test_relay_hands_each_turn_to_an_attended_session
    Dir.mktmpdir do |dir|
      env = { "MASTER_MODEL" => "relay:claude", "MASTER_RELAY_DIR" => dir, "MASTER_RELAY_ALLOW_EXTERNAL" => "1" }
      assert_nil Master::Provider.from_env(env, local_only: true)
      relay = Master::Provider.from_env(env)
      assert_equal "relay:claude", relay.label
      refute relay.local_repair?(env)
      assert relay.attended_repair?(env)
      refute relay.attended_repair?(env.merge("MASTER_RELAY_ALLOW_EXTERNAL" => "0"))
      refute relay.attended_repair?(env.merge("MASTER_RELAY_DIR" => "#{dir}/other"))
      refute relay.attended_repair?(env.reject { |key, _| key == "MASTER_RELAY_DIR" })
      answer = Thread.new do
        sleep 0.05 until File.file?(File.join(dir, "request-0001.json"))
        reply = File.join(dir, "reply-0001.json")
        File.write(reply, JSON.generate("choices" => [{ "message" => { "content" => "PASS" } }]))
        File.chmod(0o600, reply)
      end
      assert_equal({ text: "PASS", calls: [] }, relay.chat(system: "S", history: HISTORY, tools: []))
      answer.join
      assert_equal "S", JSON.parse(File.read(File.join(dir, "request-0001.json"))).dig("messages", 0, "content")
      assert_equal 0o600, File.stat(File.join(dir, "request-0001.json")).mode & 0o777
      late = Master::Provider.from_env(env.merge("MASTER_RELAY_TIMEOUT" => "0"))
      assert_raises(Master::Provider::Error) { late.chat(system: "S", history: [], tools: []) }
    end
    assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => "relay:claude") }
  end

  def test_relay_collision_preserves_existing_request_and_removes_temporary_bytes
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request-0001.json")
      File.write(request, "existing")
      assert_raises(Errno::EEXIST) { Master::Provider.write_relay_request(request, { private: "fixture" }) }
      assert_equal "existing", File.read(request)
      assert_equal [File.basename(request)], Dir.children(dir)
    end
  end

  def test_interrupted_relay_serialization_leaves_no_temporary_bytes
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request-0001.json")
      JSON.stub(:pretty_generate, ->(*) { raise Interrupt }) do
        assert_raises(Interrupt) { Master::Provider.write_relay_request(request, {}) }
      end
      assert_empty Dir.children(dir)
    end
  end

  def test_relay_publishes_complete_private_single_link_request
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request-0001.json")
      Master::Provider.write_relay_request(request, { "fixture" => "data" })
      assert_equal({ "fixture" => "data" }, JSON.parse(File.read(request)))
      assert_equal 0o600, File.stat(request).mode & 0o777
      assert_equal 1, File.stat(request).nlink
      assert_equal [File.basename(request)], Dir.children(dir)
    end
  end

  def test_relay_refuses_shared_reply_inode
    Dir.mktmpdir do |dir|
      relay_dir = File.join(dir, "relay")
      Dir.mkdir(relay_dir, 0o700)
      shared = File.join(dir, "shared.json")
      File.write(shared, "{}")
      relay = Master::Provider.relay(relay_dir, 2)
      answer = Thread.new do
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
        until File.file?(File.join(relay_dir, "request-0001.json"))
          raise "request missing" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

          sleep 0.01
        end
        File.link(shared, File.join(relay_dir, "reply-0001.json"))
      end
      error = assert_raises(Master::Provider::Error) { relay.call(nil, {}, {}) }
      assert_equal "unsafe relay reply", error.message
      assert_equal "{}", File.read(shared)
    ensure
      answer&.join
    end
  end

  def test_relay_refuses_group_readable_reply
    Dir.mktmpdir do |dir|
      relay_dir = File.join(dir, "relay")
      Dir.mkdir(relay_dir, 0o700)
      reply = File.join(relay_dir, "reply-0001.json")
      File.write(reply, '{"fixture":true}')
      File.chmod(0o640, reply)
      error = assert_raises(Master::Provider::Error) { Master::Provider.await_relay_reply(reply, 1) }
      assert_equal "unsafe relay reply", error.message
    end
  end

  def test_relay_claim_error_names_the_recovery
    Dir.mktmpdir do |dir|
      relay_dir = File.join(dir, "relay")
      Dir.mkdir(relay_dir, 0o700)
      File.write(File.join(relay_dir, ".session"), "#{Process.pid}\n")
      error = assert_raises(Master::Provider::Error) { Master::Provider.claim_relay(relay_dir) }
      assert_match(/fresh empty directory/, error.message)
      assert_match(/remove its stale \.session/, error.message)
    end
  end

  def test_relay_accepts_completed_no_overwrite_publication
    Dir.mktmpdir do |dir|
      temp = File.join(dir, ".reply.tmp")
      reply = File.join(dir, "reply-0001.json")
      File.write(temp, '{"fixture":true}')
      File.chmod(0o600, temp)
      File.link(temp, reply)
      # Deterministically finish publication during the receiver's settle poll.
      sleeper = ->(_seconds) { File.unlink(temp) }
      Master::Provider.stub(:sleep, sleeper) do
        assert_equal({ "fixture" => true }, Master::Provider.await_relay_reply(reply, 1))
      end
      assert_equal 1, File.stat(reply).nlink
    end
  end

  def test_relay_wait_respects_short_deadline
    Dir.mktmpdir do |dir|
      relay = Master::Provider.relay(dir, 0.02)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      assert_raises(Timeout::Error) { relay.call(nil, {}, {}) }
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.45
      assert File.file?(File.join(dir, "request-0001.json"))
    end
  end

  def test_relay_refuses_unapproved_or_reused_directories
    Dir.mktmpdir do |dir|
      env = { "MASTER_MODEL" => "relay:claude", "MASTER_RELAY_DIR" => dir }
      assert_raises(Master::Provider::Error) { Master::Provider.from_env(env) }
      env["MASTER_RELAY_ALLOW_EXTERNAL"] = "1"
      File.write(File.join(dir, "reply-0001.json"), "{}")
      relay = Master::Provider.from_env(env)
      assert_raises(Master::Provider::Error) { relay.chat(system: "private", history: [], tools: []) }
      refute File.exist?(File.join(dir, "request-0001.json"))
      File.unlink(File.join(dir, "reply-0001.json"))
      File.chmod(0o755, dir)
      assert_raises(Master::Provider::Error) { relay.chat(system: "private", history: [], tools: []) }
      refute File.exist?(File.join(dir, "request-0001.json"))
    end
  end

  def test_transport_errors_are_typed_and_do_not_disclose_response_data
    p = provider(:openai, ->(*) { raise Errno::ECONNREFUSED })
    error = assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
    assert_match(/transport unavailable/, error.message)
    malformed = provider(:openai, ->(*) { { "unexpected" => "private data" } })
    error = assert_raises(Master::Provider::Error) { malformed.chat(system: "S", history: [], tools: []) }
    refute_includes error.message, "private data"
  end

  def test_repository_access_requires_local_attestation_or_attended_relay
    remote = provider(:openai, ->(*) { flunk "remote request" })
    refute remote.repository_access?({})
    gateway = Master::Provider.from_env("MASTER_MODEL" => "gateway:local")
    refute gateway.repository_access?({})
    assert gateway.repository_access?("MASTER_GATEWAY_LOCAL_ONLY" => "1")
  end

  def test_council_refuses_unavailable_local_member_before_any_prompt
    env = { "MASTER_COUNCIL_MODELS" => "ollama:first,ollama:second,ollama:third" }
    Master::Provider.stub(:ollama_models, [{ "name" => "first:latest" }, { "name" => "second:latest" }]) do
      error = assert_raises(Master::Provider::Error) { Master::Provider.council_from_env(env) }
      assert_includes error.message, "ollama:third"
    end
  end

  def test_automatic_council_uses_distinct_local_weight_identities
    models = [
      { "name" => "a:latest", "digest" => "a" * 64 },
      { "name" => "alias:latest", "digest" => "sha256:" + "a" * 64 },
      { "name" => "b:latest", "digest" => "b" * 64 },
      { "name" => "c:latest", "digest" => "c" * 64 },
      { "name" => "d:latest", "digest" => "d" * 64 },
      { "name" => "remote:latest", "digest" => "e" * 64, "remote_model" => "remote" },
      { "name" => "unidentified:latest" },
      { "name" => "ambiguous:latest", "digest" => "f" * 64 },
      { "name" => "ambiguous:latest", "digest" => "0" * 64 }
    ]
    lead = Master::Provider.from_env("MASTER_MODEL" => "ollama:b")
    Master::Provider.stub(:ollama_models, models) do
      assert_nil Master::Provider.council_from_env({})
      council = Master::Provider.council_from_env({ "MASTER_ALLOW_EXTERNAL_REVIEW" => "1" }, discover: true, lead: lead)
      assert_equal %w[ollama:a:latest ollama:c:latest ollama:d:latest], council.values.map(&:label)
      explicit = { "MASTER_COUNCIL_MODELS" => "ollama:b,ollama:c,ollama:d" }
      assert_equal %w[ollama:b ollama:c ollama:d], Master::Provider.council_from_env(explicit, discover: true).values.map(&:label)
    end
    assert_nil Master::Provider.installed_council_specs(models: models.first(3))
  end

  def test_repair_provider_rejects_remote_or_unattested_gateway
    refute provider(:openai, ->(*) {}).local_repair?({})
    Master::Provider.stub(:ollama_models, [{ "name" => "local:latest" }]) do
      assert Master::Provider.from_env("MASTER_MODEL" => "ollama:local").local_repair?({})
    end
    gateway = Master::Provider.from_env("MASTER_MODEL" => "gateway:local")
    refute gateway.local_repair?({})
    assert gateway.local_repair?("MASTER_GATEWAY_LOCAL_ONLY" => "1")
  end

  def test_preference_order_selects_only_installed_local_models
    models = [{ "name" => "qwen:2b" }, { "name" => "gemma:latest" },
              { "name" => "alias:latest", "remote_host" => "https://example.invalid" },
              { "name" => "large:cloud" }, { "name" => "proxy:latest", "remote_model" => "remote" }]
    Master::Provider.stub(:ollama_models, models) do
      assert_nil Master::Provider.from_env({})
      env = { "MASTER_LOCAL_MODELS" => "alias,large:cloud,proxy,missing,gemma,qwen:2b" }
      assert_equal "ollama:gemma:latest", Master::Provider.from_env(env).label
      assert_equal "ollama:qwen:2b", Master::Provider.from_env(env.merge("MASTER_MODEL" => "ollama:qwen:2b")).label
      assert_nil Master::Provider.from_env("MASTER_LOCAL_MODELS" => "missing", "ANTHROPIC_API_KEY" => "fixture")
    end
  end

  def test_ollama_cloud_alias_or_missing_model_never_receives_a_prompt
    models = [{ "name" => "alias:latest", "remote_model" => "remote" }, { "name" => "local:latest" }]
    Master::Provider.stub(:ollama_models, models) do
      assert_nil Master::Provider.from_env({}), "an installed local model is never chosen without opt-in"
      assert_equal "ollama:local:latest", Master::Provider.from_env("MASTER_AUTO_INSTALL_MODELS" => "1").label
      %w[alias missing large:cloud].each do |model|
        p = Master::Provider.new(name: "ollama", model: model, key: nil,
                                 base: "http://127.0.0.1:11434/v1", format: :openai,
                                 http: ->(*) { flunk "unverified model received a prompt" })
        refute p.local_repair?({})
        assert_raises(Master::Provider::Error) { p.chat(system: "S", history: HISTORY, tools: []) }
      end
    end
  end

  def test_image_payload_requires_local_transport
    history = [{ role: :user, text: "review", image_png: "fixture" }]
    assert_raises(Master::Provider::Error) { provider(:openai, ->(*) {}).chat(system: "S", history: history, tools: []) }
    local = Master::Provider.new(name: "ollama", model: "vision", key: nil,
                                 base: "http://127.0.0.1:11434/v1", format: :openai)
    content = local.openai_body("S", history, [])[:messages].last[:content]
    assert_equal "data:image/png;base64,fixture", content.last[:image_url][:url]
  end

  def test_external_image_payload_requires_explicit_review_gate
    history = [{ role: :user, text: "review", image_pngs: %w[first second] }]
    external = Master::Provider.new(name: "gemini", model: "gemini-2.5-flash", key: "fixture",
                                    base: "https://generativelanguage.googleapis.com/v1beta/openai",
                                    format: :openai, external_review: true)
    parts = external.openai_body("S", history, [])[:messages].last[:content]
    assert_equal %w[first second].map { |value| "data:image/png;base64,#{value}" },
                 parts.drop(1).map { |part| part.fetch(:image_url).fetch(:url) }

    assert_raises(Master::Provider::Error) do
      provider(:openai, ->(*) {}).chat(system: "S", history: history, tools: [])
    end
  end

  def test_ordered_multi_image_payload_is_local_only
    history = [{ role: :user, text: "compare", image_pngs: %w[first second third] }]
    local = Master::Provider.new(name: "ollama", model: "vision", key: nil,
                                 base: "http://127.0.0.1:11434/v1", format: :openai)
    parts = local.openai_body("S", history, [])[:messages].last[:content]
    assert_equal %w[first second third].map { |value| "data:image/png;base64,#{value}" },
                 parts.drop(1).map { |part| part.fetch(:image_url).fetch(:url) }
    assert_raises(Master::Provider::Error) do
      provider(:openai, ->(*) {}).chat(system: "S", history: history, tools: [])
    end
    assert_raises(Master::Provider::Error) do
      local.anthropic_body("S", history, [])
    end
  end

  def preflight_provider(http, reserve: 4, base: "http://127.0.0.1:8080/v1")
    Master::Provider.new(name: "gateway", model: "fixture", key: nil, base: base,
                         format: :openai, http: http, gateway_reserve: reserve)
  end

  def preflight_response(path, body, capacity: 12)
    case path
    when "/props" then { "default_generation_settings" => { "n_ctx" => capacity } }
    when "/apply-template"
      assert_equal %w[system user assistant tool], body.fetch(:messages).map { |message| message[:role] }
      assert_equal Master::Tools::SPECS.size, body.fetch(:tools).size
      assert_equal 4, body.fetch(:max_tokens)
      { "prompt" => "rendered full fixture" }
    when "/tokenize"
      assert_equal({ content: "rendered full fixture", add_special: true, parse_special: true }, body)
      { "tokens" => Array.new(8, 1) }
    else flunk "unexpected context request"
    end
  end

  def test_local_preflight_admits_only_complete_request_with_reply_reservation
    sent = nil
    p = preflight_provider(->(_url, body, _headers) { sent = body; { "choices" => [{ "message" => { "content" => "ok" } }] } })
    p.stub(:context_request, ->(path, body = nil) { preflight_response(path, body) }) do
      assert_equal "ok", p.chat(system: "S", history: HISTORY, tools: Master::Tools::SPECS)[:text]
    end
    assert_equal 4, sent[:max_tokens]
    assert_equal "S", sent[:messages].first[:content]
    assert_equal "x = 1", sent[:messages].last[:content]
  end

  def test_local_preflight_refuses_oversized_request_before_generation
    p = preflight_provider(->(*) { flunk "generation must not run" })
    p.stub(:context_request, ->(path, body = nil) { preflight_response(path, body, capacity: 11) }) do
      error = assert_raises(Master::Provider::ContextOverflow) { p.chat(system: "S", history: HISTORY, tools: Master::Tools::SPECS) }
      assert_match(/8 prompt tokens \+ 4 reply tokens; capacity 11/, error.message)
      assert_includes error.message, "no generation sent"
    end
  end

  def test_local_preflight_refuses_unmeasurable_context
    p = preflight_provider(->(*) { flunk "generation must not run" })
    p.stub(:context_request, ->(*) { {} }) do
      assert_raises(Master::Provider::Error) { p.chat(system: "S", history: HISTORY, tools: []) }
    end
    remote = preflight_provider(->(*) { flunk "generation must not run" }, base: "https://example.invalid/v1")
    remote.stub(:context_request, ->(*) { flunk "remote preflight must not run" }) do
      assert_raises(Master::Provider::Error) { remote.chat(system: "S", history: HISTORY, tools: []) }
    end
    p.stub(:context_request, ->(*) { flunk "image token count unavailable" }) do
      history = [{ role: :user, text: "review", image_png: "fixture" }]
      assert_raises(Master::Provider::Error) { p.chat(system: "S", history: history, tools: []) }
    end
  end

  def test_context_preflight_requires_explicit_local_gateway_attestation
    env = { "MASTER_MODEL" => "gateway:fixture", "MASTER_GATEWAY_PREFLIGHT" => "1" }
    assert_raises(Master::Provider::Error) { Master::Provider.from_env(env) }
    local = env.merge("MASTER_GATEWAY_LOCAL_ONLY" => "1")
    assert_equal "gateway:fixture", Master::Provider.from_env(local).label
    assert_raises(Master::Provider::Error) { Master::Provider.from_env(local.merge("MASTER_GATEWAY_REPLY_TOKENS" => "0")) }
    assert_raises(Master::Provider::Error) { Master::Provider.from_env(local.merge("MASTER_GATEWAY_URL" => "http://example.invalid/v1")) }
  end

  def test_invalid_tool_arguments_never_reach_dispatch
    [nil, "{", "[]", "null", 4].each do |raw|
      call = { "function" => { "name" => "read", "arguments" => raw } }
      responses = {
        openai: { "choices" => [{ "message" => { "tool_calls" => [call] } }] },
        anthropic: { "content" => [{ "type" => "tool_use", "name" => "read", "input" => raw }] }
      }
      responses.each do |format, response|
        client = provider(format, ->(*) { response })
        assert_raises(Master::Provider::Error) { client.chat(system: "S", history: [], tools: []) }
      end
    end
  end

  def test_empty_or_non_text_answers_are_rejected
    ["  ", [], {}, nil].each do |text|
      a = provider(:openai, ->(*) { { "choices" => [{ "message" => { "content" => text } }] } })
      b = provider(:anthropic, ->(*) { { "content" => [{ "type" => "text", "text" => text }] } })
      [a, b].each do |client|
        assert_raises(Master::Provider::Error) { client.chat(system: "S", history: [], tools: []) }
      end
    end
  end

  def test_incomplete_provider_replies_are_not_accepted
    p = provider(:openai, ->(*) { { "choices" => [{ "finish_reason" => "length", "message" => { "content" => "partial" } }] } })
    assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
    %w[max_tokens model_context_window_exceeded refusal pause_turn].each do |reason|
      p = provider(:anthropic, ->(*) { { "stop_reason" => reason, "content" => [{ "type" => "text", "text" => "partial" }] } })
      error = assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
      assert_includes error.message, reason
    end
  end

  def test_openai_request_without_tools_omits_the_tool_list
    sent = nil
    http = ->(_url, body, _headers) { sent = body; { "choices" => [{ "message" => { "content" => "ok" } }] } }
    provider(:openai, http).chat(system: "S", history: [], tools: [])
    refute sent.key?(:tools)
  end

  def test_free_gateway_spec_includes_kilo
    assert Master::Provider.free_gateway_spec?("kilo:kilo-auto/free")
    assert Master::Provider.free_gateway_spec?("kilo:nvidia/nemotron-3-ultra-550b-a55b:free")
    assert Master::Provider.free_gateway_spec?("kilo:paid-model")
    refute Master::Provider.free_gateway_spec?("openai:gpt-4")
  end

  def test_kilo_provider_is_keyless_https_gateway
    env = { "MASTER_MODEL" => "kilo:kilo-auto/free" }
    model = Master::Provider.from_env(env)
    assert_equal "kilo:kilo-auto/free", model.label
    assert_equal "https://ai-gateway.kilo.ai/api/v1", model.instance_variable_get(:@base)
    assert_nil model.instance_variable_get(:@key)

    # No key required for keyless route
    assert_nil Master::Provider.from_env(env.merge("MASTER_MODEL" => "kilo:nvidia/nemotron-3-ultra-550b:free")).instance_variable_get(:@key)
  end

  def test_kilo_remote_gateway_repository_access_requires_explicit_permissions
    env = { "MASTER_MODEL" => "kilo:kilo-auto/free", "MASTER_FIX_FREE_ONLY" => "1" }
    model = Master::Provider.from_env(env)
    refute model.repository_access?(env)

    env["MASTER_ALLOW_EXTERNAL_REPAIR"] = "1"
    refute model.repository_access?(env)

    env["MASTER_FREE_GATEWAYS_ONLY"] = "1"
    assert model.repository_access?(env)

    # Paid kilo model is not admitted for free repair
    paid = Master::Provider.from_env(env.merge("MASTER_MODEL" => "kilo:paid-model"))
    refute paid.repository_access?(env)

    # Non-free policy: kilo needs explicit external repair for repository access
    plain = Master::Provider.from_env("MASTER_MODEL" => "kilo:kilo-auto/free")
    refute plain.repository_access?({})
  end

  def test_https_helper_accepts_only_secure_bare_endpoints
    assert Master::Provider.https?("https://ai-gateway.kilo.ai/api/v1")
    assert Master::Provider.https?("https://example.invalid/v1")
    refute Master::Provider.https?("http://127.0.0.1:11434/v1")
    refute Master::Provider.https?("https://user:pass@example.invalid/v1")
    refute Master::Provider.https?("https://example.invalid/v1?key=1")
    refute Master::Provider.https?("https://example.invalid/v1#frag")
  end

  def test_model_pool_round_robin_skips_cooled_specs
    Dir.mktmpdir do |dir|
      pool = Master::ModelPool.new(%w[kilo:kilo-auto/free kilo:nemotron-3.5-lightning:free], env: {})
      first = pool.next
      second = pool.next
      third = pool.next
      assert first
      assert second
      assert third
      # After cycling through all specs, next returns nil (all cooled)
      pool.cooldown("kilo:kilo-auto/free", 3600)
      pool.cooldown("kilo:nemotron-3.5-lightning:free", 3600)
      assert_nil pool.next
    end
  end

  def test_model_pool_cooldown_expires
    Dir.mktmpdir do |dir|
      pool = Master::ModelPool.new(%w[kilo:kilo-auto/free], env: {})
      pool.cooldown("kilo:kilo-auto/free", 0)
      # Cooldown of 0 seconds is immediately expired
      assert pool.next
    end
  end

  def test_model_pool_exhaustion_stops_after_one_rotation
    assert_nil Master::ModelPool.new([], env: {}, io: StringIO.new).next
    io = StringIO.new
    pool = Master::ModelPool.new(["unknown:fixture"], env: {}, io: io)
    assert_nil Timeout.timeout(1) { pool.next }
    assert_equal 1, io.string.scan("provider failed").size
  end

  def test_model_pool_cools_provider_objects_by_label
    original = Master::ModelPool.new(["kilo:kilo-auto/free"], env: {}).next
    pool = Master::ModelPool.new([original], env: {}, io: StringIO.new)
    assert_same original, pool.next
    pool.cooldown(original, 30)
    assert_nil pool.next
  end

  def test_speculative_repair_draft_and_verify
    draft = Object.new
    def draft.chat(system:, history:, tools:)
      { text: "draft", calls: [{ id: "1", name: "edit", args: {} }] }
    end
    verify = Object.new
    def verify.chat(system:, history:, tools:)
      { text: "ACCEPT looks good" }
    end

    speculative = Master::SpeculativeRepair.new(draft: draft, verify: verify)
    result = speculative.run(system: "S", task: "T", tools: []) do |reply|
      "applied state"
    end
    assert result
  end

  def test_speculative_repair_rejects_bad_draft
    draft = Object.new
    def draft.chat(system:, history:, tools:)
      { text: "draft", calls: [{ id: "1", name: "edit", args: {} }] }
    end
    verify = Object.new
    def verify.chat(system:, history:, tools:)
      { text: "REJECT unsafe" }
    end

    speculative = Master::SpeculativeRepair.new(draft: draft, verify: verify)
    result = speculative.run(system: "S", task: "T", tools: []) do |reply|
      "applied state"
    end
    refute result
  end

  def test_repair_batch_enqueue_and_process
    Dir.mktmpdir do |dir|
      batch = Master::RepairBatch.new(dir: dir, io: StringIO.new)
      id = batch.enqueue(args: ["a.rb"], env: {}, priority: 5)
      assert_match(/\A\d{8}\z/, id)

      processed = 0
      n = batch.process do |task|
        processed += 1
        assert_equal ["a.rb"], task["args"]
      end
      assert_equal 1, processed

      # Queue is now empty
      n = batch.process do |_task|
        flunk "should not process any more tasks"
      end
      assert_equal 0, n
    end
  end

  def test_repair_batch_list_shows_status
    Dir.mktmpdir do |dir|
      batch = Master::RepairBatch.new(dir: dir, io: StringIO.new)
      batch.enqueue(args: ["a.rb"], env: {}, priority: 1)
      tasks = batch.list
      assert_equal 1, tasks.size
      assert_equal "pending", tasks.first["status"]
    end
  end
end
