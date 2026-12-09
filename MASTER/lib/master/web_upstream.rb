# frozen_string_literal: true

require "net/http"
require "timeout"

module Master
  # A dedicated, trusted off-host MASTER web instance. No repository content,
  # browser credential, tools or command dispatch crosses this boundary.
  class WebUpstream
    TIMEOUT = 45
    LIMIT = 1_048_576

    attr_reader :origin

    def initialize(origin:, token:, transport: nil)
      Web.public_host(origin)
      @origin = origin
      @uri = URI("#{origin}/turn")
      @token = token
      @transport = transport || method(:post)
    end

    def turn(line, session:, turn_id: nil)
      unless !line.start_with?("/") || %w[/new /quit /exit].include?(line) || (line == "/stop" && turn_id && session)
        return Result.new(status: "REFUSED", reason: "upstream command refused", reply: "")
      end

      payload = { text: line, session: session }
      payload[:turn_id] = turn_id if turn_id
      body = JSON.generate(payload)
      return unavailable("upstream request exceeds limit") if body.bytesize > LIMIT

      data = Timeout.timeout(TIMEOUT) { @transport.call(body) }
      return unavailable("invalid upstream response") unless data.is_a?(Hash) &&
        %w[PASS FAIL INCONCLUSIVE REFUSED].include?(data["status"]) &&
        data["reason"].is_a?(String) && data["reply"].is_a?(String)

      Result.new(status: data.fetch("status"), reason: data.fetch("reason"), reply: data.fetch("reply"))
    rescue Timeout::Error, SystemCallError, IOError, SocketError, OpenSSL::SSL::SSLError, JSON::ParserError
      unavailable("off-host conversation unavailable; retry manually")
    end

    # Read only the active turn identified by the same session and nonce.
    def progress(session:, turn_id:, cursor:)
      body = JSON.generate(text: "/progress", session: session, turn_id: turn_id, cursor: cursor)
      data = Timeout.timeout(3) { @transport.call(body) }
      return unless data.is_a?(Hash) && data["delta"].is_a?(String) &&
        data["cursor"].is_a?(Integer) && data["cursor"] == cursor + data["delta"].bytesize &&
        data["cursor"].between?(cursor, LIMIT) && %w[running cancelled finished].include?(data["state"])

      { delta: data["delta"], cursor: data["cursor"], state: data["state"] }
    rescue Timeout::Error, SystemCallError, IOError, SocketError, OpenSSL::SSL::SSLError, JSON::ParserError
      nil
    end

    private

    def post(body)
      request = Net::HTTP::Post.new(@uri)
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{@token}"
      request["Origin"] = origin
      request["X-Master-Upstream"] = "1"
      request["Accept-Encoding"] = "identity"
      request.body = body
      # Disable environment proxy inheritance, redirects and automatic retries.
      http = Net::HTTP.new(@uri.host, @uri.port, nil)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.open_timeout = 5
      http.read_timeout = TIMEOUT
      http.write_timeout = 5
      http.max_retries = 0
      bytes = +""
      http.start do |connection|
        connection.request(request) do |response|
          return nil unless response.is_a?(Net::HTTPOK) && response["content-type"].to_s.split(";").first == "application/json"
          response.read_body do |chunk|
            return nil if bytes.bytesize + chunk.bytesize > LIMIT
            bytes << chunk
          end
        end
      end
      JSON.parse(bytes)
    end

    def unavailable(reason)
      Result.new(status: "INCONCLUSIVE", reason: reason, reply: "")
    end
  end
end
