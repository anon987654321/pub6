# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "ipaddr"
require "timeout"
require_relative "../lib/outbound/ssrf_guard"

module Contracts
  module MasterClient
    DEFAULT_TIMEOUT = 45
    # One response budget serves the HTTPS guard and the loopback path;
    # two literals would let the budgets drift apart silently.
    MAX_RESPONSE_BYTES = 2_000_000

    module_function

    def configured?
      !token.nil?
    end

    def token
      value = ENV["MASTER_INGRESS_TOKEN"].to_s.strip
      value unless value.empty?
    end

    def base_url
      value = ENV["MASTER_WEB_INGRESS_URL"].to_s.strip
      value = ENV["MASTER_WEB_URL"].to_s.strip if value.empty?
      value = value.delete_suffix("/")
      value.empty? ? "http://127.0.0.1:53187" : value
    end

    class Client
      def initialize(base_url: Contracts::MasterClient.base_url, token: Contracts::MasterClient.token,
                     timeout: Contracts::MasterClient::DEFAULT_TIMEOUT)
        origin = URI(base_url)
        unless origin.is_a?(URI::HTTP) && origin.host && origin.userinfo.nil? && origin.query.nil? &&
               origin.fragment.nil? && ["", "/"].include?(origin.path)
          raise URI::InvalidURIError, "MASTER ingress requires an HTTP(S) origin"
        end
        @base_url = origin.to_s.delete_suffix("/")
        @token = token.to_s
        @timeout = Float(timeout)
        raise ArgumentError, "invalid ingress timeout" unless @timeout.finite? && @timeout.positive?
      end

      def available?
        @token != "" && health.fetch("ok", false)
      rescue StandardError
        false
      end

      def health
        get("/ingress/health")
      end

      def turn(message, session_key: nil, channel: "rails")
        return { "ok" => false, "error" => "MASTER_INGRESS_TOKEN not configured", "output" => "" } if @token.empty?

        key = session_key.to_s.strip
        key = "rails:#{Process.pid}" if key.empty?
        post("/ingress/webhook/rails_master",
             { message: message.to_s, session_key: key, channel: channel.to_s })
      rescue StandardError => e
        { "ok" => false, "error" => e.message, "output" => "" }
      end

      private

      def get(path)
        uri = URI.join("#{@base_url}/", path.delete_prefix("/"))
        request(uri, Net::HTTP::Get.new(uri))
      end

      def post(path, body)
        uri = URI.join("#{@base_url}/", path.delete_prefix("/"))
        req = Net::HTTP::Post.new(uri)
        req["Content-Type"] = "application/json"
        req["Authorization"] = "Bearer #{@token}"
        req.body = JSON.generate(body)
        request(uri, req)
      end

      def request(uri, req)
        unless uri.userinfo.nil? && uri.fragment.nil?
          raise URI::InvalidURIError, "MASTER ingress URL credentials and fragments are refused"
        end

        res = if local_endpoint?(uri)
                local_request(uri, req)
              else
                unless uri.is_a?(URI::HTTPS) && uri.port == 443
                  raise URI::InvalidURIError, "hosted MASTER ingress requires HTTPS on port 443"
                end
                Master::Outbound::SsrfGuard.request(
                  uri, req, max_bytes: MAX_RESPONSE_BYTES, timeout: @timeout,
                  open_timeout: 5, read_timeout: @timeout, write_timeout: 5
                )
              end
        return { "ok" => false, "error" => "HTTP #{res.code}", "output" => "" } unless res.is_a?(Net::HTTPSuccess)

        parsed = JSON.parse(res.body.to_s)
        raise JSON::ParserError, "ingress response is not an object" unless parsed.is_a?(Hash)

        parsed
      rescue JSON::ParserError
        { "ok" => false, "output" => "", "error" => "invalid MASTER ingress response" }
      end

      # The explicit loopback exception is not an arbitrary private-network route.
      # Pin localhost, disable proxies, and enforce the same response budget as HTTPS.
      def local_request(uri, req)
        http = Net::HTTP.new(uri.hostname, uri.port, nil)
        http.ipaddr = uri.hostname.downcase == "localhost" ? "127.0.0.1" : IPAddr.new(uri.hostname).to_s
        http.open_timeout = 5
        http.read_timeout = @timeout
        http.write_timeout = 5
        http.max_retries = 0
        response = nil
        body = +"".b
        Timeout.timeout(@timeout) do
          http.start do |connection|
            connection.request(req) do |incoming|
              response = incoming
              incoming.read_body do |chunk|
                raise Master::Outbound::SsrfGuard::ResponseTooLarge, "MASTER ingress response exceeds 2 MB" if body.bytesize + chunk.bytesize > MAX_RESPONSE_BYTES

                body << chunk
              end
            end
          end
        end
        response.body = body
        response
      end

      def local_endpoint?(uri)
        return false unless uri.is_a?(URI::HTTP) && uri.scheme == "http"

        host = uri.hostname.to_s.downcase
        return true if host == "localhost"

        IPAddr.new(host).loopback?
      rescue IPAddr::InvalidAddressError
        false
      end
    end
  end
end
