# frozen_string_literal: true

require_relative "helper"

class TestProvider < Minitest::Test
  HISTORY = [
    { role: :user, text: "fix" },
    { role: :assistant, text: "", calls: [{ id: "t1", name: "read", args: { "path" => "a.rb" } }] },
    { role: :tool, id: "t1", name: "read", result: "x = 1" }
  ].freeze

  def provider(format, http)
    Master::Provider.new(name: "p", model: "m", key: "k", base: "https://example.invalid/v1", format: format,
                         http: http)
  end

  def chat(format, http)
    provider(format, http).chat(system: "S", history: HISTORY, tools: Master::Tools::SPECS)
  end

  def test_anthropic_wire_format_round_trip
    sent = nil
    http = lambda do |url, body, headers|
      sent = [url, body, headers]
      { "content" => [{ "type" => "text", "text" => "ok" },
                      { "type" => "tool_use", "id" => "t2", "name" => "run", "input" => { "command" => "ls" } }] }
    end
    reply = chat(:anthropic, http)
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
    reply = chat(:openai, http)
    body, headers = sent
    assert_equal "Bearer k", headers["Authorization"]
    assert_equal %w[system user assistant tool], body[:messages].map { |m| m[:role] }
    assert_equal({ "path" => "b.rb" }, reply[:calls].first[:args])
  end

  def test_environment_selects_the_provider
    assert_nil Master::Provider.from_env({})
    assert_equal "anthropic:claude-opus-5-5", Master::Provider.from_env("ANTHROPIC_API_KEY" => "k").label
    assert_equal "ollama:qwen3.5:0.8b", Master::Provider.from_env("MASTER_MODEL" => "ollama:qwen3.5:0.8b").label
    %w[openai:gpt nope:x].each do |spec|
      assert_raises(Master::Provider::Error) { Master::Provider.from_env("MASTER_MODEL" => spec) }
    end
  end

  def test_incomplete_provider_replies_are_not_accepted
    truncated = { "choices" => [{ "finish_reason" => "length", "message" => { "content" => "partial" } }] }
    max_tokens = { "stop_reason" => "max_tokens", "content" => [] }
    { openai: truncated, anthropic: max_tokens }.each do |format, response|
      client = provider(format, ->(*) { response })
      assert_raises(Master::Provider::Error) { client.chat(system: "S", history: [], tools: []) }
    end
  end
end
