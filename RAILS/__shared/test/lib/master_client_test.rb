# frozen_string_literal: true

require "minitest/autorun"
require "minitest/mock"
require "json"
require "net/http"
require_relative "../../lib/shared/contracts"
# On vm23 __shared sits under /home/<app>, so a path four levels up lands on /home/MASTER.
Shared::Contracts.require_contract("master_client")

class MasterClientTest < Minitest::Test
  def test_health_uses_ingress_health
    calls = []
    client = Contracts::MasterClient::Client.new(base_url: "https://master.test", token: "t" * 16)

    client.stub(:get, ->(path) { calls << path; { "ok" => true } }) do
      assert client.available?
    end

    assert_equal ["/ingress/health"], calls
  end

  def test_turn_uses_ingress_webhook
    calls = []
    client = Contracts::MasterClient::Client.new(base_url: "https://master.test", token: "t" * 16)

    client.stub(:post, lambda { |path, body|
      calls << [path, body]
      { "ok" => true, "output" => "answer" }
    }) do
      result = client.turn("What changed?", session_key: "brgen:conversation:1", channel: "brgen-messenger")
      assert result["ok"]
    end

    path, body = calls.fetch(0)
    assert_equal "/ingress/webhook/rails_master", path
    assert_equal "What changed?", body.fetch(:message)
    assert_equal "brgen:conversation:1", body.fetch(:session_key)
    assert_equal "brgen-messenger", body.fetch(:channel)
  end

  def test_refuses_non_origin_configuration
    assert_raises(URI::InvalidURIError) do
      Contracts::MasterClient::Client.new(base_url: "https://master.test/other", token: "t")
    end
  end

  def test_no_token_has_consistent_failure_shape
    client = Contracts::MasterClient::Client.new(token: nil)
    refute client.turn("hello")["ok"]
    refute client.available?
  end

  def test_unavailable_legacy_ingress_does_not_fall_back_to_browser
    client = Contracts::MasterClient::Client.new(token: "t")
    client.stub(:get, ->(_path) { { "ok" => false, "error" => "HTTP 404" } }) do
      refute client.available?
    end
  end

  def test_ingress_origin_is_independent_of_face_origin
    previous = %w[MASTER_WEB_URL MASTER_WEB_INGRESS_URL].to_h { |key| [key, ENV[key]] }
    ENV["MASTER_WEB_URL"] = "https://legacy.example.test"
    ENV["MASTER_WEB_INGRESS_URL"] = "https://native.example.test/"
    assert_equal "https://native.example.test", Contracts::MasterClient.base_url
    ENV.delete("MASTER_WEB_INGRESS_URL")
    assert_equal "https://legacy.example.test", Contracts::MasterClient.base_url
  ensure
    previous.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end

  def test_uses_only_the_ingress_token
    previous = %w[MASTER_INGRESS_TOKEN MASTER_BRIDGE_TOKEN MASTER_INTERNAL_TOKEN].to_h { |k| [k, ENV.fetch(k, nil)] }

    ENV.delete("MASTER_INGRESS_TOKEN")
    ENV["MASTER_BRIDGE_TOKEN"] = "legacy-bridge-token"
    ENV["MASTER_INTERNAL_TOKEN"] = "internal-token"

    assert_nil Contracts::MasterClient.token
    refute Contracts::MasterClient.configured?
  ensure
    previous.each { |k, v| v ? ENV[k] = v : ENV.delete(k) }
  end
end
