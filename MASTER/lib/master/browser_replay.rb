# frozen_string_literal: true

require "tmpdir"
require "digest"
require_relative "process_runner"
require_relative "browser_engines"

module Master
  # The browser sees a disposable replay origin, not the remote site. Only
  # the Ruby HTTP guard may retrieve public resources. The host must isolate
  # browser processes from direct egress, local services and private files.
  class BrowserReplay
    Denied = Class.new(StandardError)
    MAX_BYTES = 1_000_000
    RESOURCE_LIMIT = 20
    TOTAL_BYTES = 4 * MAX_BYTES
    RESOURCE_TYPES = %w[application/javascript text/javascript application/json text/css text/plain application/wasm].freeze

    def initialize(env:, request:, runner:)
      raise Denied, "production browser replay prohibited" if ProductionHost.detected?(env: env)
      raise Denied, "Lightpanda needs an isolated, disposable browser host" unless env["MASTER_BROWSER_ISOLATED"] == "1"

      engines = BrowserEngines.new(env: env, runner: runner)
      binary = engines.resolve("lightpanda")
      if !binary && env["MASTER_AUTO_INSTALL_BROWSERS"] == "1"
        engines.run(%w[prepare lightpanda])
        binary = engines.resolve("lightpanda")
      end
      raise Denied, "run master browsers prepare lightpanda or configure an admitted executable" unless binary

      require "webrick"
      @binary, @request, @runner = File.realpath(binary), request, runner
    end

    def render(uri, response)
      Dir.mktmpdir("master-lightpanda-") do |dir|
        replay = Replay.new(uri, response, @request)
        begin
          version = execute(["version"], dir, 5, 4096).strip
          raise IOError, "Lightpanda version unavailable" if version.empty?

          html = execute(replay.arguments, dir, 25, MAX_BYTES + 1024)
          raise IOError, "Lightpanda dump exceeds budget or is incomplete" if html.bytesize > MAX_BYTES ||
            html.include?("[truncated]") || html.strip.empty?

          { html: html, version: version, binary_sha256: Digest::SHA256.file(@binary).hexdigest,
            resource_requests: replay.count,
            refused_resources: replay.refused, transferred_bytes: replay.bytes,
            resources: replay.resources,
            scope: "same-origin GET replay; changed origin, no live cookies, no external navigation" }
        ensure
          replay.close
        end
      end
    end

    private

    def execute(args, dir, timeout, cap)
      argv = ["env", "-i", "HOME=#{dir}", "PATH=/usr/local/bin:/usr/bin:/bin",
              "TMPDIR=#{dir}", "LIGHTPANDA_DISABLE_TELEMETRY=true", @binary, *args]
      seen = 0
      output, status = @runner.capture(argv, cwd: dir, timeout: timeout) do |chunk|
        seen += chunk.bytesize
        raise IOError, "Lightpanda output exceeds budget" if seen > cap
      end
      raise IOError, "Lightpanda failed (exit #{status})" unless status.zero? && output.bytesize <= cap

      output
    end

    class Replay
      attr_reader :count, :refused, :bytes, :resources

      def initialize(uri, response, request)
        @uri, @response, @request = uri, response, request
        @count, @refused, @bytes = 0, 0, 0
        @resources = []
        @lock = Mutex.new
        @server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 0, MaxClients: 2,
          RequestTimeout: 5, AccessLog: [], Logger: WEBrick::Log.new(File::NULL))
        @port = @server.config.fetch(:Port)
        @origin = "http://127.0.0.1:#{@port}"
        @server.mount_proc("/") { |req, res| serve(req, res) }
        @thread = Thread.new { @server.start }
      end

      def arguments
        ["fetch", "#{@origin}#{@uri.request_uri}", "--dump", "html",
         "--dump-max-bytes", MAX_BYTES.to_s, "--fail-on-http-error",
         "--wait-until", "networkidle", "--wait-ms", "8000", "--terminate-ms", "12000",
         "--http-proxy", @origin, "--http-max-concurrent", "2",
         "--http-max-response-size", MAX_BYTES.to_s, "--http-timeout", "5000",
         "--v8-max-heap-mb", "128", "--load-resources", "stylesheet", "--log-level", "fatal"]
      end

      def close
        @server.shutdown
        @thread.join
      end

      def serve(req, res)
        @lock.synchronize do
          return refuse(res) unless admitted_request?(req)

          @count += 1
          path = req.request_uri.request_uri
          return serve_document(res) if path == @uri.request_uri

          serve_resource(req, res, path)
        end
      rescue StandardError
        @lock.synchronize { refuse(res) }
      end

      def admitted_request?(req)
        req.request_method == "GET" && req["host"] == "127.0.0.1:#{@port}" &&
          req.request_uri&.host == "127.0.0.1" && req.request_uri.port == @port &&
          req.request_uri.scheme == "http" && @count < RESOURCE_LIMIT
      end

      def serve_document(res)
        return refuse(res) if @bytes + @response.body.bytesize > TOTAL_BYTES

        @bytes += @response.body.bytesize
        deliver(res, @response)
      end

      def serve_resource(req, res, path)
        return refuse(res) if req["sec-fetch-dest"] == "document" || @bytes >= TOTAL_BYTES

        target = @uri.dup
        target.path, target.query = path.split("?", 2)
        return refuse(res) unless target.origin == @uri.origin

        remaining = [MAX_BYTES, TOTAL_BYTES - @bytes].min
        incoming = @request.call(target, Net::HTTP::Get.new(target, "User-Agent" => "MASTER public replay"),
                                 max_bytes: remaining, timeout: 5)
        return refuse(res) unless incoming.is_a?(Net::HTTPSuccess) && RESOURCE_TYPES.include?(incoming.content_type) &&
          incoming.body.bytesize <= remaining

        @bytes += incoming.body.bytesize
        @resources << { url: target.to_s, bytes: incoming.body.bytesize, sha256: Digest::SHA256.hexdigest(incoming.body) }
        deliver(res, incoming)
      end

      def deliver(res, incoming)
        res.status = 200
        res["Content-Type"] = incoming["content-type"]
        res["Cache-Control"] = "no-store"
        res["Content-Security-Policy"] = "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-src 'none'"
        res.body = incoming.body
      end

      def refuse(res)
        @refused += 1
        res.status = 403
        res.body = ""
      end
    end
  end
end
