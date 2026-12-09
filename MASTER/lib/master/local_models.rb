# frozen_string_literal: true

require "timeout"

module Master
  # Preparation is admitted by the CLI or explicit model setup. Conversation
  # never pulls weights. Only library names go to the local daemon; no prompts.
  class LocalModels
    def initialize(env: ENV, io: $stdout, inventory: Provider.method(:ollama_models), pull: nil)
      @env, @io, @inventory = env, io, inventory
      @pull = pull || method(:pull_model)
    end

    def prepare
      return result("REFUSED", "model preparation is prohibited on production") if ProductionHost.detected?(env: @env)

      rows = @inventory.call
      installed = Provider.installed_local_models(rows)
      names = requested_models(installed)
      return result("REFUSED", "configure local model names before preparation") if names.empty?

      existing = rows.filter_map { |row| Provider.canonical_ollama_name(row["name"]) if row.is_a?(Hash) && row["name"].is_a?(String) }
      refused = (names & existing) - installed
      return result("REFUSED", "not local: #{refused.join(', ')}") unless refused.empty?

      names.each do |name|
        next if installed.include?(name)

        Log.out("model", "pulling #{name}", io: @io)
        bounded_pull(name)
        installed = Provider.installed_local_models(@inventory.call)
        raise Provider::Error, "#{name}: download did not establish local installation" unless installed.include?(name)
      end
      result("PASS", "configured local model files present: #{names.join(', ')}; inference not verified")
    rescue Provider::Error, ArgumentError, SystemCallError, IOError, Net::OpenTimeout, Net::ReadTimeout, JSON::ParserError => e
      result("INCONCLUSIVE", "model preparation: #{e.message}")
    rescue Interrupt
      result("INCONCLUSIVE", "model preparation interrupted; installed models retained")
    end

    # Validate the requested names before starting or installing a daemon.
    def configured_names = requested_models([])

    private

    def requested_models(installed)
      lead = @env["MASTER_MODEL"].to_s.strip
      specs = [lead, @env["MASTER_VISION_MODEL"].to_s.strip].reject(&:empty?)
      specs.concat(Provider.council_specs(@env) || [])
      names = specs.map { |spec| library_name(spec) }
      preferences = @env["MASTER_LOCAL_MODELS"].to_s.split(",").map(&:strip).reject(&:empty?)
      if lead.empty? && !preferences.empty?
        preferred = preferences.map { |name| library_name("ollama:#{name}") }
        names << (preferred.find { |name| installed.include?(name) } || preferred.first)
      end
      names.uniq
    end

    def library_name(spec)
      name = spec.delete_prefix("ollama:")
      unless spec.start_with?("ollama:") && name.match?(/\A[a-zA-Z0-9][a-zA-Z0-9._-]*(?::[a-zA-Z0-9][a-zA-Z0-9._-]*)?\z/) &&
             !Provider.cloud_model?(name)
        raise Provider::Error, "preparation requires an explicit local Ollama library model: #{spec}"
      end

      Provider.canonical_ollama_name(name)
    end

    # Socket inactivity limits do not bound a continuously trickling download.
    def bounded_pull(name)
      seconds = Float(@env.fetch("MASTER_MODEL_PULL_TIMEOUT", "3600"), exception: false)
      unless seconds && seconds.finite? && seconds.positive?
        raise ArgumentError, "MASTER_MODEL_PULL_TIMEOUT must be positive and finite"
      end

      Timeout.timeout(seconds) { @pull.call(name) }
    rescue Timeout::Error
      raise Provider::Error, "#{name}: pull timed out after #{seconds}s; daemon-side cancellation unverified"
    end

    def pull_model(name)
      request = Net::HTTP::Post.new("/api/pull", "Content-Type" => "application/json")
      request.body = JSON.generate(model: name, stream: true)
      Net::HTTP.start("127.0.0.1", 11434, nil, open_timeout: 2, read_timeout: 120) do |http|
        http.request(request) do |response|
          raise Provider::Error, "local Ollama pull returned HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

          consume_progress(response)
        end
      end
    end

    def consume_progress(response)
      pending = +""
      status = nil
      response.read_body do |chunk|
        pending << chunk
        while (newline = pending.index("\n"))
          data = JSON.parse(pending.slice!(0, newline + 1))
          status = report_progress(data, status)
        end
      end
      status = report_progress(JSON.parse(pending), status) unless pending.strip.empty?
      raise Provider::Error, "pull ended without success" unless status == "success"
    end

    def report_progress(data, previous)
      raise Provider::Error, "invalid pull response" unless data.is_a?(Hash)
      raise Provider::Error, "local Ollama reported a download error" if data.key?("error")

      status = data.fetch("status", nil)
      raise Provider::Error, "invalid pull status" unless status.is_a?(String) && !status.empty?

      Log.out("model", status, io: @io) if status != previous
      status
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
