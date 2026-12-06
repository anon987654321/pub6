# frozen_string_literal: true

module Master
  # Provider selection, model limits, and safe process defaults for Master.*.
  module MasterRuntime
    PROCESS_DEFAULTS = {
      "MASTER_SAFE_MODE" => "1", "MASTER_BACKGROUND" => "0", "MASTER_AUTOFIX" => "0",
      "MASTER_WATCH" => "0", "MASTER_WATCHER" => "0", "MASTER_HEARTBEAT" => "0", "MASTER_DRIFT" => "0"
    }.freeze
    # MASTER_LOOP selects one loop by mode name. The name->env mapping is the one
    # source in data/budgets.yml#process (Ops::ProcessBudget.env_by_loop); "fix" is the
    # historical alias for the "autofix" loop. Kept explicit here because it is read
    # at early boot; test_master_loop pins it to process.yml so the two cannot drift.
    LOOP_FLAGS = {
      "fix" => "MASTER_AUTOFIX", "watch" => "MASTER_WATCH",
      "watcher" => "MASTER_WATCHER", "heartbeat" => "MASTER_HEARTBEAT"
    }.freeze

    REGEXP_TIMEOUT_S = 1.0

    def configure_providers!
      require "ruby_llm"
      require_relative "../io/ruby_llm_patch"
      RubyLLM.configure do |config|
        apply_api_keys(config)
        # models.yml failover.max_retries is the one retry count, spent by
        # FallbackChain. The gem's default three retries would repeat every one of
        # those attempts inside a circuit-breaker call that counts one.
        config.max_retries = 0

        # The gem logs to stdout, where tools and --output-format json write
        # their payload; one INFO line ahead of the JSON breaks every reader.
        # A caller that names RUBYLLM_LOG_FILE keeps its choice.
        config.log_file = ENV.fetch("RUBYLLM_LOG_FILE", nil) || $stderr
      end
      Io::KeyRotator.configure_current!
      [Io::ModelQuota, Trace::CacheEfficiency].each(&:name)
      Trace::CacheEfficiency.load!
    end

    def apply_master_loop!
      mode = ENV["MASTER_LOOP"].to_s.strip.downcase
      return if mode.empty?

      LOOP_FLAGS.values.each { |flag| ENV[flag] = "0" }
      ENV[LOOP_FLAGS[mode]] = "1" if LOOP_FLAGS.key?(mode)
    end

    def apply_process_defaults!
      apply_master_loop!
      return if ENV["MASTER_UNSAFE_PROCESS_DEFAULTS"] == "1"

      PROCESS_DEFAULTS.each { |key, value| ENV[key] ||= value }
    end

    def prepare_runtime!(unsafe: false)
      ENV["MASTER_UNSAFE_PROCESS_DEFAULTS"] = "1" if unsafe
      return true if @runtime_prepared

      require_relative "../ground/env_loader"
      Ground::EnvLoader.load!
      require_relative "../ground/openhands_sandbox"
      Ground::OpenhandsSandbox.wire!
      install_regexp_timeout!
      apply_process_defaults!
      require_relative "../ground/host_budget"
      Ground::HostBudget.apply_defaults!
      install_process_guards!
      @runtime_prepared = true
      true
    end

    # User- and provider-influenced regexps are a DoS surface. Ruby supports a
    # process-wide default timeout; keep it configurable for a deliberately slower
    # workload, but never leave the interpreter at its unlimited default.
    def install_regexp_timeout!
      value = Float(ENV.fetch("MASTER_REGEXP_TIMEOUT", REGEXP_TIMEOUT_S.to_s))
      raise ArgumentError, "MASTER_REGEXP_TIMEOUT must be finite and > 0" unless value.finite? && value.positive?

      Regexp.timeout = value
    rescue ArgumentError, TypeError => e
      warn("boot0: regexp timeout invalid, #{e.message}; using #{REGEXP_TIMEOUT_S}s")
      Regexp.timeout = REGEXP_TIMEOUT_S
    end

    def install_process_guards!
      require_relative "../ops"
      Ops::LoopSlot.validate!
      Ops::ProcessBudget.validate_loop_slot!
      Ops::RuntimeLoopGuards.install!
    rescue LoadError => e
      warn("boot0: process guards unavailable, #{e.message}")
    end

    def provider_config(root: ROOT) = load_yaml(File.join(root, "data", "providers.yml"))

    # One source for the OpenRouter default: providers.yml openrouter.default_model.
    # It lived three times — a Master constant, providers.yml, soul negotiable —
    # and the 2026-08-18 registry fix had to hand-edit all three in step. The
    # next withdrawn-slug swap is one yml line.
    def openrouter_default(root: ROOT)
      provider_config(root:).dig("openrouter", "default_model")
    end

    # Head of models.openrouter_primary — a free OpenRouter fallback,
    # kept separate from signed-in CLI and direct-provider lanes.
    def free_primary_model(root: ROOT)
      Master.models_config(root:)
            .dig("models", "openrouter_primary")&.first&.fetch("id")
    end

    # models.yml three_mirror_redundancy.pool — the three models Review::Consensus
    # asks before a critical fix ships. It held its own copy of the list with a
    # comment saying to keep the two in step by hand, which is the maintenance
    # cost lint:dedup exists to price.
    def three_mirror_pool(root: ROOT)
      Array(Master.models_config(root:)
            .dig("three_mirror_redundancy", "pool")).map(&:to_s).freeze
    end

    def api_key_specs(root: ROOT)
      provider_config(root:).flat_map { |_name, config| provider_key_specs(config) }.compact
    end

    # Custom API senders have a model_pattern but no RubyLLM setter.
    # Their provider env list is still a real API credential boundary; tool,
    # binary, and local identifiers have no model_pattern and are not counted.
    def supplemental_api_key_envs(root: ROOT)
      provider_config(root:).values.grep(Hash)
                    .select { |row| row["model_pattern"] && !row["ruby_llm_key"] }
                    .flat_map { |row| Array(row["env"]) }.uniq
    end

    def api_key_present?(env_var, root: ROOT)
      spec = api_key_specs(root:).find { |_attr, candidate, _minimum| candidate == env_var }
      minimum = spec ? spec.last : MIN_API_KEY_LENGTH_HEURISTIC
      key_present?(ENV[env_var], minimum)
    end

    def agy_cli_available?
      return false if ENV["MASTER_NO_AGY_CLI"] == "1"
      return true if ENV["AGY_BIN"] && File.file?(ENV["AGY_BIN"]) && File.executable?(ENV["AGY_BIN"])

      home_bin = File.expand_path("~/.local/bin/agy")
      return true if File.file?(home_bin) && File.executable?(home_bin)

      ENV["PATH"].to_s.split(File::PATH_SEPARATOR).any? do |dir|
        exe = File.join(dir, "agy")
        File.file?(exe) && File.executable?(exe)
      end
    end

    # The oxllm gateway lane, when it is the mode and local-only is not.
    def gateway_default
      return unless ENV["MASTER_GATEWAY_MODE"] == "oxllm" && !Master::Io::LaneState.local_only?

      %w[gateway:basic gateway:strong].find do |id|
        endpoint = Master::Io::LaneSelection.hosted_endpoint_for(id)
        endpoint && (!free_only? || endpoint[:key].nil?)
      end
    end

    # MASTER_FREE_ONLY asks no lane that needs a key, so the keyed floors and incidental hosted
    # discovery are skipped.
    def default_model
      return gateway_default || openrouter_default if free_only?

      gateway_default || declared_default || keyed_default || Master::Io::LaneSelection.live_lanes.first ||
        (keyless_llm_enabled? ? "web-chat:grok" : openrouter_default)
    end

    # The declared tiers first, in their order, as the router walks them: the boot default
    # and the router named different lanes for the same checkout (GLM against OpenRouter's
    # free floor) because the key ladder ran before the catalogue was asked. A free lane does
    # not lead here: an explicit key still outranks the anonymous free floor.
    def declared_default
      lanes = Master::Io::LaneSelection
      lanes.live_lanes.find { |id| lanes.kind(id) != :free }
    end

    # An explicit provider credential is an operator's chosen floor. It must not lose to an
    # anonymously discovered lane that happened to be reachable during startup.
    def keyed_default
      openrouter = api_key_present?("OPENROUTER_API_KEY")
      return "grok-4.3" if api_key_present?("XAI_API_KEY") && !openrouter
      return free_primary_model if openrouter
      return "deepseek-flash" if api_key_present?("DEEPSEEK_API_KEY")

      "gemini-2.5-flash" if api_key_present?("GOOGLE_API_KEY") || api_key_present?("GEMINI_API_KEY")
    end

    # MASTER_FREE_ONLY: no lane that needs a key is asked. Subscription CLI
    # lanes keep their own gate — this switch governs API keys, not sign-ins.
    def free_only?
      %w[1 true yes on].include?(ENV["MASTER_FREE_ONLY"].to_s.strip.downcase)
    end

    def any_api_key_present?
      return true if agy_cli_available?
      return true if api_key_specs.any? { |_attr, env_var, minimum| key_present?(ENV[env_var], minimum) }

      supplemental_api_key_envs.any? { |env_var| api_key_present?(env_var) }
    end

    # Lanes that answer with no provider key: a local model, a local server, a
    # signed-in subscription CLI, the browser, the keyless hosted catalogues,
    # or the user-owned gateway whose URL itself is the opt-in and whose key
    # is optional. Refusing those for want of a key sent a keyless laptop
    # with Ollama running to "no key".
    #
    # zai-cli joined the subscription CLI class on 2026-11-16 and the prefix
    # list was not updated with it: a host with no API key then refused the
    # pinned zai-cli:auto lane at refusal_before_send ("No API keys
    # configured"), the lane probe recorded it dead, and /fix dropped its
    # primary lane for the whole run. Reachability follows the class, so the
    # prefix rides with the catalogue.
    KEYLESS_LANE_PREFIXES =
      %w[ollama: ollama/ local_uncensored: local: claude-cli: codex-cli: grok-cli: agy: zai-cli: web-chat:
         gateway:].freeze

    def llm_reachable?(model = nil)
      ids = [model, ENV["MASTER_MODEL"]].map { |id| id.to_s.strip }.reject(&:empty?)
      return true if ids.any? { |id| id.start_with?(*KEYLESS_LANE_PREFIXES) }

      hosted = ids.lazy.map { |id| hosted_lane_reachable?(id) }.find { |verdict| !verdict.nil? }
      return hosted unless hosted.nil?

      # A selected model is reachable only through the credential that serves
      # its provider. An unrelated OpenRouter key must not make a direct Anthropic,
      # Gemini, Z.ai or Replicate lane look configured.
      keyed = ids.lazy.map do |id|
        envs = Master::Io::LaneSelection.api_key_envs_for(id)
        envs&.any? { |env_var| api_key_present?(env_var) }
      end.find { |verdict| !verdict.nil? }
      return keyed unless keyed.nil?

      any_api_key_present?
    end

    # Hosted providers are declared in models.yml, so reachability must follow
    # their live keyless catalogue instead of hard-coding just the first vendor.
    # nil means this is not a configured hosted lane; false is a known dead lane.
    def hosted_lane_reachable?(model, root: ROOT)
      require_relative "../cli/routing/model_router"
      resolver = Master::CLI::Routing::ModelRouter.hosted_resolver(root:)
      return unless resolver.hosted_model?(model)

      endpoint = resolver.hosted_endpoint_for(model)
      return false unless endpoint
      return true unless endpoint[:key].nil?

      # A declared keyless endpoint is part of the free pool whether or not other
      # keys exist. Gated on keyless_llm_enabled?, which is false whenever any key
      # is present, kilo, llm7 and ovh were refused while every keyed lane was out
      # of credit or rate-limited, and /fix stalled on two live models
      # (2026-11-26). MASTER_NO_KEYLESS remains the explicit off.
      ENV["MASTER_NO_KEYLESS"].to_s.empty?
    rescue StandardError => e
      Master::Ground::Swallow.log(e, context: "runtime.hosted_lane_reachable", model:)
      false
    end

    def context_window(model = nil, root: ROOT)
      entry = provider_models(root:).values.find do |candidate|
        candidate.is_a?(Hash) && candidate["id"].to_s == model.to_s
      end
      (entry&.fetch("context_window", nil) || registry_context_window(model) || DEFAULT_CONTEXT_WINDOW).to_i
    end

    # The window RubyLLM's registry records, for a model models.yml names
    # without one; nil when the registry does not hold the model. model_info
    # is the dispatcher's one cached registry lookup per id.
    def registry_context_window(model)
      return unless defined?(RubyLLM) && defined?(Master::Review::LLMDispatcher) && !model.to_s.empty?

      Master::Review::LLMDispatcher.model_info(model)&.context_window
    end

    def provider_models(root: ROOT)
      Master.models_config(root:).fetch("model_defs", {})
    end

    # models.yml cli_lanes — the subscription CLIs the pool offers and the
    # dispatcher asks. Read here with the other models.yml accessors, because
    # a data file with a second loader is a data file with two shapes.
    def cli_lanes(root: ROOT)
      Master.models_config(root:).fetch("cli_lanes", {})
    end

    # models.yml models — the routing tiers, each a list of rows carrying an id.
    def model_tiers(root: ROOT)
      Master.models_config(root:).fetch("models", {})
    end

    def keyless_llm_enabled?
      # MASTER_NO_KEYLESS is the explicit off: the anonymous tiers and the
      # browser face are refused, whatever the key state says.
      return false if ENV["MASTER_NO_KEYLESS"].to_s != ""

      ENV["MASTER_KEYLESS"].to_s != "" || ENV["MASTER_WEB_CHAT"].to_s != "" || !any_api_key_present?
    end

    def no_api_key_message
      return keyless_message if keyless_llm_enabled?

      "I'm not wired to any LLM yet. Install Antigravity CLI (agy) or set a provider key such as " \
        "OPENROUTER_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY or REPLICATE_API_KEY in " \
        "~/.config/master/env (or /etc/master.env on OpenBSD) and restart. " \
        "Or run a local model: #{local_model_install_hint}, then /model local. " \
        "Or enable eligible free lanes: MASTER_KEYLESS=1."
    end

    # Termux packages Ollama for arm64 phones, where 1B to 3B models are what
    # the memory holds.
    def local_model_install_hint
      return "pkg install ollama, ollama serve &, ollama pull qwen3.5:0.8b" if Device.android?

      "ollama pull qwen3.5:0.8b"
    end

    private

    # An unset env var is never a key. Written as a bare length test this read
    # `"".length >= 0`, so a provider declaring `min_key_length: 0` reported a
    # key present on every boot and any_api_key_present? could not return false:
    # keyless mode never engaged and the no_api_key path was unreachable.
    def key_present?(value, minimum)
      key = value.to_s
      !key.empty? && key.length >= minimum
    end

    # A providers.yml row can name a ruby_llm_key this gem version has no setter
    # for. Sending it anyway raises NoMethodError inside RubyLLM.configure, which
    # aborts the whole runtime boot over one dormant provider. Skip it, and say
    # which key was ignored rather than failing silently.
    def apply_api_keys(config)
      api_key_specs.each do |attribute, env_var, minimum|
        next unless key_present?(ENV[env_var], minimum)

        setter = "#{attribute}="
        unless config.respond_to?(setter)
          warn("provider0: #{env_var} ignored, RubyLLM has no #{setter}")
          next
        end

        config.public_send(setter, ENV[env_var].to_s)
      end
    end

    def provider_key_specs(config)
      return [] unless config.is_a?(Hash) && config["ruby_llm_key"]

      minimum = config.fetch("min_key_length", MIN_API_KEY_LENGTH_HEURISTIC).to_i
      Array(config["env"]).map { |env_var| [config["ruby_llm_key"].to_sym, env_var, minimum] }
    end

    def keyless_message
      "No provider API keys configured - trying discovered keyless hosted models first, then browser chat if available. " \
        "Set a provider key such as OPENROUTER_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY or REPLICATE_API_KEY " \
        "in ~/.config/master/env for keyed API routing."
    end
  end
end
