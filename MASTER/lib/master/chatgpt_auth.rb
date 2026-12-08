# frozen_string_literal: true

require "base64"
require "digest"
require "json"
require "openssl"
require "securerandom"
require "uri"

module Master
  # OAuth protocol only. The browser, credential store and network own separate boundaries.
  module ChatGPTAuth
    Error = Class.new(StandardError)
    ISSUER = "https://auth.openai.com"
    RESOURCE = "https://api.openai.com/v1"
    PLAN_SCOPE = "chatgpt.tokens.use.direct"
    SCOPES = %W[openid profile email offline_access resource.invoke #{PLAN_SCOPE}].freeze
    CALLBACK_PATH = "/auth/callback"
    JWKS_URL = "#{ISSUER}/.well-known/jwks.json"
    TOKEN_URL = "#{ISSUER}/api/accounts/oauth/token"

    module_function

    def attempt(host_id:, port:, profile: nil)
      raise Error, "invalid OAuth callback port" unless port.is_a?(Integer) && (1..65_535).cover?(port)
      raise Error, "invalid OAuth host ID" unless host_id.is_a?(String) && host_id.match?(/\Aurn:uuid:[0-9a-f-]{36}\z/i)

      client = profile && profile.fetch("client_id")
      raise Error, "invalid OAuth registration" if client && !issued_client?(client)

      transaction = { state: SecureRandom.urlsafe_base64(32), nonce: SecureRandom.urlsafe_base64(32),
                      verifier: SecureRandom.urlsafe_base64(48), client: client,
                      redirect_uri: "http://127.0.0.1:#{port}#{CALLBACK_PATH}" }
      query = { client_id: client || "dynamic_agent_client", ext_agent_host_id: host_id,
                response_type: "code", redirect_uri: transaction.fetch(:redirect_uri), scope: SCOPES.join(" "),
                resource: RESOURCE, state: transaction.fetch(:state), nonce: transaction.fetch(:nonce),
                code_challenge_method: "S256", code_challenge: encode(Digest::SHA256.digest(transaction.fetch(:verifier))) }
      query[:agent_name_hint] = "MASTER" unless client
      query[:id_token_hint] = profile["id_token"] if client && present?(profile["id_token"])
      transaction.merge(url: "#{ISSUER}/api/accounts/authorize?#{URI.encode_www_form(query)}")
    end

    def exchange_form(target, transaction)
      uri = URI.parse(target)
      unless uri.relative? && uri.path == CALLBACK_PATH && !uri.host && !uri.fragment && uri.query
        raise Error, "invalid OAuth callback"
      end

      pairs = URI.decode_www_form(uri.query)
      fields = pairs.to_h
      raise Error, "duplicate OAuth callback parameters" unless fields.size == pairs.size
      unless fields["state"] == transaction.fetch(:state) && !fields.key?("error") && present?(fields["code"])
        raise Error, "OAuth callback rejected"
      end

      client = transaction.fetch(:client) || fields["client_id"]
      unless issued_client?(client) && (!fields.key?("client_id") || fields["client_id"] == client)
        raise Error, "OAuth client mismatch"
      end

      { grant_type: "authorization_code", client_id: client, code: fields.fetch("code"),
        code_verifier: transaction.fetch(:verifier), redirect_uri: transaction.fetch(:redirect_uri), resource: RESOURCE }
    rescue URI::InvalidURIError, ArgumentError
      raise Error, "invalid OAuth callback"
    end

    def refresh_form(profile)
      client = profile.fetch("client_id")
      refresh = profile.fetch("refresh_token")
      raise Error, "invalid OAuth renewal credentials" unless issued_client?(client) && present?(refresh)

      { grant_type: "refresh_token", client_id: client, refresh_token: refresh, resource: RESOURCE }
    end

    def validate_identity(token, jwks:, client:, nonce:, now: Time.now.to_i)
      raise Error, "invalid ID token" unless token.is_a?(String) && token.bytesize <= 65_536

      segments = token.split(".", -1)
      raise Error, "invalid ID token" unless segments.size == 3

      header, claims = segments.take(2).map { |part| JSON.parse(decode(part)) }
      unless header.is_a?(Hash) && header["alg"] == "RS256" && present?(header["kid"]) && !header.key?("crit")
        raise Error, "invalid ID token signing header"
      end

      key = signing_key(jwks, header.fetch("kid"))
      unless key.verify(OpenSSL::Digest::SHA256.new, decode(segments.last), segments.take(2).join("."))
        raise Error, "invalid ID token signature"
      end

      validate_claims(claims, client, nonce, now)
      claims
    rescue JSON::ParserError, KeyError, TypeError, ArgumentError, OpenSSL::OpenSSLError
      raise Error, "invalid ID token"
    end

    def signing_key(jwks, kid)
      keys = jwks.fetch("keys").select { |key| key.is_a?(Hash) && key["kid"] == kid }
      raise Error, "unknown or ambiguous ID token signing key" unless keys.size == 1

      key = keys.first
      unless key["kty"] == "RSA" && (!key.key?("alg") || key["alg"] == "RS256") &&
             (!key.key?("use") || key["use"] == "sig") && (!key.key?("key_ops") || Array(key["key_ops"]).include?("verify"))
        raise Error, "invalid ID token signing key"
      end

      n, e = %w[n e].map { |field| OpenSSL::BN.new(decode(key.fetch(field)), 2) }
      raise Error, "weak ID token signing key" if n.num_bits < 2048 || e < 3 || !e.odd?

      der = OpenSSL::ASN1::Sequence.new([OpenSSL::ASN1::Integer.new(n), OpenSSL::ASN1::Integer.new(e)]).to_der
      OpenSSL::PKey::RSA.new(der)
    end

    def validate_claims(claims, client, nonce, now)
      raise Error, "invalid ID token claims" unless claims.is_a?(Hash) && issued_client?(client) && present?(nonce)

      aud = claims["aud"]
      audiences = aud.is_a?(String) ? [aud] : aud
      valid_aud = audiences.is_a?(Array) && audiences.all? { |value| present?(value) } && audiences.include?(client) &&
                  (audiences.size == 1 || claims["azp"] == client) && (!claims.key?("azp") || claims["azp"] == client)
      valid_time = claims["exp"].is_a?(Integer) && claims["exp"] > now && claims["iat"].is_a?(Integer) && claims["iat"] <= now + 60 &&
                   (!claims.key?("nbf") || (claims["nbf"].is_a?(Integer) && claims["nbf"] <= now))
      unless claims["iss"] == ISSUER && valid_aud && valid_time && claims["nonce"] == nonce && present?(claims["sub"])
        raise Error, "ID token claims rejected"
      end
    end

    def granted_plan?(response)
      response.is_a?(Hash) && response["scope"].is_a?(String) && response["scope"].split.include?(PLAN_SCOPE)
    end

    def issued_client?(value) = value.is_a?(String) && value.match?(/\Aoaiapp_[A-Za-z0-9_-]+\z/)
    def present?(value) = value.is_a?(String) && !value.strip.empty?
    def encode(value) = Base64.urlsafe_encode64(value, padding: false)

    def decode(value)
      raise Error, "invalid base64url" unless value.is_a?(String) && value.match?(/\A[A-Za-z0-9_-]+\z/)

      bytes = Base64.urlsafe_decode64(value)
      raise Error, "invalid base64url" unless encode(bytes) == value

      bytes
    end
  end
end
