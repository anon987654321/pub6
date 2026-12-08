# frozen_string_literal: true

require "tmpdir"
require_relative "provider"
require_relative "production_host"
require_relative "process_runner"

module Master
  # Public conversation only. A loopback proxy can route to a cloud service;
  # never hand it the agent, tools, repository context or private conversation.
  class PublicCompute
    GATEWAYS = [
      ["oxllm", "http://127.0.0.1:8080/v1", %w[basic strong smart], "MASTER_LLM_GATEWAY_KEY"],
      ["freellmpool", "http://127.0.0.1:8081/v1", %w[auto], "FREELLMPOOL_PROXY_KEY"]
    ].freeze
    AUTH = {
      "claude" => ["claude", %w[auth status], %w[auth login]],
      "chatgpt" => ["codex", %w[login status], %w[login]]
    }.freeze
    GREETINGS = /\A(?:hello|hi|hey|good morning|good evening|hei|hallo)[!.?]*\z/i
    SYSTEM = "You are a concise conversational assistant. Answer the public message directly. Do not request local files, secrets or tool access."

    attr_reader :label

    def initialize(env: ENV, io: $stdout, runner: ProcessRunner, inventory: nil)
      @env, @io, @runner = env, io, runner
      @inventory = inventory || method(:catalog)
      @routes = []
      @label = nil
    end

    def enabled?
      @env["MASTER_PUBLIC_COMPUTE"] != "0" && !ProductionHost.detected?(env: @env)
    end

    def greeting?(text) = GREETINGS.match?(text.strip)

    def discover
      @routes = []
      return @routes unless enabled?

      GATEWAYS.each do |name, base, allowed, key_name|
        key = @env[key_name].to_s
        key = nil if key.empty?
        models = @inventory.call(base, key)
        (allowed & models).each do |model|
          @routes << Provider.new(name: name, model: model, key: key, base: base,
            format: :openai, timeout: Provider.model_timeout(@env, default: 60))
        end
      end
      @routes
    end

    def available? = @routes.any?

    def reply(message)
      return unless enabled?

      discover if @routes.empty?
      @routes.dup.each do |route|
        begin
          result = route.chat(system: SYSTEM, history: [{ role: :user, text: message }], tools: [])
          text = result.fetch(:text).to_s
          raise Provider::Error, "no complete text reply" if text.strip.empty? || !result.fetch(:calls).empty?

          @label = route.label
          @routes.delete(route)
          @routes.unshift(route)
          Log.out("model", "#{@label}: public reply; upstream cost and privacy unverified", io: @io)
          return text
        rescue Provider::Error => e
          Log.out("model", "#{route.label}: unavailable (#{e.class})", io: @io)
          @routes.delete(route)
        end
      end
      @label = nil
      nil
    end

    # Login remains provider-owned. A status result is not proof of inference.
    def auth_status
      return unless enabled?

      AUTH.each do |name, (command, args, _)|
        binary = executable(command)
        state = if binary
                  Dir.mktmpdir("master-auth-") do |dir|
                    _, code = @runner.capture([binary, *args], cwd: dir, timeout: 5)
                    code.zero? ? "signed in; inference unverified" : "login required or status unavailable"
                  end
                else
                  "CLI not installed"
                end
        Log.out("auth", "#{name}: #{state}", io: @io)
      end
    end

    def login(name)
      return false unless enabled?
      command, _, args = AUTH.fetch(name) { return false }
      binary = executable(command)
      return false unless binary

      # Do not read tokens, cookies or credentials. The CLI owns its browser flow.
      Dir.mktmpdir("master-auth-") { |dir| system(binary, *args, chdir: dir) == true }
    end

    private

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
