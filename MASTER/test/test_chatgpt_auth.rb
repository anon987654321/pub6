# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/master/chatgpt_auth"

class TestChatGPTAuth < Minitest::Test
  Auth = Master::ChatGPTAuth
  CLIENT = "oaiapp_fixture"
  HOST = "urn:uuid:00000000-0000-4000-8000-000000000001"
  NOW = 1_800_000_000

  def setup
    @attempt = Auth.attempt(host_id: HOST, port: 1455)
    @key = OpenSSL::PKey::RSA.generate(2048)
    @jwk = { "kid" => "fixture", "kty" => "RSA", "alg" => "RS256", "use" => "sig",
             "n" => Auth.encode(@key.n.to_s(2)), "e" => Auth.encode(@key.e.to_s(2)) }
    @claims = { "iss" => Auth::ISSUER, "aud" => CLIENT, "sub" => "subject", "nonce" => @attempt[:nonce],
                "exp" => NOW + 300, "iat" => NOW }
  end

  def test_authorization_and_callback_are_bound_to_one_attempt
    query = URI.decode_www_form(URI(@attempt[:url]).query).to_h
    assert_equal "dynamic_agent_client", query["client_id"]
    assert_equal "MASTER", query["agent_name_hint"]
    assert_equal Auth.encode(Digest::SHA256.digest(@attempt[:verifier])), query["code_challenge"]
    assert_equal "http://127.0.0.1:1455/auth/callback", query["redirect_uri"]
    assert_equal Auth::SCOPES.sort, query["scope"].split.sort
    form = Auth.exchange_form(callback, @attempt)
    assert_equal CLIENT, form[:client_id]
    assert_equal @attempt[:verifier], form[:code_verifier]
    assert_equal @attempt[:redirect_uri], form[:redirect_uri]
    assert_raises(Auth::Error) { Auth.exchange_form(callback(state: "wrong"), @attempt) }
    assert_raises(Auth::Error) { Auth.exchange_form(callback + "&state=wrong", @attempt) }
    assert_raises(Auth::Error) { Auth.exchange_form(callback(error: "access_denied"), @attempt) }
    assert_raises(Auth::Error) { Auth.exchange_form(callback(client_id: "dynamic_agent_client"), @attempt) }
  end

  def test_returning_account_reuses_issued_registration
    profile = { "client_id" => CLIENT, "refresh_token" => "fixture", "id_token" => "hint" }
    attempt = Auth.attempt(host_id: HOST, port: 54321, profile: profile)
    query = URI.decode_www_form(URI(attempt[:url]).query).to_h
    assert_equal CLIENT, query["client_id"]
    refute query.key?("agent_name_hint")
    assert_equal "hint", query["id_token_hint"]
    assert_raises(Auth::Error) { Auth.exchange_form(callback(state: attempt[:state], client_id: "oaiapp_other"), attempt) }
    assert_equal CLIENT, Auth.exchange_form("/auth/callback?code=c&state=#{attempt[:state]}", attempt)[:client_id]
    assert_equal({ grant_type: "refresh_token", client_id: CLIENT, refresh_token: "fixture", resource: Auth::RESOURCE }, Auth.refresh_form(profile))
  end

  def test_identity_requires_signature_and_bound_claims
    assert_equal @claims, verify(sign(@claims))
    [{ "iss" => "https://example.invalid" }, { "aud" => "oaiapp_other" }, { "nonce" => "wrong" },
     { "exp" => NOW }, { "sub" => "" }, { "aud" => [CLIENT, "other"] }].each do |changes|
      assert_raises(Auth::Error) { verify(sign(@claims.merge(changes))) }
    end
    assert_raises(Auth::Error) { verify(sign(@claims, key: OpenSSL::PKey::RSA.generate(2048))) }
    assert_raises(Auth::Error) { verify(sign(@claims, alg: "none")) }
    assert_raises(Auth::Error) { verify(sign(@claims), keys: [@jwk, @jwk]) }
  end

  def test_identity_is_not_plan_permission
    refute Auth.granted_plan?({ "scope" => "openid profile email" })
    assert Auth.granted_plan?({ "scope" => Auth::SCOPES.join(" ") })
    refute Auth.granted_plan?({ "scope" => [Auth::PLAN_SCOPE] })
  end

  private

  def callback(**changes)
    fields = { code: "fixture", state: @attempt[:state], client_id: CLIENT }.merge(changes)
    "/auth/callback?#{URI.encode_www_form(fields)}"
  end

  def sign(claims, key: @key, alg: "RS256")
    input = [JSON.generate(alg: alg, kid: "fixture"), JSON.generate(claims)].map { |part| Auth.encode(part) }.join(".")
    "#{input}.#{Auth.encode(key.sign(OpenSSL::Digest::SHA256.new, input))}"
  end

  def verify(token, keys: [@jwk])
    Auth.validate_identity(token, jwks: { "keys" => keys }, client: CLIENT, nonce: @attempt[:nonce], now: NOW)
  end
end
