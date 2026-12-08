# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/master/provider"

class TestProviderDeadline < Minitest::Test
  def provider(timeout:, http:)
    Master::Provider.new(name: "gateway", model: "fixture", key: nil,
      base: "http://127.0.0.1:8080/v1", format: :openai, http: http, timeout: timeout)
  end

  def chat(model)
    model.chat(system: "fixture", history: [], tools: [])
  end

  def test_elapsed_deadline_stops_slow_transport
    calls = 0
    cleaned = false
    model = provider(timeout: 0.1, http: ->(*) do
      calls += 1
      sleep 10
    ensure
      cleaned = true
    end)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    error = assert_raises(Master::Provider::Error) { chat(model) }
    assert_includes error.message, "server-side cancellation unverified"
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 3
    assert_equal 1, calls
    assert cleaned
  end

  def test_valid_reply_before_deadline_is_preserved
    model = provider(timeout: 2, http: ->(*) { { "choices" => [{ "message" => { "content" => "ok" } }] } })
    assert_equal({ text: "ok", calls: [] }, chat(model))
  end

  def test_context_preflight_consumes_same_budget
    model = provider(timeout: 0.1, http: ->(*) { flunk "generation after expired preflight" })
    model.instance_variable_set(:@gateway_reserve, 10)
    model.define_singleton_method(:preflight_context) { |_| sleep 10 }
    error = assert_raises(Master::Provider::Error) { chat(model) }
    assert_includes error.message, "timed out"
  end

  def test_invalid_budgets_fail_before_transport
    ["0", "-1", "NaN", "Infinity", "invalid", nil].each do |value|
      assert_raises(Master::Provider::Error) do
        Master::Provider.from_env("MASTER_MODEL" => "gateway:fixture", "MASTER_MODEL_TIMEOUT" => value)
      end
    end
    assert_equal 2.5, Master::Provider.model_timeout({ "MASTER_MODEL_TIMEOUT" => "2.5" })
  end
end
