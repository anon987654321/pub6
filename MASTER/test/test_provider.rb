# frozen_string_literal: true

require_relative "helper"
require "minitest/mock"

class TestProvider < Minitest::Test
  HISTORY = [
    { role: :user, text: "fix" },
    { role: :assistant, text: "", calls: [{ id: "t1", name: "read", args: { "path" => "a.rb" } }] },
    { role: :tool, id: "t1", name: "read", result: "x = 1" }
  ].freeze

  def provider(format, http)
    Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: format, http: http)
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

  def test_environment_selects_the_provider
    assert_nil Master::Provider.from_env({})
    assert_equal "anthropic:claude-opus-5-5", Master::Provider.from_env("ANTHROPIC_API_KEY" => "k").label
    assert_equal "ollama:qwen3.5:0.8b", Master::Provider.from_env("MASTER_MODEL" => "ollama:qwen3.5:0.8b").label
    assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => "openai:gpt") }
    assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => "nope:x") }
  end

  def test_transport_errors_are_typed_and_do_not_disclose_response_data
    p = provider(:openai, ->(*) { raise Errno::ECONNREFUSED })
    error = assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
    assert_match(/transport unavailable/, error.message)
    malformed = provider(:openai, ->(*) { { "unexpected" => "private data" } })
    error = assert_raises(Master::Provider::Error) { malformed.chat(system: "S", history: [], tools: []) }
    refute_includes error.message, "private data"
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
      assert_equal "ollama:local:latest", Master::Provider.from_env({}).label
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

  def test_incomplete_provider_replies_are_not_accepted
    p = provider(:openai, ->(*) { { "choices" => [{ "finish_reason" => "length", "message" => { "content" => "partial" } }] } })
    assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
    p = provider(:anthropic, ->(*) { { "stop_reason" => "max_tokens", "content" => [] } })
    assert_raises(Master::Provider::Error) { p.chat(system: "S", history: [], tools: []) }
  end

end
