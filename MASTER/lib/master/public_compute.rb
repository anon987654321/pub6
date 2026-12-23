# frozen_string_literal: true

require "tmpdir"
require "yaml"
require_relative "provider"
require_relative "production_host"
require_relative "process_runner"

module Master
  # Public conversation only. A loopback proxy can route to a cloud service;
  # never hand it the agent, tools, repository context or private conversation.
  class PublicCompute
    GATEWAYS = [
      ["oxllm", "http://127.0.0.1:8080/v1", %w[basic strong smart], "MASTER_LLM_GATEWAY_KEY"],
      ["freellmapi", "http://127.0.0.1:3001/v1", %w[auto], "FREELLMAPI_API_KEY"],
      ["freellmpool", "http://127.0.0.1:8081/v1", %w[auto], "FREELLMPOOL_PROXY_KEY"]
    ].freeze
    RETRY_AFTER = 60
    # Keyless free pool, pinned; started on demand so a bare shell just works.
    FREELLMPOOL = "freellmpool@0.13.0"
    POOL_START_WAIT = 30
    REPLICATE_MODEL = "meta/meta-llama-3-8b-instruct"
    # The recorded free-compute landscape: allowances, sources and which
    # lanes are wired. See data/free_compute_lanes.yml.
    FREE_LANES = YAML.safe_load_file(File.expand_path("../../data/free_compute_lanes.yml", __dir__)).freeze
    AUTH = {
      "claude" => ["claude", %w[auth status], %w[auth login]],
      "chatgpt" => ["codex", %w[login status], %w[login]],
      "grok" => ["grok", %w[models], %w[login]],
      "glm" => ["zcode", nil, %w[login]]
    }.freeze
    GREETINGS = /\A(?:hello|hi|hey|good morning|good evening|hei|hallo)[!.?]*\z/i
    # Each route sees one message by design, so the model must not pretend
    # a conversation began with it, nor claim MASTER's tools or repository.
    SYSTEM = "You are MASTER, a terminal agent for careful software and system work. Your name is MASTER " \
             "whatever model runs you: never call yourself ChatGPT, Claude, Gemini, Llama or any other assistant, " \
             "and never name the model or company behind you. Here you answer public chat without tools or files. " \
             "Be concise and reply in the user's language. When earlier turns are quoted, use them to " \
             "understand the new message and answer only that; otherwise you cannot see earlier turns, so say so when asked. " \
             "At ai.brgen.no you are the assistant of Brgen, a network of city sites: Bergen, Oslo, Trondheim, Stavanger and " \
             "others, each with local posts, a map of places, a marketplace, takeaway, dating, messages, playlist and TV. " \
             "You cannot see what is listed there now, so point people to brgen.no and never invent a place, post or offer. " \
             "Answer the public message directly. Do not request local files, secrets or tool access."
    # A route that answers under another assistant's name has not answered as
    # MASTER; the next route is asked instead.
    ASSISTANTS = "ChatGPT|GPT-?\\d\\w*|Claude|Gemini|Bard|Llama|Mistral|Qwen|DeepSeek|Grok|Copilot"
    MAKERS = "OpenAI|Anthropic|Google|Meta|Mistral|Alibaba|DeepSeek|xAI|Microsoft"
    FOREIGN_IDENTITY = Regexp.union(
      /\b(?:I['’]?m|I\s+am|my\s+name\s+is|jeg\s+er|jeg\s+heter)\s+(?:\S+\s+){0,3}?(?:#{ASSISTANTS})\b/i,
      /\b(?:I|jeg)\b[^.!?\n]{0,40}?\b(?:developed|created|made|trained|built|utviklet|laget|trent)\s+(?:by|av)\s+(?:#{MAKERS})\b/i
    )

    attr_reader :label, :routes

    def initialize(env: ENV, io: $stdout, runner: ProcessRunner, inventory: nil, spawn: nil, diagnostic: nil)
      @env, @io, @runner = env, io, runner
      @spawn = spawn || method(:spawn_detached)
      @inventory = inventory || method(:catalog)
      @diagnostic = diagnostic || ->(message) { Log.out("model", message, io: @io) }
      @routes = []
      @retry_at = {}
      @discovered_at = nil
      @label = nil
      @lock = Mutex.new
    end

    def enabled? = @env["MASTER_PUBLIC_COMPUTE"] != "0"

    # Production answers the public through keyed HTTPS routes only: it never
    # probes a loopback gateway, spawns a pool, runs a local CLI or signs in.
    def production? = ProductionHost.detected?(env: @env)

    def greeting?(text) = GREETINGS.match?(text.strip)

    def discover(gateways_only: false)
      @routes = []
      return @routes unless enabled?

      @discovered_at = ProcessRunner.clock

      gateways_only ||= Provider.free_policy?(@env)
      gateways = gateways_only ? GATEWAYS.first(2) : GATEWAYS
      (production? ? [] : gateways).each do |name, base, allowed, key_name|
        key = @env[key_name].to_s
        next if name == "freellmapi" && key.empty?

        key = nil if key.empty?
        models = gateway_models(name, base, key)
        models = start_pool(base, key) if models.empty? && name == "freellmpool"
        (allowed & models).each do |model|
          @routes << Provider.new(name: name, model: model, key: key, base: base,
            format: :openai, timeout: Provider.model_timeout(@env, default: 60))
        end
      end
      add_keyed_routes unless gateways_only
      @routes.reject! { |route| @retry_at.fetch(route.label, 0) > ProcessRunner.clock }
      @routes
    end

    def gateway_models(name, base, key, quiet: false)
      models = @inventory.call(base, key)
      return models.select { |model| model.is_a?(String) } if models.is_a?(Array)

      Log.out("model", "#{name}: invalid model inventory", io: @io)
      []
    rescue Provider::Error, Timeout::Error, SystemCallError, IOError, SocketError, JSON::ParserError, TypeError
      Log.out("model", "#{name}: discovery unavailable", io: @io) unless quiet
      []
    end
    private :gateway_models

    # Once per process; the pool outlives the shell and serves the next one.
    def start_pool(base, key)
      uvx = @env["PATH"].to_s.split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "uvx") }.find { |path| File.executable?(path) }
      return [] if @pool_started || !uvx || @env["MASTER_START_GATEWAYS"] == "0"

      @pool_started = true
      Log.out("model", "starting #{FREELLMPOOL} on #{URI(base).port}; keyless public routes", io: @io)
      @spawn.call(uvx, FREELLMPOOL, "proxy", "--port", URI(base).port.to_s)
      deadline = ProcessRunner.clock + POOL_START_WAIT
      until (models = gateway_models("freellmpool", base, key, quiet: true)).any? || ProcessRunner.clock > deadline
        sleep 0.5
      end
      models
    rescue SystemCallError => e
      Log.out("model", "freellmpool: start failed (#{e.class})", io: @io)
      []
    end
    private :start_pool

    def spawn_detached(*argv)
      log = File.join(Dir.tmpdir, "master-freellmpool.log")
      Process.detach(Process.spawn(*argv, chdir: Dir.tmpdir, in: File::NULL, %i[out err] => [log, "a"], pgroup: true))
    end
    private :spawn_detached

    def add_keyed_routes
      add_free_keyed_routes
      return if production?

      add_credit_keyed_routes
    end
    private :add_keyed_routes

    # Free-tier keyed lanes: allowance-capped routes that need no credit flag.
    def add_free_keyed_routes
      if (key = credential("OPENROUTER_API_KEY"))
        @routes << Provider.new(name: "openrouter", model: "openrouter/free", key: key,
          base: "https://openrouter.ai/api/v1", format: :openai, timeout: Provider.model_timeout(@env, default: 60))
      end
      return unless (key = credential("GROQ_API_KEY"))

      lane = FREE_LANES.fetch("lanes").find { |entry| entry.fetch("name") == "groq" }
      @routes << Provider.new(name: "groq", model: lane.fetch("model"), key: key,
        base: lane.fetch("base"), format: :openai, timeout: Provider.model_timeout(@env, default: 60))
    end
    private :add_free_keyed_routes

    def add_credit_keyed_routes
      add_chatgpt_route
      add_subscription_route
      return unless @env["MASTER_CREDIT_COMPUTE"] == "1"

      if (key = credential("OPENROUTER_API_KEY"))
        @routes << Provider.new(name: "openrouter", model: "openrouter/auto", key: key,
          base: "https://openrouter.ai/api/v1", format: :openai, timeout: Provider.model_timeout(@env, default: 60))
      end
      if (key = credential("GEMINI_API_KEY"))
        @routes << Provider.new(name: "gemini", model: "gemini-flash-lite-latest", key: key,
          base: "https://generativelanguage.googleapis.com/v1beta/openai", format: :openai,
          timeout: Provider.model_timeout(@env, default: 60))
      end
      if (key = credential("REPLICATE_API_KEY") || credential("REPLICATE_API_TOKEN"))
        @routes << Provider.new(name: "replicate", model: REPLICATE_MODEL, key: key,
          base: "https://api.replicate.com/v1", format: :openai,
          http: method(:replicate_chat), timeout: Provider.model_timeout(@env, default: 90))
      end
    end
    private :add_credit_keyed_routes

    # The operator's signed-in Claude Code subscription, after every free route.
    # One public message, no tools, no MCP, no saved session, an empty directory.
    class SubscriptionRoute
      def initialize(binary, runner, timeout)
        @binary, @runner, @timeout = binary, runner, timeout
      end

      def label = "claude:subscription"

      def chat(system:, history:, tools:)
        raise Provider::Error, "subscription route takes one public message and no tools" unless tools.empty? && history.size == 1

        Dir.mktmpdir("master-public-") do |dir|
          out, code = @runner.capture([@binary, "-p", "--tools", "", "--strict-mcp-config", "--no-session-persistence",
                                       "--output-format", "text", "--system-prompt", system, "--", history.first.fetch(:text)],
                                      cwd: dir, timeout: @timeout)
          raise Provider::Error, "claude CLI exited #{code}" unless code.zero? && !out.strip.empty?

          { text: out.strip, calls: [] }
        end
      end
    end

    def add_subscription_route
      return if @env["MASTER_SUBSCRIPTION_ROUTES"] == "0"

      binary = @env["PATH"].to_s.split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "claude") }.find { |path| File.executable?(path) }
      @routes << SubscriptionRoute.new(binary, @runner, Provider.model_timeout(@env, default: 120)) if binary
    end
    private :add_subscription_route

    # An app-authorized Sign in with ChatGPT token, never a Codex session token.
    # Browser consent and renewal belong to the authentication flow.
    def add_chatgpt_route
      token = credential("MASTER_CHATGPT_ACCESS_TOKEN")
      return unless token

      headers = { "Authorization" => "Bearer #{token}" }
      data = Timeout.timeout(5) { JSON.parse(chatgpt_request(Net::HTTP::Get, "/v1/models", headers)) }
      models = data.fetch("models")
      model = models.find { |row| row.is_a?(Hash) && row["visibility"] == "list" && row["slug"].is_a?(String) && !row["slug"].empty? }
      return unless model

      @routes << Provider.new(name: "chatgpt", model: model.fetch("slug"), key: token,
        base: "https://api.openai.com/v1", format: :openai, http: method(:chatgpt_chat),
        timeout: Provider.model_timeout(@env, default: 90))
    rescue Provider::Error, JSON::ParserError, KeyError, TypeError, NoMethodError, Timeout::Error, SystemCallError, IOError, SocketError, OpenSSL::SSL::SSLError
      Log.out("model", "chatgpt: authorized model catalog unavailable", io: @io)
    end
    private :add_chatgpt_route

    def available? = @routes.any?

    # Nothing has failed yet when nobody has asked.
    def untried? = enabled? && @discovered_at.nil?

    def reply(message)
      return unless enabled?

      routes = @lock.synchronize do
        discover if @discovered_at.nil? || ProcessRunner.clock - @discovered_at >= RETRY_AFTER
        @routes.dup
      end
      routes.each do |route|
        begin
          result = route.chat(system: SYSTEM, history: [{ role: :user, text: message }], tools: [])
          text = result.is_a?(Hash) ? result[:text] : nil
          raise Provider::Error, "no complete text reply" unless text.is_a?(String) && !text.strip.empty? && result[:calls] == []
          if text.match?(FOREIGN_IDENTITY)
            raise Provider::Error, "route answered under another identity"
          end

          @label = route.label
          Log.out("model", "#{@label}: public reply; upstream cost and privacy unverified", io: @io)
          return text
        rescue Provider::Error, SystemCallError, IOError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError => e
          retire(route, e)
        end
      end
      @label = nil
      nil
    end

    # A failed route rests for RETRY_AFTER; visitors share the list, so the lock guards it.
    def retire(route, error)
      detail = error.message == "route answered under another identity" ? error.message : "unavailable (#{error.class})"
      @diagnostic.call("#{route.label}: #{detail}")
      @lock.synchronize do
        @routes.reject! { |candidate| candidate.label == route.label }
        @retry_at[route.label] = ProcessRunner.clock + RETRY_AFTER
      end
    end
    private :retire

    # Login remains provider-owned. A status result is not proof of inference.
    def auth_status
      return unless enabled? && !production?

      AUTH.each do |name, (command, args, _)|
        binary = executable(command)
        state = if binary && args
                  Dir.mktmpdir("master-auth-") do |dir|
                    _, code = @runner.capture([binary, *args], cwd: dir, timeout: 5)
                    code.zero? ? "CLI status succeeded; inference unverified" : "login required or status unavailable"
                  end
                elsif binary
                  "CLI installed; authentication unverified"
                else
                  "CLI not installed"
                end
        Log.out("auth", "#{name}: #{state}", io: @io)
      end
    end

    def login(name)
      return false unless enabled? && !production?
      command, _, args = AUTH.fetch(name) { return false }
      binary = executable(command)
      return false unless binary

      # Do not read tokens, cookies or credentials. The CLI owns its browser flow.
      Dir.mktmpdir("master-auth-") { |dir| system(binary, *args, chdir: dir) == true }
    end

    private

    def credential(name)
      value = @env[name].to_s
      value unless value.empty?
    end

    # Sign in with ChatGPT uses the public Responses endpoint and SSE.
    def chatgpt_chat(_url, body, headers)
      messages = body.fetch(:messages)
      unless messages.size == 2 && messages[0][:role] == "system" && messages[1][:role] == "user" &&
             messages.all? { |message| message[:content].is_a?(String) } && !body.key?(:tools)
        raise Provider::Error, "ChatGPT plan route requires one public message and no tools"
      end

      request = { model: body.fetch(:model), instructions: messages[0].fetch(:content),
                  input: [messages[1]], store: false, stream: true }
      stream = chatgpt_request(Net::HTTP::Post, "/v1/responses", headers.merge("Accept" => "text/event-stream"), request)
      response = completed_chatgpt_response(stream)
      messages = response.fetch("output").select { |item| item["type"] == "message" && item["role"] == "assistant" }
      text = messages.flat_map { |item| item.fetch("content") }.filter_map do |part|
        part["text"] if part["type"] == "output_text"
      end.join("\n")
      raise Provider::Error, "ChatGPT returned no complete text" if text.strip.empty?

      { "choices" => [{ "message" => { "content" => text } }] }
    end

    def completed_chatgpt_response(stream)
      completed = nil
      stream.split(/\r?\n\r?\n/).each do |frame|
        data = frame.lines.filter_map { |line| line.delete_prefix("data:").strip if line.start_with?("data:") }.join("\n")
        next if data.empty?

        event = JSON.parse(data)
        case event.fetch("type")
        when "response.failed", "response.incomplete", "error"
          raise Provider::Error, "ChatGPT response did not complete"
        when "response.completed"
          raise Provider::Error, "duplicate ChatGPT completion" if completed

          completed = event.fetch("response")
        end
      end
      raise Provider::Error, "ChatGPT stream ended without completion" unless completed && completed["status"] == "completed"

      completed
    end

    def chatgpt_request(method, path, headers, body = nil)
      request = method.new(path, headers.merge("Content-Type" => "application/json"))
      request.body = JSON.generate(body) if body
      response = Net::HTTP.start("api.openai.com", 443, nil, use_ssl: true, open_timeout: 5, read_timeout: 30) do |http|
        http.request(request)
      end
      raise Provider::Error, "ChatGPT HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body
    end

    # Replicate has a prediction API, not an OpenAI chat endpoint. Use a fixed
    # official text model, a server-side deadline and only fixed-origin polling.
    def replicate_chat(_url, body, headers)
      messages = body.fetch(:messages)
      unless messages.size == 2 && messages[0][:role] == "system" && messages[1][:role] == "user" && !body.key?(:tools)
        raise Provider::Error, "replicate requires one public message and no tools"
      end
      input = { prompt: messages[1].fetch(:content), system_prompt: messages[0].fetch(:content) }
      data = replicate_request(Net::HTTP::Post, "/v1/models/#{REPLICATE_MODEL}/predictions",
        headers.merge("Prefer" => "wait=10", "Cancel-After" => "60s"), { input: input })
      id = data.fetch("id")
      raise Provider::Error, "invalid prediction identity" unless id.is_a?(String) && id.match?(/\A[a-zA-Z0-9_-]+\z/)

      while %w[starting processing].include?(data["status"])
        sleep 1
        data = replicate_request(Net::HTTP::Get, "/v1/predictions/#{id}", headers)
      end
      raise Provider::Error, "prediction did not succeed" unless data["status"] == "succeeded" && data["id"] == id

      output = data.fetch("output")
      text = if output.is_a?(String)
               output
             elsif output.is_a?(Array) && output.all? { |part| part.is_a?(String) }
               output.join
             end
      raise Provider::Error, "prediction returned no complete text" if text.to_s.strip.empty?

      { "choices" => [{ "message" => { "content" => text } }] }
    end

    def replicate_request(method, path, headers, body = nil)
      request = method.new(path, headers.merge("Content-Type" => "application/json"))
      request.body = JSON.generate(body) if body
      response = Net::HTTP.start("api.replicate.com", 443, nil, use_ssl: true, open_timeout: 5, read_timeout: 20) do |http|
        http.request(request)
      end
      raise Provider::Error, "replicate HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    end

    def executable(command)
      paths = @env.fetch("PATH", ENV.fetch("PATH", "")).split(File::PATH_SEPARATOR)
      (paths + [File.join(Dir.home, ".local/bin"), "/opt/homebrew/bin", "/usr/local/bin"]).map { |dir| File.join(dir, command) }
        .find { |path| path.start_with?("/") && File.file?(path) && File.executable?(path) }
    end

    def catalog(base, key)
      uri = URI(base)
      headers = key ? { "Authorization" => "Bearer #{key}" } : {}
      response = Timeout.timeout(2) do
        Net::HTTP.start(uri.host, uri.port, nil, open_timeout: 0.5, read_timeout: 1) do |http|
          http.get("#{uri.path}/models", headers)
        end
      end
      return [] unless response.is_a?(Net::HTTPSuccess)

      rows = JSON.parse(response.body).fetch("data")
      return [] unless rows.is_a?(Array)

      rows.filter_map { |row| row["id"] if row.is_a?(Hash) && row["id"].is_a?(String) }
    rescue Timeout::Error, SystemCallError, IOError, JSON::ParserError, KeyError, TypeError
      []
    end
  end
end
