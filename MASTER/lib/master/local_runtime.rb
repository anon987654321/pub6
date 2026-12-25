# frozen_string_literal: true

require "timeout"

require_relative "production_host"
require "rbconfig"

module Master
  # Provision on explicit preparation, keyless interactive boot or opted-in repair.
  # Small profiles are estimates, not evidence of usable context or vision.
  class LocalRuntime
    GIB = 1024**3
    PROFILE = {
      "qwen3.5:2b" => 3_100_000_000,
      "qwen3-vl:2b" => 1_900_000_000,
      "gemma3:4b" => 3_400_000_000
    }.freeze
    SMALL = { "qwen3.5:0.8b" => 1_300_000_000 }.freeze
    CONFIG_KEYS = %w[MASTER_MODEL MASTER_LOCAL_MODELS MASTER_VISION_MODEL MASTER_COUNCIL_MODELS].freeze

    def initialize(env: ENV, io: $stdout, memory: nil, disk: nil, ready: nil, executable: nil, install: nil, lease: nil)
      @env, @io, @lease = env, io, lease
      @memory = memory || method(:memory_bytes)
      @disk = disk || method(:disk_bytes)
      @ready = ready || method(:daemon_ready?)
      @executable = executable || method(:find_executable)
      @install = install || method(:install_runtime)
    end

    def plan
      return result("REFUSED", "model provisioning is prohibited on production") if ProductionHost.detected?(env: @env)

      config = automatic_configuration
      config.each { |key, value| Log.out("model", "#{key}=#{value}", io: @io) }
      result("PASS", "advisory model plan; no downloads or inference")
    rescue ArgumentError, SystemCallError, Provider::Error => e
      result("INCONCLUSIVE", e.message)
    end

    def prepare(auto:, propagate_consumer_errors: false, lead_only: false, allow_partial: false)
      consumer_started = false
      return result("REFUSED", "model provisioning is prohibited on production") if ProductionHost.detected?(env: @env)

      configured = @env.to_h
      automatic = CONFIG_KEYS.none? { |key| !configured[key].to_s.strip.empty? }
      return result("REFUSED", "configure local models or use models prepare --auto") if automatic && !auto
      return result("REFUSED", "run model preparation as an unprivileged user") if Process.euid.zero?

      automatic ? memory_profile : LocalModels.new(env: configured, io: @io).configured_names
      with_service(auto: auto) do
        prepared, configured = prepare_weights(configured, automatic: automatic,
                                               lead_only: lead_only, allow_partial: allow_partial)
        return prepared unless prepared.status == "PASS"

        consumer_started = true
        yield configured, prepared
      end
    rescue ArgumentError, SystemCallError, IOError, Provider::Error => e
      raise if consumer_started && propagate_consumer_errors

      result("INCONCLUSIVE", "model provisioning: #{e.message}")
    rescue Interrupt
      raise if consumer_started && propagate_consumer_errors

      result("INCONCLUSIVE", "model provisioning interrupted")
    end

    # Restart a daemon that died under a running repair. True only when it was
    # down and answers again; a live daemon with a slow model is not repaired
    # by a restart. The caller releases the restarted process.
    def revive
      return false if @ready.call

      binary = @executable.call("ollama")
      return false unless binary

      release
      @revived_pid = start_daemon(binary)
      @revived = Process.detach(@revived_pid)
      await_daemon(@revived)
      true
    rescue ArgumentError, SystemCallError => error
      Log.out("model", "local model server did not restart: #{error.message}", io: @io)
      release
      false
    end

    def release
      stop_daemon(@revived, @revived_pid) if @revived
      @revived = @revived_pid = nil
    end

    private

    # Method under the review threshold; behavior unchanged; evidence: test_local_runtime.
    def prepare_weights(configured, automatic:, lead_only:, allow_partial:)
      # Query the running daemon before estimating missing weights; a stopped
      # daemon cannot tell us which weights are already present on disk.
      configured = configured.merge(automatic_configuration(lead_only: lead_only, allow_partial: allow_partial)) if automatic
      prepared = LocalModels.new(env: configured, io: @io).prepare
      if automatic && allow_partial && prepared.status == "INCONCLUSIVE" &&
         !prepared.reason.include?("interrupted")
        recovered = installed_lead_configuration(configured)
        if recovered
          Log.out("model", "provisioning incomplete: #{prepared.reason}; retrying with installed lead only", io: @io)
          configured = recovered
          prepared = LocalModels.new(env: configured, io: @io).prepare
        end
      end
      [prepared, configured]
    end

    # A failed optional download must not strand an already installed lead.
    # Never recover an explicit profile, refusal or operator interruption.
    def installed_lead_configuration(configured)
      installed = Provider.installed_local_models
      preferred = configured.fetch("MASTER_MODEL").delete_prefix("ollama:")
      candidates = [preferred, *PROFILE.keys, *SMALL.keys, *installed.sort].uniq
      lead = candidates.find do |name|
        installed.include?(Provider.canonical_ollama_name(name)) &&
          name.match?(/\A[a-zA-Z0-9][a-zA-Z0-9._-]*:[a-zA-Z0-9][a-zA-Z0-9._-]*\z/)
      end
      return unless lead

      configured.reject { |key, _| %w[MASTER_VISION_MODEL MASTER_COUNCIL_MODELS].include?(key) }
                .merge("MASTER_MODEL" => "ollama:#{lead}")
    end

    def memory_profile
      ram = @memory.call
      raise ArgumentError, "physical RAM unavailable or below 4 GiB; configure models explicitly" unless ram && ram >= 4 * GIB

      [ram, ram >= 8 * GIB ? PROFILE : SMALL]
    end

    def automatic_configuration(lead_only: false, allow_partial: false)
      ram, profile = memory_profile
      installed = Provider.installed_local_models
      if lead_only
        lead = profile.keys.find { |name| installed.include?(name) } || installed.sort.first || profile.keys.first
        profile = { lead => profile.fetch(lead, 0) }
      end
      missing = profile.reject { |name, _| installed.include?(name) }
      required = missing.values.sum
      free = @disk.call if required.positive?
      if required.positive? && (!free || free < required + 2 * GIB)
        required, lead = shrink_profile_to_fit(profile, installed: installed, required: required, free: free,
                                               allow_partial: allow_partial)
        profile = { lead => required }
        Log.out("model", "capacity recovery: lead only; independent council and vision must be discovered separately", io: @io)
      end
      names = profile.keys.map { |name| "ollama:#{name}" }
      Log.out("model", "RAM #{ram} bytes; missing weights estimated #{required} bytes; context fit unproved", io: @io)
      config = { "MASTER_MODEL" => names.first }
      if names.size == 3
        config["MASTER_VISION_MODEL"] = names[1]
        config["MASTER_COUNCIL_MODELS"] = names.join(",")
      end
      config
    end

    # Method under the review threshold; behavior unchanged; evidence: test_local_runtime.
    def shrink_profile_to_fit(profile, installed:, required:, free:, allow_partial:)
      unless allow_partial
        raise ArgumentError, "insufficient or unknown model-store disk space (estimated #{required} bytes plus 2 GiB reserve)"
      end

      # Prefer an installed lead, then a smaller library model that fits.
      # Never evict weights, lower the reserve, or pretend a council exists.
      candidates = (profile.keys + installed.sort + SMALL.keys).uniq
      candidates.select! { |name| name.match?(/\A[a-zA-Z0-9][a-zA-Z0-9._-]*:[a-zA-Z0-9][a-zA-Z0-9._-]*\z/) }
      lead = candidates.find { |name| installed.include?(name) }
      lead ||= candidates.find do |name|
        estimate = profile[name] || SMALL[name]
        estimate && free && free >= estimate + 2 * GIB
      end
      raise ArgumentError, "insufficient or unknown disk space for an admitted lead; preserve all weights and 2 GiB reserve" unless lead

      [installed.include?(lead) ? 0 : (profile[lead] || SMALL.fetch(lead)), lead]
    end

    def memory_bytes
      if RbConfig::CONFIG["host_os"].include?("darwin")
        Integer(Open3.capture2("/usr/sbin/sysctl", "-n", "hw.memsize").first.strip)
      elsif File.file?("/proc/meminfo")
        total = Integer(File.read("/proc/meminfo")[/^MemTotal:\s+(\d+) kB/, 1]) * 1024
        limit = "/sys/fs/cgroup/memory.max"
        value = File.read(limit).strip if File.file?(limit)
        value&.match?(/\A\d+\z/) ? [total, Integer(value)].min : total
      end
    rescue ArgumentError, TypeError, SystemCallError
      nil
    end

    def disk_bytes
      store = File.expand_path(@env.fetch("OLLAMA_MODELS", File.join(Dir.home, ".ollama", "models")))
      store = File.dirname(store) until File.directory?(store)
      output, status = Open3.capture2("df", "-Pk", store)
      return unless status.success?

      Integer(output.lines.last.split.fetch(3)) * 1024
    rescue ArgumentError, IndexError, SystemCallError
      nil
    end

    def find_executable(name)
      paths = @env.fetch("PATH", ENV.fetch("PATH", "")).split(File::PATH_SEPARATOR)
      (paths + %w[/opt/homebrew/bin /usr/local/bin]).map { |dir| File.join(dir, name) }
        .find { |path| path.start_with?("/") && File.file?(path) && File.executable?(path) }
    end

    def install_runtime
      brew = @executable.call("brew")
      raise ArgumentError, "Ollama missing; automatic installation requires an existing Homebrew installation" unless brew

      Log.out("model", "installing Ollama through Homebrew", io: @io)
      timeout = Integer(@env.fetch("MASTER_INSTALL_TIMEOUT", "1800"))
      raise ArgumentError, "MASTER_INSTALL_TIMEOUT must be positive" unless timeout.positive?

      # A repair-owned installer must keep its lease until the guardian has
      # cleaned up the process group, even if the repair process dies.
      output = ->(chunk) { @io.write(chunk); @io.flush }
      argv = [brew, "install", "ollama"]
      _, status = if @lease
                    ProcessRunner.guarded_capture(argv, cwd: Dir.pwd, timeout: timeout, lease: @lease, &output)
                  else
                    ProcessRunner.capture(argv, cwd: Dir.pwd, timeout: timeout, &output)
                  end
      raise ArgumentError, "Homebrew installation timed out after #{timeout}s" if status == 124
      raise ArgumentError, "Homebrew installation failed (exit #{status})" unless status.zero?
    end

    def daemon_ready?
      response = Timeout.timeout(2) do
        Net::HTTP.start("127.0.0.1", 11434, nil, open_timeout: 0.5, read_timeout: 1) { |http| http.get("/api/version") }
      end
      response.is_a?(Net::HTTPSuccess) && JSON.parse(response.body).fetch("version").is_a?(String)
    rescue SystemCallError, IOError, Timeout::Error, JSON::ParserError, KeyError, TypeError
      false
    end

    def with_service(auto:)
      if @ready.call
        Log.out("model", "existing daemon; operator owns cloud and network settings", io: @io)
        return yield
      end
      binary = ensure_runtime(auto)
      TCPServer.open("127.0.0.1", 11434, &:close)
      pid = start_daemon(binary)
      wait = Process.detach(pid)
      await_daemon(wait)
      yield
    ensure
      stop_daemon(wait, pid) if wait
    end

    def ensure_runtime(auto)
      binary = @executable.call("ollama")
      unless binary
        raise ArgumentError, "Ollama is not installed; use --auto or install it first" unless auto

        @install.call
        binary = @executable.call("ollama")
      end
      raise ArgumentError, "Ollama executable unavailable after installation" unless binary

      binary
    end

    def start_daemon(binary)
      child_env = { "OLLAMA_HOST" => "127.0.0.1:11434", "OLLAMA_NO_CLOUD" => "1",
                    "OLLAMA_NUM_PARALLEL" => "1", "OLLAMA_MAX_LOADED_MODELS" => "1" }
      child_env["OLLAMA_MODELS"] = @env["OLLAMA_MODELS"] if @env["OLLAMA_MODELS"]
      log = @io.respond_to?(:fileno) && @io.fileno ? @io : $stderr
      Process.spawn(child_env, binary, "serve", pgroup: true, out: log, err: log)
    end

    def stop_daemon(wait, pid)
      return unless wait.alive?

      ProcessRunner.signal(pid, "TERM")
      unless wait.join(5)
        ProcessRunner.signal(pid, "KILL")
        wait.join
      end
    end

    def await_daemon(wait)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
      loop do
        raise ArgumentError, "Ollama exited before readiness" unless wait.alive?
        return if @ready.call
        raise ArgumentError, "Ollama readiness timeout" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

        sleep 0.25
      end
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end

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
