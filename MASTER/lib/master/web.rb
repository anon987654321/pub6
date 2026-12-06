# frozen_string_literal: true

require "json"
require "openssl"
require "securerandom"
require "stringio"

module Master
  # Local operator surface. Public deployment needs a separate security review.
  class Web
    MAX_BODY = 1_048_576
    FACE = File.join(ROOT, "web", "index.html")
    PARTICLES = File.join(ROOT, "web", "particles.js")

    def self.start(env: ENV, output: $stdout)
      require "webrick"
      port = Integer(env.fetch("MASTER_WEB_PORT", "53187"))
      token = SecureRandom.hex(32)
      app = new(port: port, token: token, env: env)
      server = WEBrick::HTTPServer.new(
        BindAddress: "127.0.0.1", Port: port, AccessLog: [],
        MaxClients: 4, RequestTimeout: 15
      )
      server.mount_proc("/") { |request, response| app.serve(request, response) }
      %w[INT TERM].each { |signal| trap(signal) { server.shutdown } }
      output.puts("web0: http://127.0.0.1:#{port}")
      output.puts("web0: local access token #{token}")
      output.flush
      server.start
      0
    end

    def initialize(port:, token:, env: ENV, root: nil, provider: :env)
      @origin = "http://127.0.0.1:#{port}"
      @host = "127.0.0.1:#{port}"
      @token = "Bearer #{token}"
      @lock = Mutex.new
      @output = StringIO.new
      model = provider == :env ? Provider.from_env(env, local_only: true) : provider
      @cli = CLI.new(io: @output, root: root, env: env, provider: model, voice: nil)
      @html = File.read(FACE, encoding: "UTF-8")
      @particles = File.read(PARTICLES, encoding: "UTF-8")
      @policy = content_policy
    end

    def serve(request, response)
      headers(response)
      return json(response, 403, error: "invalid host") unless request["host"] == @host

      case [request.request_method, request.path]
      when ["GET", "/"]
        response["Content-Type"] = "text/html; charset=utf-8"
        response.body = @html
      when ["GET", "/particles.js"]
        response["Content-Type"] = "text/javascript; charset=utf-8"
        response.body = @particles
      when ["GET", "/up"]
        json(response, 200, status: "ready", mode: "local read-only")
      when ["POST", "/turn"]
        turn(request, response)
      else
        json(response, 404, error: "not found")
      end
    end

    private

    def headers(response)
      response["Cache-Control"] = "no-store"
      response["X-Content-Type-Options"] = "nosniff"
      response["Referrer-Policy"] = "no-referrer"
      response["Content-Security-Policy"] = @policy
      response["Permissions-Policy"] = "camera=(self), microphone=(self)"
    end

    def content_policy
      hashes = %w[script style].map do |tag|
        source = @html.match(%r{<#{tag}>(.*?)</#{tag}>}m).captures.first
        "'sha256-#{Digest::SHA256.base64digest(source)}'"
      end
      "default-src 'none'; script-src 'self' #{hashes[0]}; style-src #{hashes[1]}; " \
        "connect-src 'self'; media-src 'self' blob:; base-uri 'none'; frame-ancestors 'none'; form-action 'self'"
    end

    def turn(request, response)
      return json(response, 403, error: "invalid origin") unless request["origin"] == @origin
      return json(response, 401, error: "access token required") unless authorized?(request["authorization"])
      return json(response, 415, error: "JSON required") unless request["content-type"] == "application/json"

      return json(response, 413, error: "request exceeds limit or has no fixed length") unless valid_length?(request)

      payload = JSON.parse(request.body)
      return json(response, 400, error: "JSON object required") unless payload.is_a?(Hash)

      line = payload.fetch("text")
      return json(response, 400, error: "nonempty text required") unless line.is_a?(String) && !line.strip.empty?
      return json(response, 409, error: "another turn is active") unless @lock.try_lock

      begin
        @output.truncate(0)
        @output.rewind
        result = @cli.browser_turn(line.strip)
        json(response, 200, status: result.status, reason: result.reason, reply: result.reply, output: @output.string)
      ensure
        @lock.unlock
      end
    rescue JSON::ParserError, KeyError, TypeError
      json(response, 400, error: "invalid JSON request")
    end

    def valid_length?(request)
      length = request["content-length"]
      length&.match?(/\A[0-9]+\z/) && length.to_i.between?(1, MAX_BODY) && !request["transfer-encoding"]
    end

    def authorized?(header)
      return false unless header && header.bytesize == @token.bytesize

      OpenSSL.fixed_length_secure_compare(header, @token)
    end

    def json(response, code, **payload)
      response.status = code
      response["Content-Type"] = "application/json; charset=utf-8"
      response.body = JSON.generate(payload)
    end
  end
end
