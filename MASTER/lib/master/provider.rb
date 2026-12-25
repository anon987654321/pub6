# frozen_string_literal: true

require "net/http"
require "json"
require "time"
require "uri"
require "digest"
require "openssl"
require "securerandom"
require "set"
require "timeout"
require "fileutils"
require "tempfile"
require "socket"
require_relative "provenance"
require_relative "retry_policy"

module Master
  # Transport only: turns the neutral history into one provider's wire format
  # and back. It knows no policy. Model spec: MASTER_MODEL=provider:model.
  class Provider
    Error = Class.new(StandardError)
    ContextOverflow = Class.new(Error)

    OPENAI_PATH = "/chat/completions"
    PRESETS = {
      "anthropic" => { format: :anthropic, base: "https://api.anthropic.com/v1", key: "ANTHROPIC_API_KEY" },
      "openai" => { format: :openai, base: "https://api.openai.com/v1", key: "OPENAI_API_KEY" },
      "openrouter" => { format: :openai, base: "https://openrouter.ai/api/v1", key: "OPENROUTER_API_KEY" },
      "xai" => { format: :openai, base: "https://api.x.ai/v1", key: "XAI_API_KEY" },
      "deepseek" => { format: :openai, base: "https://api.deepseek.com", key: "DEEPSEEK_API_KEY" },
      "zai" => { format: :openai, base: "https://api.z.ai/api/paas/v4", key: "ZAI_API_KEY" },
      "gemini" => { format: :openai, base: "https://generativelanguage.googleapis.com/v1beta/openai",
                    key: "GEMINI_API_KEY" },
      "ollama" => { format: :openai, base: "http://127.0.0.1:11434/v1", key: nil },
      "gateway" => { format: :openai, base: "http://127.0.0.1:8080/v1", key: nil, base_env: "MASTER_GATEWAY_URL",
                     optional_key: "MASTER_GATEWAY_API_KEY" },
      "oxllm" => { format: :openai, base: "http://127.0.0.1:8080/v1", optional_key: "MASTER_LLM_GATEWAY_KEY" },
      "freellmapi" => { format: :openai, base: "http://127.0.0.1:3001/v1", key: "FREELLMAPI_API_KEY" },
      "kilo" => { format: :openai, base: "https://ai-gateway.kilo.ai/api/v1", key: nil,
                  optional_key: "KILO_API_KEY" },
      "relay" => { format: :openai, base: nil, key: nil, base_env: "MASTER_RELAY_DIR" }
    }.freeze
    DEFAULT = "anthropic:claude-opus-5-6"
    CONTEXT_OVERFLOW = "longer than the context length"

    RETRIES = 2
    FREE_GATEWAY_RETRIES = 6
    MODEL_TIMEOUT = 900
    INVENTORY_TIMEOUT = 3
    RETRY_AFTER_CAP_S = 60.0
    CIRCUIT_THRESHOLD = 3
    CIRCUIT_COOLDOWN_S = 60.0

    attr_reader :name, :model, :format, :last_provenance
    # [origin label, reason] when this provider replaced a preferred one.
    attr_accessor :fallback

    def self.free_policy?(env)
      env["MASTER_FIX_FREE_ONLY"] == "1" || env["MASTER_FREE_MODEL"] == "1" ||
        free_gateway_spec?(env["MASTER_MODEL"])
    end

    def self.free_gateway_spec?(spec)
      spec.to_s.strip.match?(/\A(?:oxllm|freellmapi|kilo):[^\s,]+\z/)
    end

    # The configured provider, or nil when none is usable (offline mode).
    # What a repair run looked for and did not find, in one line, so an empty
    # endpoint list teaches instead of dead-ending. A probe is injected so a
    # test never opens a socket.
    def self.absence_line(env = ENV, probe: method(:listening?))
      missing = PRESETS.count { |_name, preset| preset[:key] && env[preset[:key]].to_s.empty? }
      ports = PRESETS.filter_map { |_name, preset| loopback_port(env[preset[:base_env].to_s] || preset[:base]) }
                     .uniq.reject { |port| probe.call(port) }
      parts = []
      parts << "no key for #{missing} providers" if missing.positive?
      parts << "no listener on #{ports.join(', ')}" unless ports.empty?
      parts << "no MASTER_RELAY_DIR" if env["MASTER_RELAY_DIR"].to_s.empty?
      parts.empty? ? nil : parts.join("; ")
    end

    def self.loopback_port(base)
      uri = URI.parse(base.to_s)
      return nil unless %w[127.0.0.1 localhost].include?(uri.host)

      uri.port
    rescue URI::InvalidURIError
      nil
    end

    def self.listening?(port, timeout: 0.15)
      Socket.tcp("127.0.0.1", port, connect_timeout: timeout).close
      true
    rescue SystemCallError
      false
    end

    # A per-route circuit breaker for repeated transport failures. State is
    # process-local: one MASTER run, one breaker. A cooled route refuses new
    # calls until the cooldown passes, then lets one call probe it.
    def self.circuit_open?(label)
      circuit_mutex.synchronize do
        opened_at = circuits.dig(label, :opened_at)
        return false unless opened_at

        if monotonic - opened_at >= CIRCUIT_COOLDOWN_S
          circuits[label][:opened_at] = nil
          false
        else
          true
        end
      end
    end

    def self.circuit_remaining(label)
      circuit_mutex.synchronize do
        opened_at = circuits.dig(label, :opened_at)
        return 0 unless opened_at

        remaining = CIRCUIT_COOLDOWN_S - (monotonic - opened_at)
        remaining.positive? ? remaining.round : 0
      end
    end

    def self.circuit_failure(label)
      circuit_mutex.synchronize do
        state = circuits[label] ||= { failures: 0, opened_at: nil }
        state[:failures] += 1
        return if state[:opened_at] || state[:failures] < CIRCUIT_THRESHOLD

        state[:opened_at] = monotonic
        Log.out("model", "#{label}: circuit opened for #{CIRCUIT_COOLDOWN_S.to_i}s after #{state[:failures]} failed calls")
      end
    end

    def self.circuit_success(label)
      circuit_mutex.synchronize { circuits[label] = { failures: 0, opened_at: nil } }
    end

    def self.circuit_clear!
      circuit_mutex.synchronize { @circuits = {} }
    end

    def self.circuits
      @circuits ||= {}
    end

    def self.circuit_mutex
      @circuit_mutex ||= Mutex.new
    end

    def self.monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    # Injectable boundary so a test never sleeps for real.
    def self.retry_wait(seconds)
      sleep(seconds) if seconds&.positive?
    end

    def self.from_env(env = nil, local_only: false, external_review: nil, **variables)
      env = variables.empty? ? (env || ENV) : (env || {}).to_h.merge(variables)
      external_review = env["MASTER_ALLOW_EXTERNAL_REVIEW"] == "1" if external_review.nil?
      spec = configured_spec(env, local_only)
      return nil unless spec

      name, model = spec.split(":", 2)
      if free_policy?(env) && name != "relay" && !free_gateway_spec?(spec)
        raise Error, "free-model policy refuses #{name}"
      end
      raise Error, "model must be provider:model" if model.to_s.strip.empty?
      preset = PRESETS.fetch(name) { raise Error, "unknown provider #{name}; known: #{PRESETS.keys.join(', ')}" }
      base = env[preset[:base_env].to_s] || preset[:base]
      return nil if name == "relay" && local_only

      return relay_provider(name, model, spec, base, env, external_review) if name == "relay"
      return nil if local_only && (!%w[ollama gateway].include?(name) || !loopback?(base))

      key = env[preset[:key] || preset[:optional_key]] if preset[:key] || preset[:optional_key]
      raise Error, "#{preset[:key]} is not set for #{spec}" if preset[:key] && key.to_s.empty?
      key = nil if key.to_s.empty?
      validate_authenticated_gateway!(base) if name == "gateway" && key

      reserve = gateway_reserve(name, base, env)
      new(name: name, model: model, key: key, base: base, format: preset[:format], gateway_reserve: reserve,
          timeout: model_timeout(env), external_review: external_review, streaming: env["MASTER_STREAM"] != "0")
    end

    def self.validate_authenticated_gateway!(base)
      return if loopback?(base)

      uri = URI(base)
      return if uri.scheme == "https" && uri.host && !uri.userinfo && !uri.query && !uri.fragment

      raise Error, "authenticated gateway requires HTTPS or loopback"
    end
    private_class_method :validate_authenticated_gateway!

    def self.relay_provider(name, model, spec, base, env, external_review)
      raise Error, "relay requires MASTER_RELAY_ALLOW_EXTERNAL=1" unless env["MASTER_RELAY_ALLOW_EXTERNAL"] == "1"
      raise Error, "MASTER_RELAY_DIR is not set for #{spec}" if base.to_s.strip.empty?

      timeout = Float(env.fetch("MASTER_RELAY_TIMEOUT", "3600"))
      raise Error, "invalid relay timeout" unless timeout.finite? && timeout >= 0
      new(name: name, model: model, key: nil, base: base, format: :openai, http: relay(base, timeout),
          timeout: model_timeout(env, default: timeout + 1), external_review: external_review)
    end

    # One elapsed-time budget covers discovery, tokenization, retries and reply.
    # Socket inactivity limits alone cannot bound a trickling response.
    def self.model_timeout(env, default: MODEL_TIMEOUT)
      seconds = Float(env.fetch("MASTER_MODEL_TIMEOUT", default))
      raise Error, "MASTER_MODEL_TIMEOUT must be positive and finite" unless seconds.finite? && seconds.positive?

      seconds
    rescue ArgumentError, TypeError
      raise Error, "MASTER_MODEL_TIMEOUT must be positive and finite"
    end

    # An attended session answers each request: MASTER writes request-N.json
    # and waits for reply-N.json, an OpenAI chat-completion body, in dir.
    def self.relay(dir, timeout)
      session = nil
      turn = 0
      lambda do |_url, body, _headers|
        session ||= claim_relay(dir)
        turn += 1
        number = format("%04d", turn)
        request = File.join(session, "request-#{number}.json")
        reply = File.join(session, "reply-#{number}.json")
        raise Error, "stale relay reply" if File.exist?(reply) || File.symlink?(reply)

        write_relay_request(request, body)
        await_relay_reply(reply, timeout)
      end
    end

    def self.write_relay_request(request, body)
      Tempfile.create([".#{File.basename(request)}-", ".tmp"], File.dirname(request)) do |file|
        file.write(JSON.pretty_generate(body))
        file.close
        File.link(file.path, request)
      end
    end

    def self.await_relay_reply(reply, timeout)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      until File.exist?(reply) || File.symlink?(reply)
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise Timeout::Error unless remaining.positive?

        sleep [0.5, remaining].min
      end
      File.open(reply, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        stat = file.stat
        raise Error, "unsafe relay reply" unless stat.file? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
        # A no-overwrite publisher may still be unlinking its private temp name.
        settle = [deadline, Process.clock_gettime(Process::CLOCK_MONOTONIC) + 0.1].min
        while stat.nlink > 1
          remaining = settle - Process.clock_gettime(Process::CLOCK_MONOTONIC)
          break unless remaining.positive?

          sleep [0.01, remaining].min
          stat = file.stat
        end
        raise Error, "unsafe relay reply" unless stat.nlink == 1 && (stat.mode & 0o077).zero?

        JSON.parse(file.read)
      end
    end

    def self.claim_relay(dir)
      FileUtils.mkdir_p(dir, mode: 0o700)
      stat = File.lstat(dir)
      unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
        raise Error, "relay directory must be private and owned by the operator"
      end

      dir = File.realpath(dir)
      raise Error, "relay requires a fresh empty directory; after confirming no attended session owns #{dir}, remove its stale .session, request-* and reply-* files and retry" unless Dir.empty?(dir)

      File.open(File.join(dir, ".session"), File::WRONLY | File::CREAT | File::EXCL, 0o600) { |f| f.puts(Process.pid) }
      dir
    end

    def self.gateway_reserve(name, base, env)
      return unless name == "gateway" && env["MASTER_GATEWAY_PREFLIGHT"] == "1"
      unless env["MASTER_GATEWAY_LOCAL_ONLY"] == "1" && loopback?(base) && URI(base).path == "/v1"
        raise Error, "context preflight requires an attested loopback llama.cpp gateway at /v1"
      end

      reserve = Integer(env.fetch("MASTER_GATEWAY_REPLY_TOKENS", "4096"), 10)
      raise Error, "gateway reply token reservation must be positive" unless reserve.positive?

      reserve
    rescue ArgumentError
      raise Error, "gateway reply token reservation must be a positive integer"
    end

    # Configuration validation must work before any model is installed.
    def self.council_specs(env)
      configured = env["MASTER_COUNCIL_MODELS"]
      return nil if configured.to_s.strip.empty?

      specs = configured.split(",", -1).map(&:strip)
      external = env["MASTER_ALLOW_EXTERNAL_REVIEW"] == "1"
      distinct = specs.size == Agent::SPECIALISTS.size && specs.uniq.size == specs.size
      if external
        valid = specs.all? { |spec| spec.match?(/\A[a-z0-9][a-z0-9_-]*:[^\s,]+\z/i) }
        raise Error, "MASTER_COUNCIL_MODELS requires three distinct provider:model specifications when external review is enabled" unless distinct && valid
      else
        valid = specs.all? { |spec| spec.match?(/\Aollama:[^\s,]+\z/) && !cloud_model?(spec.delete_prefix("ollama:")) }
        unique_names = specs.map { |spec| canonical_ollama_name(spec.delete_prefix("ollama:")) }.uniq.size == specs.size
        raise Error, "MASTER_COUNCIL_MODELS requires three distinct ollama:model specifications" unless distinct && valid && unique_names
      end

      specs
    end

    # Admission is separate from preparation. An endpoint label does not
    # attest that an installed model runs locally. Like from_env, a bare
    # `MASTER_COUNCIL_MODELS => specs` literal is accepted as variables and
    # merged into the environment instead of dying as an unknown keyword.
    def self.council_from_env(env = ENV, discover: false, lead: nil, **variables)
      env = variables.empty? ? env : (env || ENV).to_h.merge(variables)
      specs = council_specs(env)
      external = env["MASTER_ALLOW_EXTERNAL_REVIEW"] == "1"
      if !specs && discover
        specs = installed_council_specs(lead: lead)
        external = false
      end
      return unless specs

      Agent::SPECIALISTS.zip(specs).to_h.transform_values do |spec|
        member = from_env(env.to_h.merge("MASTER_MODEL" => spec), local_only: !external, external_review: external)
        unless member && (external || member.local_repair?(env))
          raise Error, "council member #{spec} is unavailable or not admitted locally"
        end
        member
      end
    end

    def self.loopback?(base)
      uri = URI(base)
      uri.scheme == "http" && uri.host == "127.0.0.1" && !uri.userinfo && !uri.query && !uri.fragment
    rescue URI::InvalidURIError
      false
    end

    def self.configured_spec(env, local_only)
      explicit = env["MASTER_MODEL"].to_s.strip
      return explicit unless explicit.empty?
      return nil if free_policy?(env)

      preferred = env["MASTER_LOCAL_MODELS"].to_s.strip
      return local_model(preferences: preferred.split(",", -1).map(&:strip)) unless preferred.empty?

      (local_model if local_models?(env)) || (DEFAULT if !local_only && env["ANTHROPIC_API_KEY"])
    end

    # Local inference is opt-in: it saturates a small machine.
    def self.local_models?(env) = !free_policy?(env) && env["MASTER_AUTO_INSTALL_MODELS"] == "1"

    def self.canonical_ollama_name(name)
      name.split("/").last.to_s.include?(":") ? name : "#{name}:latest"
    end

    def self.cloud_model?(name)
      name.match?(/(?:\A|[-:])cloud(?:\z|[-:])/i)
    end

    # Discovery reads only model metadata. Cloud aliases can have local names.
    # The operator forbids local models: with nothing reported as installed, no
    # probe, fallback, route or council can admit one. MASTER_ALLOW_LOCAL_MODELS=1
    # opts back in for a session that asks for them by name.
    def self.local_models_allowed?(env = ENV)
      env["MASTER_ALLOW_LOCAL_MODELS"].to_s == "1"
    end

    def self.ollama_models
      return [] unless local_models_allowed?

      response = Timeout.timeout(INVENTORY_TIMEOUT) do
        Net::HTTP.start("127.0.0.1", 11434, nil, open_timeout: 0.5, read_timeout: 1) do |http|
          http.get("/api/tags")
        end
      end
      return [] unless response.is_a?(Net::HTTPSuccess)

      data = JSON.parse(response.body)
      return [] unless data.is_a?(Hash) && data["models"].is_a?(Array)

      data["models"]
    rescue SystemCallError, IOError, Timeout::Error, JSON::ParserError
      []
    end

    def self.installed_local_models(models = ollama_models)
      models.filter_map do |entry|
        next unless entry.is_a?(Hash)

        name = entry["name"]
        next unless name.is_a?(String) && !name.empty? && !cloud_model?(name)
        next unless entry["remote_host"].to_s.empty? && entry["remote_model"].to_s.empty?

        canonical_ollama_name(name)
      end.uniq
    end

    # Local inventory can contain multiple tags for one set of weights.
    # Automatic councils require three distinct reported digests, not just names.
    # This is discovery metadata, not independent verification of model weights.
    def self.installed_council_specs(lead: nil, models: ollama_models)
      candidates = models.filter_map do |entry|
        name = installed_local_models([entry]).first
        next unless name

        digest = entry["digest"].to_s.downcase
        next unless digest.match?(/\A(?:sha256:)?[0-9a-f]{64}\z/)

        [name, digest.delete_prefix("sha256:")]
      end
      # Conflicting records for a tag cannot establish its weight identity.
      candidates = candidates.group_by(&:first).values.filter_map do |entries|
        entries.first if entries.uniq.one?
      end
      lead_name = canonical_ollama_name(lead.model) if lead.is_a?(Provider) && lead.name == "ollama"
      lead_digest = candidates.find { |name, _| name == lead_name }&.last
      selected = candidates.sort_by { |name, digest| [digest == lead_digest ? 1 : 0, name] }.uniq(&:last).first(3)
      return unless selected.size == 3

      selected.map { |name, _| "ollama:#{name}" }
    end

    def self.local_model(preferences: nil)
      names = installed_local_models
      if preferences
        selected = preferences.reject(&:empty?).map { |name| canonical_ollama_name(name) }.find { |name| names.include?(name) }
        return "ollama:#{selected}" if selected
      elsif names.size == 1
        return "ollama:#{names.first}"
      end
      nil
    end

    def initialize(name:, model:, key:, base:, format:, http: nil, gateway_reserve: nil, timeout: MODEL_TIMEOUT, external_review: false, streaming: true)
      @name = name
      @model = model
      @key = key
      @base = base
      @format = format
      @http = http || method(:post)
      @native_http = http.nil?
      @streaming = streaming
      @gateway_reserve = gateway_reserve
      @timeout = self.class.model_timeout({ "MASTER_MODEL_TIMEOUT" => timeout })
      @external_review = external_review
    end

    def label = "#{name}:#{model}"

    def keyed? = !@key.to_s.empty?

    # OpenAI-compatible providers accept a JSON Schema response format;
    # Anthropic's Messages API does not.
    def supports_schema? = @format == :openai

    # Admission is a route label with its evidence, not proof of weights or
    # operator authorization. The runtime records it; it never raises a claim.
    def admission_status
      status, evidence =
        if name == "relay" then ["attended", "operator relay session"]
        elsif name == "ollama" && self.class.loopback?(@base) then ["local", "loopback ollama endpoint"]
        elsif name == "gateway" && self.class.loopback?(@base) then ["local", "loopback gateway"]
        elsif %w[oxllm freellmapi kilo].include?(name) then ["free_gateway", "configured free gateway"]
        elsif keyed? then ["remote", "keyed provider"]
        else ["unverified", "no admission evidence"]
        end
      { status: status, evidence: evidence }
    end

    def local_repair?(env = ENV)
      return false if name == "relay"
      return false unless self.class.loopback?(@base)
      return installed_ollama? if name == "ollama"

      name == "gateway" && env["MASTER_GATEWAY_LOCAL_ONLY"] == "1"
    end

    def attended_repair?(env)
      name == "relay" && !@native_http && env["MASTER_RELAY_ALLOW_EXTERNAL"] == "1" &&
        env["MASTER_MODEL"] == label && !@base.to_s.empty? && @base == env["MASTER_RELAY_DIR"]
    end

    # The gateway operator must authorize repository disclosure and attest
    # that upstream routing is free-only. Loopback alone proves neither.
    def free_gateway_repair?(env)
      return false unless env["MASTER_ALLOW_EXTERNAL_REPAIR"] == "1" && env["MASTER_FREE_GATEWAYS_ONLY"] == "1"

      %w[oxllm freellmapi].include?(name) && self.class.loopback?(@base) &&
        @base == PRESETS.fetch(name).fetch(:base) &&
        (name == "oxllm" ? %w[basic strong smart].include?(model) : model == "auto")
    end

    # A keyed remote route may repair only when the operator names the host
    # that receives the checkout and the configured base is that host.
    def paid_remote_repair?(env)
      return false unless env["MASTER_ALLOW_EXTERNAL_REPAIR"] == "1" && env["MASTER_GATEWAY_UPSTREAM"] == "paid"

      host = env["MASTER_GATEWAY_DISCLOSURE_HOST"].to_s.strip
      return false if host.empty? || @key.to_s.empty?

      self.class.https?(@base) && URI(@base).host == host
    rescue URI::InvalidURIError
      false
    end

    # A configured endpoint is not permission to disclose a checkout.
    def repository_access?(env = ENV)
      return local_repair?(env) || attended_repair?(env) || free_gateway_repair?(env) || free_remote_gateway_repair?(env) if self.class.free_policy?(env)

      local_repair?(env) || attended_repair?(env) || free_gateway_repair?(env) || paid_remote_repair?(env) ||
        free_remote_gateway_repair?(env)
    end

    # Keyless remote free gateways (e.g. Kilo AI Gateway). Repository
    # disclosure requires explicit authorization; the model label must name a
    # free route and the base must match the configured preset.
    def free_remote_gateway_repair?(env)
      return false unless env["MASTER_ALLOW_EXTERNAL_REPAIR"] == "1" && env["MASTER_FREE_GATEWAYS_ONLY"] == "1"

      name == "kilo" && self.class.https?(@base) &&
        @base == PRESETS.fetch("kilo").fetch(:base) &&
        model.to_s.match?(/(:free|\/free)\z/)
    end

    def self.https?(base)
      uri = URI(base.to_s)
      uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo && !uri.query && !uri.fragment
    rescue URI::InvalidURIError
      false
    end

    def installed_ollama?
      !self.class.cloud_model?(model) &&
        self.class.installed_local_models.include?(self.class.canonical_ollama_name(model))
    end

    # history: [{role: :user|:assistant|:tool, text:, calls:, id:, name:, result:}]
    # returns {text:, calls: [{id:, name:, args:}]}
    def chat(system:, history:, tools:, schema: nil)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      reply = Timeout.timeout(@timeout) { exchange(system: system, history: history, tools: tools, schema: schema) }
      @last_provenance = Provenance.capture(provider: self, system: system, history: history, reply: reply,
                                           usage: @last_usage, started: started)
      reply
    rescue Timeout::Error
      raise Error, "#{label}: model request timed out; server-side cancellation unverified"
    rescue SystemCallError, IOError, OpenSSL::SSL::SSLError, SocketError => e
      raise Error, "#{label} transport unavailable (#{e.class})"
    rescue JSON::ParserError, KeyError, TypeError, NoMethodError => e
      raise Error, "#{label} invalid response (#{e.class})"
    end

    # Stream only tool-free, read-only requests to the existing local endpoint.
    # Other transports retain their normal complete-response contract.
    def chat_stream(system:, history:, tools:, control:, schema: nil)
      return chat(system: system, history: history, tools: tools, schema: schema) unless @streaming && @native_http &&
        @format == :openai && %w[ollama gateway].include?(name) && self.class.loopback?(@base) && tools.empty?

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      Timeout.timeout(@timeout) do
        raise Error, "#{label}: model not installed locally" if name == "ollama" && !installed_ollama?

        body = openai_body(system, history, tools, schema)
        preflight_context(body) if @gateway_reserve
        raise Error, "#{label}: stream cancelled before request" if control.cancelled?

        body[:stream] = true
        reply = stream_reply(body, control)
        @last_provenance = Provenance.capture(provider: self, system: system, history: history, reply: reply,
                                             usage: @last_usage, started: started)
        reply
      end
    rescue Timeout::Error
      raise Error, "#{label}: stream deadline reached; provider-side cancellation unverified"
    rescue SystemCallError, IOError, OpenSSL::SSL::SSLError, SocketError, JSON::ParserError, KeyError, TypeError, NoMethodError => e
      raise Error, "#{label}: incomplete stream (#{e.class})"
    end

    def exchange(system:, history:, tools:, schema: nil)
      if name == "ollama" && !installed_ollama?
        raise Error, "#{label} is not an installed local model"
      end

      if @format == :anthropic
        body = anthropic_body(system, history, tools)
        data = @http.call("#{@base}/messages", body, anthropic_headers)
        reply = parse_anthropic(data)
      else
        body = openai_body(system, history, tools, schema)
        preflight_context(body) if @gateway_reserve
        data = @http.call("#{@base}#{OPENAI_PATH}", body, openai_headers)
        reply = parse_openai(data, tools)
      end
      validate_reply(reply)
      log_usage(data["usage"])
      reply
    end
    private :exchange

    # Provider-reported counts only. Anthropic separates cache reads and writes
    # from uncached input; OpenAI reports cached tokens within prompt tokens.
    def log_usage(usage)
      @last_usage = usage
      return unless usage.is_a?(Hash)

      counts = if @format == :anthropic
                 { uncached_input: usage["input_tokens"], cache_read: usage["cache_read_input_tokens"],
                   cache_write: usage["cache_creation_input_tokens"], output: usage["output_tokens"] }
               else
                 details = usage["prompt_tokens_details"]
                 { input: usage["prompt_tokens"], cache_read: details.is_a?(Hash) ? details["cached_tokens"] : nil,
                   output: usage["completion_tokens"] }
               end
      counts.select! { |_, count| count.is_a?(Integer) && count >= 0 }
      return if counts.empty?

      Log.out("tokens", "#{label}: #{counts.map { |kind, count| "#{kind} #{count}" }.join('; ')} (provider reported)")
      log_cache_share(counts)
    end
    private :log_usage

    def log_cache_share(counts)
      read = counts[:cache_read]
      return unless read

      total = counts[:input]
      if @format == :anthropic && counts[:uncached_input] && counts[:cache_write]
        total = counts[:uncached_input] + counts[:cache_write] + read
      end
      return unless total&.positive? && read <= total

      Log.out("cache", "#{label}: #{read}/#{total} input tokens reused (#{(100.0 * read / total).round(1)}%)")
    end
    private :log_cache_share

    def anthropic_body(system, history, tools)
      messages = []
      history.each do |m|
        case m[:role]
        when :user
          raise Error, "image review is unavailable on this transport" if m[:image_png] || m[:image_pngs]

          messages << { role: "user", content: m[:text] }
        when :assistant
          content = []
          content << { type: "text", text: m[:text] } unless m[:text].to_s.empty?
          m[:calls].each { |c| content << { type: "tool_use", id: c[:id], name: c[:name], input: c[:args] } }
          messages << { role: "assistant", content: content }
        when :tool
          block = { type: "tool_result", tool_use_id: m[:id], content: m[:result] }
          if messages.last && messages.last[:role] == "user" && messages.last[:content].is_a?(Array)
            messages.last[:content] << block
          else
            messages << { role: "user", content: [block] }
          end
        end
      end
      { model: model, max_tokens: 8192, system: system, messages: messages,
        tools: tools.map { |t| { name: t[:name], description: t[:description], input_schema: t[:parameters] } } }
    end

    def parse_anthropic(data)
      if %w[max_tokens model_context_window_exceeded refusal pause_turn].include?(data["stop_reason"])
        raise Error, "provider stopped before completing its reply: #{data["stop_reason"]}"
      end

      blocks = data.fetch("content")
      unless blocks.is_a?(Array) && blocks.all? { |b| b.is_a?(Hash) && (b["type"] != "text" || b["text"].is_a?(String)) }
        raise Error, "invalid provider content blocks"
      end
      { text: blocks.select { |b| b["type"] == "text" }.map { |b| b["text"] }.join("\n"),
        calls: blocks.select { |b| b["type"] == "tool_use" }
                     .map { |b| { id: b["id"], name: b["name"], args: b["input"] } } }
    end

    def openai_body(system, history, tools, schema = nil)
      messages = [{ role: "system", content: system }]
      history.each do |m|
        case m[:role]
        when :user then messages << { role: "user", content: user_content(m) }
        when :assistant
          msg = { role: "assistant", content: m[:text].to_s }
          unless m[:calls].empty?
            msg[:tool_calls] = m[:calls].map do |c|
              { id: c[:id], type: "function", function: { name: c[:name], arguments: JSON.generate(c[:args]) } }
            end
          end
          messages << msg
        when :tool then messages << { role: "tool", tool_call_id: m[:id], content: m[:result] }
        end
      end
      body = { model: model, messages: messages }
      # Compatible services refuse an empty tool list, which every review sends.
      body[:tools] = tools.map { |t| { type: "function", function: t } } if tools.any?
      # The free router must never fall through to a priced provider.
      if name == "openrouter" && model == "openrouter/free"
        body[:provider] = { max_price: { prompt: 0, completion: 0, request: 0 } }
      end
      body[:response_format] = { type: "json_schema", json_schema: schema } if schema
      body
    end

    def user_content(message)
      images = message[:image_pngs] || (message[:image_png] && [message[:image_png]])
      return message[:text] unless images
      raise Error, "image review requires a loopback provider unless external review is explicitly enabled" unless self.class.loopback?(@base) || @external_review
      unless images.is_a?(Array) && !images.empty? && images.all? { |image| image.is_a?(String) && !image.empty? }
        raise Error, "image review requires a nonempty ordered image array"
      end
      [{ type: "text", text: message[:text] }, *images.map do |image|
        { type: "image_url", image_url: { url: "data:image/png;base64,#{image}" } }
      end]
    end

    def parse_openai(data, tools = [])
      choice = data.fetch("choices").first
      if %w[length content_filter].include?(choice["finish_reason"])
        raise Error, "provider stopped before completing its reply: #{choice["finish_reason"]}"
      end
      message = choice.fetch("message")
      calls = Array(message["tool_calls"]).map { |call| openai_call(call) }
      unless message["content"].nil? || message["content"].is_a?(String)
        raise Error, "invalid provider text"
      end
      content = message["content"].to_s
      content, calls = recover_embedded_calls(content, calls, tools) if ollama_content?(message)
      content = message["reasoning"] if content.empty? && message["reasoning"].is_a?(String)
      { text: content, calls: calls }
    end

    private

    def validate_reply(reply)
      if reply[:calls].empty? && reply[:text].strip.empty?
        raise Error, "provider returned an empty reply"
      end
      reply[:calls].each do |call|
        next if call[:name].is_a?(String) && !call[:name].strip.empty? && call[:args].is_a?(Hash)

        raise Error, "invalid provider tool call"
      end
    end

    def openai_call(call)
      function = call.fetch("function")
      { id: call["id"], name: function["name"], args: arguments(function["arguments"]) }
    end

    def ollama_content?(message)
      @name == "ollama" && message["content"].is_a?(String)
    end

    # Ollama's OpenAI-compatible endpoint returns tool calls in `content` as
    # JSON lines when `tool_calls` is absent. Recover them only when tools were
    # offered; without tools, strip the lines so any real text survives.
    def recover_embedded_calls(content, calls, tools)
      return [content, calls] unless calls.empty?

      lines = content.each_line.map(&:strip).reject(&:empty?)
      return [lines.reject { |line| embedded_call(line) }.join("\n"), calls] if tools.empty?

      offered = tools.map { |tool| tool[:name] }.to_set
      kept = lines.filter_map do |line|
        call = embedded_call(line)
        next line unless call && offered.include?(call[:name])

        calls << call
        nil
      end
      [kept.join("\n"), calls]
    end

    def embedded_call(line)
      parsed = JSON.parse(line)
      return unless parsed.is_a?(Hash) && parsed["name"].is_a?(String) && parsed["arguments"]

      { id: SecureRandom.hex(8), name: parsed["name"], args: arguments(parsed["arguments"]) }
    rescue JSON::ParserError
      nil
    end

    # Ask the selected server to render and tokenize the entire text request.
    # No estimated token counts, source omission or automatic context shifting.
    def preflight_context(body)
      unless name == "gateway" && self.class.loopback?(@base) && URI(@base).path == "/v1"
        raise Error, "context preflight requires a loopback llama.cpp gateway"
      end
      unless body.fetch(:messages).all? { |message| message[:content].is_a?(String) }
        raise Error, "text context preflight cannot account for image tokens"
      end

      capacity = context_request("/props").dig("default_generation_settings", "n_ctx")
      body[:max_tokens] = @gateway_reserve
      rendered = context_request("/apply-template", body).fetch("prompt")
      raise Error, "invalid rendered context" unless rendered.is_a?(String) && !rendered.empty?

      tokens = context_request("/tokenize", { content: rendered, add_special: true, parse_special: true }).fetch("tokens")
      unless capacity.is_a?(Integer) && capacity.positive? && tokens.is_a?(Array) &&
             !tokens.empty? && tokens.all? { |token| token.is_a?(Integer) && token >= 0 }
        raise Error, "invalid context capacity or tokenizer result"
      end

      detail = "#{tokens.size} prompt tokens + #{@gateway_reserve} reply tokens; capacity #{capacity}"
      raise ContextOverflow, "#{label}: context does not fit (#{detail}); no generation sent" if tokens.size + @gateway_reserve > capacity

      Log.out("model", "#{label}: context preflight #{detail}")
    end

    def context_request(path, body = nil)
      uri = URI(@base)
      Net::HTTP.start(uri.host, uri.port, nil, open_timeout: 5, read_timeout: 15) do |http|
        response = body ? http.post(path, JSON.generate(body), "Content-Type" => "application/json") : http.get(path)
        raise Error, "context preflight #{path} returned HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

        JSON.parse(response.body)
      end
    end

    def arguments(raw)
      return raw if raw.is_a?(Hash)

      JSON.parse(raw)
    rescue JSON::ParserError, TypeError
      raise Error, "invalid provider tool arguments"
    end

    def anthropic_headers
      { "x-api-key" => @key.to_s, "anthropic-version" => "2023-06-01" }
    end

    def openai_headers
      @key ? { "Authorization" => "Bearer #{@key}" } : {}
    end

    # SSE frames are byte-buffered across arbitrary HTTP chunk boundaries.
    # Never treat a partial reply, reasoning field or tool call as a verdict.
    def stream_reply(body, control)
      uri = URI("#{@base}#{OPENAI_PATH}")
      request = stream_request(uri, body)
      state = { text: +"", done: false, finished: false }
      buffer = +"".b
      Net::HTTP.start(uri.host, uri.port, nil, use_ssl: uri.scheme == "https", open_timeout: 15, read_timeout: @timeout) do |http|
        http.max_retries = 0
        http.request(request) do |response|
          validate_stream_response(response)
          response.read_body do |chunk|
            raise Error, "#{label}: stream cancelled; provider-side cancellation unverified" if control.cancelled?

            buffer << chunk.b
            while (boundary = buffer.match(/\r?\n\r?\n/))
              consume_frame(buffer.slice!(0, boundary.end(0)), state, control)
            end
            raise Error, "#{label}: SSE frame exceeds limit" if buffer.bytesize > 1_048_576
          end
        end
      end
      raise Error, "#{label}: incomplete stream; no final verdict" unless state[:done] && state[:finished] && buffer.strip.empty? && !state[:text].strip.empty?

      { text: state[:text], calls: [] }
    end

    def stream_request(uri, body)
      request = Net::HTTP::Post.new(uri)
      openai_headers.each { |key, value| request[key] = value }
      request["Content-Type"] = "application/json"
      request["Accept"] = "text/event-stream"
      request["Accept-Encoding"] = "identity"
      request.body = JSON.generate(body)
      request
    end

    def validate_stream_response(response)
      return if response.is_a?(Net::HTTPSuccess) && response["content-type"].to_s.split(";").first == "text/event-stream"

      raise Error, "#{label}: streaming unavailable (HTTP #{response.code}); no automatic retry"
    end

    def consume_frame(frame, state, control)
      data = frame.lines.filter_map { |line| line.delete_prefix("data:").sub(/\A /, "").chomp if line.start_with?("data:") }.join("\n")
      return if data.empty?
      raise Error, "#{label}: data after stream completion" if state[:done]
      if data == "[DONE]"
        state[:done] = true
        return
      end
      event = JSON.parse(data.force_encoding(Encoding::UTF_8))
      raise Error, "#{label}: provider stream error" if event["error"]
      log_usage(event["usage"])
      Array(event["choices"]).each { |choice| consume_choice(choice, state, control) }
    end

    def consume_choice(choice, state, control)
      delta = choice.fetch("delta", {})
      if choice.fetch("index", 0) != 0 || delta["tool_calls"] || delta["function_call"]
        raise Error, "#{label}: unexpected tool call or alternative in read-only stream"
      end
      reason = choice["finish_reason"]
      raise Error, "#{label}: incomplete stream (#{reason})" if reason && reason != "stop"
      part = delta["content"]
      unless part.nil? || part == ""
        raise Error, "#{label}: invalid text delta" unless part.is_a?(String) && !state[:finished]
        state[:text] << part
        raise Error, "#{label}: reply exceeds stream limit; no final verdict" if state[:text].bytesize > 1_048_576
        raise Error, "#{label}: stream cancelled; provider-side cancellation unverified" unless control.publish(part)
      end
      state[:finished] = true if reason == "stop"
    end

    # A local daemon serves a 4,096 token window by default and refuses a longer
    # prompt with a 400 whose own words name the cause. Reading one known phrase
    # lets the refusal name the remedy without putting the body in the message.
    def overflow_hint(bytes)
      return "" unless self.class.loopback?(@base) && bytes.include?(CONTEXT_OVERFLOW)

      "; the prompt exceeds the daemon context: start ollama with OLLAMA_CONTEXT_LENGTH=16384"
    end

    def post(url, body, headers)
      uri = URI(url)
      attempt = 0
      max_retries = free_gateway? ? FREE_GATEWAY_RETRIES : RETRIES
      loop do
        if self.class.circuit_open?(label)
          raise Error, "#{label}: circuit open for #{self.class.circuit_remaining(label)}s; skipping"
        end

        response = post_once(uri, body, headers)
        if response.is_a?(Net::HTTPSuccess)
          self.class.circuit_success(label)
          return JSON.parse(response.body)
        end

        attempt += 1
        decision = RetryPolicy.decide(attempt: attempt, message: "HTTP #{response.code}", max_attempts: max_retries)
        unless decision.retry?
          self.class.circuit_failure(label) if decision.reason == "exhausted"
          raise Error, http_failure(response)
        end

        self.class.retry_wait(retry_delay(response, attempt))
      end
    end

    def post_once(uri, body, headers)
      local = self.class.loopback?(@base)
      proxy = local ? nil : :ENV
      # Local CPU inference can legitimately remain silent during prefill.
      # The elapsed request deadline still bounds every retry and response.
      inactivity = local ? @timeout : [300, @timeout].min
      Net::HTTP.start(uri.host, uri.port, proxy, use_ssl: uri.scheme == "https",
                      open_timeout: 15, read_timeout: inactivity) do |http|
        http.post(uri.path, JSON.generate(body), headers.merge("Content-Type" => "application/json"))
      end
    end

    def http_failure(response)
      bytes = response.body.to_s
      "#{label} HTTP #{response.code}; body withheld for privacy (#{bytes.bytesize} bytes, sha256 #{Digest::SHA256.hexdigest(bytes)})#{overflow_hint(bytes)}"
    end

    # A provider-declared Retry-After wins inside a bounded cap; otherwise
    # the shared retry policy owns the backoff.
    def retry_delay(response, attempt)
      seconds = retry_after_seconds(response["Retry-After"].to_s.strip)
      return [seconds, RETRY_AFTER_CAP_S].min if seconds

      RetryPolicy.delay(attempt, base: 1.0, cap: 16.0, jitter: 0.5)
    end

    def retry_after_seconds(header)
      return header.to_f if header.match?(/\A\d+(?:\.\d+)?\z/)
      return nil unless header.match?(/\A[A-Z][a-z]{2},/)

      seconds = Time.httpdate(header) - Time.now
      seconds.positive? ? seconds : nil
    rescue ArgumentError
      nil
    end

    def free_gateway?
      %w[oxllm freellmapi kilo].include?(name)
    end
  end
end
