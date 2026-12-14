# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "time"
require "uri"
require "ipaddr"
require "tempfile"

module Master
  # Operator-side bridge for MASTER's attended relay protocol. It forwards
  # each request-NNNN.json to an OpenAI-compatible backend and writes the
  # complete reply-NNNN.json atomically. The backend sees repository content;
  # run it only with the operator's explicit authorization.
  class RelayDaemon
    class Error < StandardError; end

    REQUEST = /\Arequest-(\d{4})\.json\z/
    MAX_BODY = 8 * 1024 * 1024
    DEFAULT_TIMEOUT = 600
    DEFAULT_ATTEMPTS = 5
    DEFAULT_RETRY_BASE = 2.0
    DEFAULT_POLL = 0.5

    attr_reader :turns

    def initialize(dir:, backend_url:, backend_key:, model: nil, timeout: DEFAULT_TIMEOUT,
                   attempts: DEFAULT_ATTEMPTS, retry_base: DEFAULT_RETRY_BASE, poll: DEFAULT_POLL,
                   max_turns: 0, signals: true, io: $stdout)
      @dir = File.expand_path(dir)
      @backend = endpoint(backend_url)
      @key = backend_key.to_s
      raise Error, "relay backend key is empty" if @key.empty?

      @model = model.to_s.empty? ? nil : model.to_s
      @timeout = positive(timeout, "backend timeout")
      @attempts = Integer(attempts)
      raise Error, "backend attempts must be positive" unless @attempts.positive?

      @retry_base = Float(retry_base)
      raise Error, "retry base must be finite and non-negative" unless @retry_base.finite? && @retry_base >= 0

      @poll = positive(poll, "poll interval")
      @max_turns = Integer(max_turns)
      raise Error, "max turns must be non-negative" unless @max_turns >= 0

      @signals = signals
      @io = io
      @turns = 0
      @stop = false
      validate_directory!
    end

    def run
      trap_signals if @signals
      until stopped? || (@max_turns.positive? && @turns >= @max_turns)
        request = next_request
        if request
          serve(request)
          @turns += 1
        else
          sleep @poll
        end
      end
      @turns
    ensure
      restore_signals if @signals
    end

    def stop
      @stop = true
    end

    private

    def stopped? = @stop

    def trap_signals
      @previous = {}
      %w[INT TERM].each do |signal|
        @previous[signal] = Signal.trap(signal) { @stop = true }
      rescue ArgumentError
        nil
      end
    end

    def restore_signals
      (@previous || {}).each { |signal, handler| Signal.trap(signal, handler || "DEFAULT") }
    end

    def validate_directory!
      stat = File.lstat(@dir)
      raise Error, "relay directory must be a directory" unless stat.directory?
      raise Error, "relay directory must be owned by the operator" unless stat.uid == Process.euid
      raise Error, "relay directory must be private" unless (stat.mode & 0o077).zero?

      session = File.lstat(File.join(@dir, ".session"))
      unless session.file? && session.uid == Process.euid && (session.mode & 0o077).zero?
        raise Error, "relay session marker is not private"
      end
    rescue Errno::ENOENT
      raise Error, "relay session is not active"
    end

    def endpoint(url)
      uri = URI.parse(url.to_s)
      raise Error, "relay backend must be an absolute URL" unless uri.is_a?(URI::HTTP) && uri.host
      unless uri.scheme == "https" || (uri.scheme == "http" && loopback?(uri.hostname))
        raise Error, "relay backend must use HTTPS or loopback HTTP"
      end

      path = uri.path.to_s.sub(%r{/+\z}, "")
      path = "#{path}/chat/completions" unless path.end_with?("/chat/completions")
      uri.path = path.empty? ? "/chat/completions" : path
      uri.query = nil
      uri.fragment = nil
      uri
    rescue URI::InvalidURIError
      raise Error, "relay backend URL is invalid"
    end

    def loopback?(host)
      host == "localhost" || IPAddr.new(host).loopback?
    rescue IPAddr::InvalidAddressError
      false
    end

    def positive(value, name)
      number = Float(value)
      raise Error, "#{name} must be positive" unless number.finite? && number.positive?

      number
    end

    def next_request
      Dir.children(@dir).sort.each do |name|
        match = REQUEST.match(name)
        next unless match

        request = File.join(@dir, name)
        reply = File.join(@dir, "reply-#{match[1]}.json")
        next if File.exist?(reply) || File.symlink?(reply)

        return request
      end
      nil
    end

    def serve(request)
      number = File.basename(request)[/request-(\d{4})/, 1]
      reply = File.join(@dir, "reply-#{number}.json")
      return if File.exist?(reply) || File.symlink?(reply)

      body = read_request(request)
      body["stream"] = false
      body["model"] = @model if @model
      response = request_backend(body)
      write_reply(number, response)
      @io.puts "relay0: request #{number}; backend 200; reply #{number}"
    rescue Error => e
      @io.puts "relay0: request #{number || "?"}; failed; #{e.message}"
      write_error(number, e.message) if number
    end

    def read_request(path)
      stat = File.lstat(path)
      raise Error, "request must be a regular file" unless stat.file?
      raise Error, "request must be owned by the operator" unless stat.uid == Process.euid
      raise Error, "request must not be writable by group or other" unless (stat.mode & 0o022).zero?
      raise Error, "request is too large" if stat.size > MAX_BODY

      data = JSON.parse(File.read(path, MAX_BODY))
      raise Error, "request body must be an object" unless data.is_a?(Hash)

      data
    rescue JSON::ParserError
      raise Error, "request is not valid JSON"
    end

    def request_backend(body)
      attempt = 0
      loop do
        attempt += 1
        begin
          response = post(body)
          code = response.code.to_i
          if code == 200
            parsed = JSON.parse(response.body.to_s)
            raise Error, "backend reply has no choices" unless parsed.is_a?(Hash) && parsed["choices"].is_a?(Array)

            return parsed
          end

          raise Error, "backend HTTP #{code}" unless retryable?(code) && attempt < @attempts

          wait = retry_after(response) || backoff(attempt)
          @io.puts "relay0: backend HTTP #{code}; retry #{attempt}/#{@attempts - 1}; wait #{format("%.1f", wait)}s"
          sleep wait
        rescue JSON::ParserError
          raise Error, "backend reply is not valid JSON"
        rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, Net::HTTPBadResponse,
               Net::HTTPHeaderSyntaxError, SystemCallError, IOError, SocketError, OpenSSL::SSL::SSLError => e
          raise Error, "backend transport #{e.class}" unless attempt < @attempts

          wait = backoff(attempt)
          @io.puts "relay0: backend transport #{e.class}; retry #{attempt}/#{@attempts - 1}; wait #{format("%.1f", wait)}s"
          sleep wait
        end
      end
    end

    def post(body)
      # Plain HTTP is local only, including its transport path.
      http = Net::HTTP.new(@backend.hostname, @backend.port, @backend.scheme == "http" ? nil : :ENV)
      http.use_ssl = @backend.scheme == "https"
      http.open_timeout = [@timeout, 15].min
      http.read_timeout = @timeout
      http.write_timeout = @timeout if http.respond_to?(:write_timeout=)
      request = Net::HTTP::Post.new(@backend.request_uri)
      request["Authorization"] = "Bearer #{@key}"
      request["Content-Type"] = "application/json"
      request["Accept"] = "application/json"
      request.body = JSON.generate(body)
      http.request(request)
    end

    def retryable?(code)
      code == 429 || code >= 500
    end

    def retry_after(response)
      value = response["Retry-After"].to_s.strip
      return nil if value.empty?
      seconds = value.match?(/\A\d+(?:\.\d+)?\z/) ? value.to_f : Time.httpdate(value) - Time.now
      raise Error, "backend retry delay exceeds 60-second budget; resume later" if seconds > 60

      [seconds, 0].max
    rescue ArgumentError
      nil
    end

    def backoff(attempt)
      [@retry_base * (2**(attempt - 1)), 60].min
    end

    def write_reply(number, body)
      path = File.join(@dir, "reply-#{number}.json")
      raise Error, "reply already exists" if File.exist?(path) || File.symlink?(path)

      Tempfile.create([".reply-#{number}-", ".tmp"], @dir) do |file|
        file.write(JSON.generate(body))
        file.close
        File.link(file.path, path)
      end
    rescue Errno::EEXIST
      raise Error, "reply already exists"
    end

    def write_error(number, message)
      write_reply(number, { "error" => { "message" => message, "type" => "relay_error" } })
    rescue Error
      nil
    end
  end
end
