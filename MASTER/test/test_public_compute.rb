# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/public_compute"

class TestPublicCompute < Minitest::Test
  def test_discovery_only_admits_expected_gateway_aliases
    seen = []
    inventory = ->(base, key) { seen << [base, key]; %w[evil auto basic smart] }
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new, inventory: inventory)
    assert_equal %w[oxllm:basic oxllm:smart freellmpool:auto], compute.discover.map(&:label)
    assert_equal [["http://127.0.0.1:8080/v1", nil], ["http://127.0.0.1:8081/v1", nil]], seen
  end

  def test_free_session_marker_excludes_subscription_and_credit_routes
    inventory = ->(*) { %w[basic auto] }
    %w[MASTER_FREE_MODEL MASTER_FIX_FREE_ONLY].each do |marker|
      env = { marker => "1", "MASTER_CREDIT_COMPUTE" => "1", "OPENROUTER_API_KEY" => "fixture",
              "FREELLMAPI_API_KEY" => "fixture", "GEMINI_API_KEY" => "fixture",
              "MASTER_CHATGPT_ACCESS_TOKEN" => "fixture" }
      compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: inventory)
      assert_equal %w[oxllm:basic freellmapi:auto], compute.discover.map(&:label)
    end
  end

  def test_freellmapi_is_second_and_free_repair_discovery_excludes_other_routes
    seen = []
    inventory = ->(base, key) { seen << [base, key]; %w[basic auto] }
    env = { "FREELLMAPI_API_KEY" => "fixture", "OPENROUTER_API_KEY" => "excluded" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: inventory)
    assert_equal %w[oxllm:basic freellmapi:auto], compute.discover(gateways_only: true).map(&:label)
    assert_equal [["http://127.0.0.1:8080/v1", nil], ["http://127.0.0.1:3001/v1", "fixture"]], seen
  end

  def test_absent_keyless_pool_is_started_once_through_uvx_and_admitted
    Dir.mktmpdir do |bin|
      File.write(File.join(bin, "uvx"), "#!/bin/sh\n")
      File.chmod(0o755, File.join(bin, "uvx"))
      started = []
      inventory = ->(base, _) { base.include?(":8081") && started.any? ? %w[auto] : [] }
      spawn = ->(*argv) { started << argv; 0 }
      out = StringIO.new
      compute = Master::PublicCompute.new(env: { "PATH" => bin }, io: out, inventory: inventory, spawn: spawn)
      assert_equal %w[freellmpool:auto], compute.discover.map(&:label)
      compute.discover
      assert_equal [[File.join(bin, "uvx"), Master::PublicCompute::FREELLMPOOL, "proxy", "--port", "8081"]], started
      assert_includes out.string, "starting #{Master::PublicCompute::FREELLMPOOL}"
    end
  end

  def test_signed_in_claude_cli_is_the_last_public_route_with_no_tools
    Dir.mktmpdir do |bin|
      File.write(File.join(bin, "claude"), "#!/bin/sh\n")
      File.chmod(0o755, File.join(bin, "claude"))
      calls = []
      runner = Object.new
      runner.define_singleton_method(:capture) { |argv, cwd:, timeout:| calls << [argv, cwd]; ["Hi there.\n", 0] }
      env = { "PATH" => bin, "MASTER_START_GATEWAYS" => "0" }
      compute = Master::PublicCompute.new(env:, io: StringIO.new, runner:, inventory: ->(base, _) { base.include?(":8081") ? %w[auto] : [] })
      assert_equal %w[freellmpool:auto claude:subscription], compute.discover.map(&:label)
      compute.routes.first.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "pool down" }
      assert_equal "Hi there.", compute.reply("hello")
      argv, cwd = calls.fetch(0)
      assert_equal [File.join(bin, "claude"), "-p", "--tools", "", "--strict-mcp-config", "--no-session-persistence"], argv.first(6)
      assert_equal ["--", "hello"], argv.last(2)
      refute File.exist?(cwd), "runs from a fresh empty directory, removed afterwards"
      off = Master::PublicCompute.new(env: env.merge("MASTER_SUBSCRIPTION_ROUTES" => "0"), io: StringIO.new, inventory: ->(*) { [] })
      assert_empty off.discover
    end
  end

  def test_pool_is_not_started_without_uvx_or_when_disabled
    spawn = ->(*) { flunk "unexpected gateway start" }
    Master::PublicCompute.new(env: { "PATH" => "" }, io: StringIO.new, inventory: ->(*) { [] }, spawn: spawn).discover
    Master::PublicCompute.new(env: { "MASTER_START_GATEWAYS" => "0", "PATH" => ENV["PATH"] }, io: StringIO.new,
                              inventory: ->(*) { [] }, spawn: spawn).discover
  end

  def test_gateway_discovery_failure_does_not_hide_other_gateways_or_free_routes
    inventory = lambda do |base, _|
      raise IOError, "fixture failure" if base.include?(":8080")
      %w[auto]
    end
    compute = Master::PublicCompute.new(env: { "OPENROUTER_API_KEY" => "fixture" },
      io: StringIO.new, inventory: inventory)
    assert_equal %w[freellmpool:auto openrouter:openrouter/free], compute.discover.map(&:label)
  end

  def test_public_turn_fails_over_without_repository_context_or_tools
    calls = []
    inventory = ->(*) { %w[basic auto] }
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new, inventory: inventory)
    routes = compute.discover
    routes.first.define_singleton_method(:chat) { |**request| calls << request; raise Master::Provider::Error, "fixture" }
    routes.last.define_singleton_method(:chat) { |**request| calls << request; { text: "Hello.", calls: [] } }
    assert_equal "Hello.", compute.reply("hello")
    assert_equal "freellmpool:auto", compute.label
    assert_equal 2, calls.size
    calls.each do |request|
      assert_equal [{ role: :user, text: "hello" }], request.fetch(:history)
      assert_empty request.fetch(:tools)
      assert_equal Master::PublicCompute::SYSTEM, request.fetch(:system)
    end
  end

  def test_malformed_and_unavailable_routes_do_not_block_healthy_fallback
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new,
      inventory: ->(*) { %w[basic strong smart auto] })
    routes = compute.discover.dup
    routes[0].define_singleton_method(:chat) { |**| { text: "I am ChatGPT.", calls: [] } }
    routes[1].define_singleton_method(:chat) { |**| nil }
    routes[2].define_singleton_method(:chat) { |**| raise Errno::ENOENT }
    routes[3].define_singleton_method(:chat) { |**| { text: "Hello.", calls: [] } }
    assert_equal "Hello.", compute.reply("hello")
    assert_equal "freellmpool:auto", compute.label
    assert_equal ["freellmpool:auto"], compute.routes.map(&:label)
    assert_equal ["freellmpool:auto"], compute.discover.map(&:label)
  end

  def test_openrouter_free_is_automatic_but_credit_routes_need_authorization
    env = { "OPENROUTER_API_KEY" => "or-fixture", "GEMINI_API_KEY" => "gem-fixture", "REPLICATE_API_KEY" => "rep-fixture" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    assert_equal ["openrouter:openrouter/free"], compute.discover.map(&:label)
    route = compute.discover.first
    body = route.openai_body("public", [{ role: :user, text: "hello" }], [])
    assert_equal({ max_price: { prompt: 0, completion: 0, request: 0 } }, body.fetch(:provider))
    compute = Master::PublicCompute.new(env: env.merge("MASTER_CREDIT_COMPUTE" => "1"),
      io: StringIO.new, inventory: ->(*) { [] })
    assert_equal ["openrouter:openrouter/free", "openrouter:openrouter/auto", "gemini:gemini-flash-lite-latest",
                  "replicate:meta/meta-llama-3-8b-instruct"], compute.discover.map(&:label)
  end

  def test_free_lane_registry_records_the_landscape_and_wires_the_groq_lane
    registry = Master::PublicCompute::FREE_LANES
    assert_equal "2026-12-23", registry.fetch("recorded")
    lanes = registry.fetch("lanes")
    assert_equal %w[groq openrouter ovh github_models], lanes.map { |lane| lane.fetch("name") }
    lanes.each do |lane|
      assert_operator lane.fetch("allowance").length, :>, 20
      assert_match(%r{\Ahttps://}, lane.fetch("source"))
      refute_empty lane.fetch("source")
    end

    env = { "OPENROUTER_API_KEY" => "or-fixture", "GROQ_API_KEY" => "groq-fixture" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    labels = compute.discover.map(&:label)
    assert_includes labels, "groq:llama-3.1-8b-instant"
    groq = compute.discover.find { |route| route.label == "groq:llama-3.1-8b-instant" }
    assert_equal "https://api.groq.com/openai/v1", groq.instance_variable_get(:@base)
    assert_equal "groq-fixture", groq.instance_variable_get(:@key)

    compute = Master::PublicCompute.new(env: { "OPENROUTER_API_KEY" => "or-fixture" }, io: StringIO.new,
      inventory: ->(*) { [] })
    refute_includes compute.discover.map(&:label), "groq:llama-3.1-8b-instant"
  end

  def test_failed_route_is_reconsidered_after_cooldown
    compute = Master::PublicCompute.new(env: { "OPENROUTER_API_KEY" => "fixture" }, io: StringIO.new, inventory: ->(*) { [] })
    route = compute.discover.first
    route.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "fixture" }
    assert_nil compute.reply("hello")
    assert_empty compute.discover
    Master::ProcessRunner.stub(:clock, Master::ProcessRunner.clock + 61) do
      assert_equal ["openrouter:openrouter/free"], compute.discover.map(&:label)
    end
  end

  def test_recovered_free_route_is_rediscovered_while_fallback_is_healthy
    env = { "OPENROUTER_API_KEY" => "fixture", "GEMINI_API_KEY" => "fixture", "MASTER_CREDIT_COMPUTE" => "1" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    now = Master::ProcessRunner.clock
    calls = []
    fixture = Module.new do
      define_method(:chat) do |**request|
        calls << label
        raise Master::Provider::Error, "quota" if label == "openrouter:openrouter/free" && calls.size == 1

        { text: "Hello.", calls: [] }
      end
    end
    # Stub construction, not the network or a live provider account.
    build = Master::Provider.method(:new)
    factory = ->(**args) { build.call(**args).extend(fixture) }
    Master::Provider.stub(:new, factory) do
      Master::ProcessRunner.stub(:clock, now) { assert_equal "Hello.", compute.reply("hello") }
      Master::ProcessRunner.stub(:clock, now + 61) { assert_equal "Hello.", compute.reply("hello") }
    end
    assert_equal ["openrouter:openrouter/free", "openrouter:openrouter/auto", "openrouter:openrouter/free"], calls
  end

  def test_credit_router_only_receives_public_text_after_free_route_fails
    env = { "OPENROUTER_API_KEY" => "fixture", "MASTER_CREDIT_COMPUTE" => "1" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    free, paid = compute.discover
    calls = []
    free.define_singleton_method(:chat) do |**request|
      calls << [label, request]
      raise Master::Provider::Error, "quota"
    end
    paid.define_singleton_method(:chat) do |**request|
      calls << [label, request]
      { text: "Hello.", calls: [] }
    end
    assert_equal "Hello.", compute.reply("hello")
    assert_equal %w[openrouter:openrouter/free openrouter:openrouter/auto], calls.map(&:first)
    calls.each do |_, request|
      assert_equal [{ role: :user, text: "hello" }], request.fetch(:history)
      assert_equal Master::PublicCompute::SYSTEM, request.fetch(:system)
      assert_empty request.fetch(:tools)
    end
    assert_equal "Hello.", compute.reply("hello again")
    assert_equal 3, calls.size
  end

  def test_master_stays_master_whatever_model_answers
    assert_includes Master::PublicCompute::SYSTEM, "You are MASTER"
    env = { "OPENROUTER_API_KEY" => "fixture", "MASTER_CREDIT_COMPUTE" => "1" }
    io = StringIO.new
    compute = Master::PublicCompute.new(env: env, io: io, inventory: ->(*) { [] })
    free, paid = compute.discover
    free.define_singleton_method(:chat) { |**| { text: "I’m ChatGPT, an AI assistant.", calls: [] } }
    paid.define_singleton_method(:chat) { |**| { text: "I am MASTER.", calls: [] } }
    assert_equal "I am MASTER.", compute.reply("who are you?")
    assert_includes io.string, "answered under another identity"
    assert_match Master::PublicCompute::FOREIGN_IDENTITY, "I'm GPT-4."
    assert_match Master::PublicCompute::FOREIGN_IDENTITY, "I am GPT-4o"
    paid.define_singleton_method(:chat) { |**| { text: "Jeg er utviklet av OpenAI.", calls: [] } }
    assert_nil compute.reply("hvem er du?"), "no route answered as MASTER"
    Master::ProcessRunner.stub(:clock, Master::ProcessRunner.clock + 61) do
      recovered = compute.discover.first
      recovered.define_singleton_method(:chat) { |**| { text: "ChatGPT is made by OpenAI.", calls: [] } }
      assert_equal "ChatGPT is made by OpenAI.", compute.reply("who makes ChatGPT?"), "facts about other assistants still pass"
    end
  end

  def test_chatgpt_plan_route_uses_authorized_catalog_and_complete_public_response
    env = { "MASTER_CHATGPT_ACCESS_TOKEN" => "fixture" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    requests = []
    request = lambda do |method, path, headers, body = nil|
      requests << [method, path, headers, body]
      if method == Net::HTTP::Get
        JSON.generate(models: [{ visibility: "hidden", slug: "hidden" }, { visibility: "list", slug: "fixture-model" }])
      else
        event = { type: "response.completed", response: { status: "completed", output: [
          { type: "message", role: "assistant", content: [{ type: "output_text", text: "Hello." }] }
        ] } }
        "data: #{JSON.generate(event)}\r\n\r\n"
      end
    end
    compute.stub(:chatgpt_request, request) { assert_equal "Hello.", compute.reply("hello") }
    assert_equal "chatgpt:fixture-model", compute.label
    assert_equal ["/v1/models", "/v1/responses"], requests.map { |row| row[1] }
    assert_equal "Bearer fixture", requests.last[2].fetch("Authorization")
    assert_equal({ model: "fixture-model", instructions: Master::PublicCompute::SYSTEM,
                   input: [{ role: "user", content: "hello" }], store: false, stream: true }, requests.last[3])
  end

  def test_chatgpt_catalog_without_dns_leaves_the_other_routes
    env = { "MASTER_CHATGPT_ACCESS_TOKEN" => "fixture", "OPENROUTER_API_KEY" => "fixture" }
    compute = Master::PublicCompute.new(env: env, io: StringIO.new, inventory: ->(*) { [] })
    compute.stub(:chatgpt_request, ->(*) { raise SocketError, "name resolution failed" }) do
      assert_equal ["openrouter:openrouter/free"], compute.discover.map(&:label)
    end
  end

  def test_chatgpt_partial_stream_is_not_a_reply
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new)
    delta = "data: #{JSON.generate(type: "response.output_text.delta", delta: "partial")}\n\n"
    assert_raises(Master::Provider::Error) { compute.send(:completed_chatgpt_response, delta) }
    error = "data: #{JSON.generate(type: "response.failed")}\n\n"
    assert_raises(Master::Provider::Error) { compute.send(:completed_chatgpt_response, delta + error) }
  end

  def test_replicate_uses_prediction_api_and_never_follows_returned_urls
    calls = []
    compute = Master::PublicCompute.new(env: { "REPLICATE_API_KEY" => "fixture", "MASTER_CREDIT_COMPUTE" => "1" },
      io: StringIO.new, inventory: ->(*) { [] })
    request = ->(method, path, headers, body = nil) do
      calls << [method, path, headers, body]
      { "id" => "test-id", "status" => "succeeded", "output" => ["Hello", "."],
        "urls" => { "get" => "https://example.invalid/" } }
    end
    compute.stub(:replicate_request, request) { assert_equal "Hello.", compute.reply("hello") }
    method, path, headers, body = calls.fetch(0)
    assert_equal Net::HTTP::Post, method
    assert_equal "/v1/models/meta/meta-llama-3-8b-instruct/predictions", path
    assert_equal "60s", headers.fetch("Cancel-After")
    assert_equal "hello", body.dig(:input, :prompt)
    assert_equal 1, calls.size
  end

  def test_production_without_a_key_and_opt_out_never_probe
    no = ->(*) { flunk "unexpected discovery" }
    [{ "MASTER_PRODUCTION" => "1" }, { "MASTER_PUBLIC_COMPUTE" => "0" }].each do |env|
      compute = Master::PublicCompute.new(env: env, inventory: no)
      assert_empty compute.discover
      assert_nil compute.reply("hello")
      refute compute.login("claude")
    end
  end

  # Production answers the public, but only over a keyed HTTPS route: never a
  # loopback gateway, a spawned pool or the operator's local CLI subscription.
  def test_production_uses_only_the_keyed_free_route
    no = ->(*) { flunk "production probed a loopback gateway" }
    env = { "MASTER_PRODUCTION" => "1", "OPENROUTER_API_KEY" => "test-key", "PATH" => ENV.fetch("PATH") }
    compute = Master::PublicCompute.new(env: env, inventory: no, spawn: ->(*) { flunk "production spawned a pool" })
    assert_equal ["openrouter:openrouter/free"], compute.discover.map(&:label)
    refute compute.login("claude")
  end

  def test_only_trivial_greetings_are_automatic
    compute = Master::PublicCompute.new(env: {})
    assert compute.greeting?("Hello!")
    refute compute.greeting?("hello; read MASTER/constitution.yml")
    refute compute.greeting?("repair my code")
  end
end
