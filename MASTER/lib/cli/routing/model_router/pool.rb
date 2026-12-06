# frozen_string_literal: true

require "fileutils"
require "json"
require "net/http"
require "uri"
require_relative "../../../io/exec"
require_relative "../../../io/ssrf_guard"

module Master
  module CLI
    module Routing
      class ModelRouter
        # The pool: every model this machine can ask right now. A lane joins it
        # when it can answer — a key that is set, a CLI that is signed in, a
        # daemon or server that lists the model — and a model outside it
        # carries the one thing to do about that. OpenCrabs builds its list the
        # same way, live from each provider, so /model never offers a model
        # that answers "not found" and the chain never walks through one.
        #
        # The slow probes (a CLI's sign-in check, OpenRouter's balance) run on
        # threads started with the router. Until one answers its lane stays out
        # of the chain rather than stalling a turn, and /model list waits for it.
        module Pool
          PROBE_TIMEOUT_S = 15
          SERVER_TIMEOUT_S = 1
          CATALOG_MAX_AGE_S = 86_400
          CATALOG_MODEL_LIMIT = 5_000
          CREDITS_URL = "https://openrouter.ai/api/v1/credits"
          CREDIT_MAX_AGE_S = 300
          CREDIT_SHOWN_MAX_AGE_S = 900
          KEY_FILES = "~/.config/master/env (or /etc/master.env on OpenBSD)"
          LANE_SOURCES = %i[dead].freeze

          def reachable?(model_id) = unreachable_reason(model_id).nil?

          # nil when the model can be asked, otherwise what to do about it.
          # A dead lane is out of /model, boot selection and turn failover alike.
          # Only :dead: a parked model or a silent lane is still reachable, so the
          # route keeps it as a candidate for the typed offline diagnosis, and a
          # lane silent at boot still gets its sign-in probe.
          def unreachable_reason(model_id, wait: false)
            id = model_id.to_s
            lane = Master::Io::LaneState.verdict(id, sources: LANE_SOURCES)
            return lane.reason unless lane.usable?

            case lane_of(id)
            when :cli_lane then cli_lane_problem(id, wait:)
            when :ollama then ollama_problem(id)
            when :api then api_problem(id, wait:)
            else binary_lane_problem(id)
            end
          end

          # Every reachable model, strongest lanes first: what /model list shows.
          def pool(wait: false)
            start_pool_probes
            # Each catalogue and provider lane is an independent source. A
            # broken provider must be visible in diagnostics, never fatal to
            # models already discovered from other healthy lanes.
            lanes = [
              ["configured", -> { tier_ids }],
              ["primary", -> { primary_models }],
              ["cli", -> { cli_lane_models(wait:) }],
              ["antigravity", -> { agy_catalog_models }],
              ["paid_tail", -> { Master::Io::PaidTail.models }],
              ["continuity", -> { continuity_models }],
              ["hosted", -> { hosted_models }],
              ["openrouter_catalog", -> { live_catalog_models }],
              ["browser_chat", -> { browser_chat_models }],
              ["local_server", -> { local_server_models }],
              ["replicate", -> { replicate_models }],
              ["local", -> { local_models }],
            ]
            candidates = lanes.flat_map do |name, discover|
              Array(safe_pool_discovery(name) { discover.call })
            end
            candidates.uniq.filter_map do |id|
              safe_pool_discovery("reachability:#{id}") do
                id if unreachable_reason(id, wait:).nil?
              end
            end
          end

          # In-memory evidence for /model doctor. Raw exception messages stay
          # in the protected diagnostic log, never on the operator's prompt.
          def pool_discovery_errors
            mutex = (@pool_discovery_mutex ||= Mutex.new)
            mutex.synchronize { Array(@pool_discovery_errors).map(&:dup) }
          end

          # The distinct fixes that would grow the pool, keys gathered on one line.
          def pool_growth(wait: false)
            reasons = (tier_ids + cli_lane_ids + replicate_models).filter_map { |id| unreachable_reason(id, wait:) }
            gather_keys(reasons.uniq.reject { |reason| reason.start_with?("checking") })
          end

          def gather_keys(reasons)
            keys, rest = reasons.partition { |reason| reason.start_with?("set ") && reason.end_with?(KEY_FILES) }
            envs = keys.map { |reason| reason.delete_prefix("set ").delete_suffix(" in #{KEY_FILES}") }
            (envs.empty? ? [] : ["set #{envs.join(', ')} in #{KEY_FILES}"]) + rest
          end

          # What kind of lane a model is, for the column beside it.
          def lane_label(model_id)
            id = model_id.to_s
            return "gateway" if Master::Io::ModelId.gateway?(id)

            return "free" if Master::Io::ModelId.free_suffix?(id) || Master::Io::ModelId.web_chat?(id)
            return "local" if lane_of(id) == :cli_lane && cli_lane(id)["kind"] == "local"

            { agy: "subscription", cli_lane: "subscription", ollama: "local",
              local_server: "local", hosted: "free", replicate: "paid", api: "paid" }.fetch(lane_of(id))
          end

          # The OpenRouter balance in USD that the credits probe last measured,
          # for a paid OpenRouter model; nil for any other lane, before the
          # probe answers, and once the reading is too old to stand for the
          # balance now. Never waits on the network: a reading older than
          # CREDIT_MAX_AGE_S reruns the same probe on a thread.
          def credit_balance(model_id)
            id = model_id.to_s
            return unless lane_label(id) == "paid" && lane_of(id) == :api && api_provider(id) == "openrouter"

            refresh_stale_credit_probe
            reading = @openrouter_balance
            return unless reading && monotonic_now - reading.fetch(:at) < CREDIT_SHOWN_MAX_AGE_S

            reading.fetch(:usd)
          rescue StandardError => e
            record_pool_discovery_error("openrouter_balance", e)
            nil
          end

          def cli_lane_model?(model_id) = cli_lanes.key?(model_id.to_s.split(":", 2).first)

          def cli_lane(model_id) = cli_lanes[model_id.to_s.split(":", 2).first]

          # The base URL of the local server that listed this model.
          def local_server_for(model_id) = local_server_index[model_id.to_s]

          def start_pool_probes
            return {} if ENV["MASTER_NO_POOL_PROBES"] == "1" || Master::Io::LaneState.local_only?

            # A login probe cannot rehabilitate a lane the canonical quota record
            # has excluded; don't spend boot work on it outside its explicit canary.
            lanes = Master::Io::LaneState
            candidates = cli_lanes.keys.select { |name| lanes.usable?("#{name}:", sources: LANE_SOURCES) }
            @pool_probes ||= candidates.to_h do |name|
              [name, Thread.new { safe_pool_discovery("cli:#{name}") { probe_cli_lane(name) } }]
            end.merge(
              "openrouter_credits" => Thread.new { safe_pool_discovery("openrouter_credits") { probe_openrouter_credits } },
              "provider_catalogs" => Thread.new { safe_pool_discovery("provider_catalogs") { refresh_provider_catalogs } },
            )
          rescue StandardError => error
            record_pool_discovery_error("pool_probes", error)
            {}
          end

          # Invalidate discovery caches without forgetting durable telemetry.
          def refresh_pool!
            @ollama_installed_models = nil
            @local_server_index = nil
            @hosted_index = nil
            @api_providers = nil
            @provider_rows = nil
            @live_catalog_models = nil
            @catalog_index = nil
            @agy_catalog_models = nil
            Io::LaneSelection.reset_hosted_resolver! if Io::LaneSelection.respond_to?(:reset_hosted_resolver!)
            @pool_probes = nil
            start_pool_probes
            self
          rescue StandardError => e
            record_pool_discovery_error("pool_refresh", e)
            self
          end

          private

          def safe_pool_discovery(lane)
            yield
          rescue StandardError => error
            record_pool_discovery_error(lane, error)
            nil
          end

          def record_pool_discovery_error(lane, error)
            mutex = (@pool_discovery_mutex ||= Mutex.new)
            row = { "lane" => lane.to_s, "error" => error.class.name.to_s }
            mutex.synchronize do
              @pool_discovery_errors ||= []
              @pool_discovery_errors << row unless @pool_discovery_errors.include?(row)
              @pool_discovery_errors.shift while @pool_discovery_errors.length > 32
            end
            Master::Ground::Swallow.log(error, context: "model_router.pool.discovery", lane: lane.to_s)
          rescue StandardError
            nil
          end

          # The lanes that need a binary, a browser profile or a running server
          # rather than a key: each is present or it is not. A CLI lane without
          # its binary fails with ENOENT, which the dispatcher files as a
          # retriable provider_error, so the chain slept through its backoff
          # before walking on — 90s of a web turn on ai.brgen.no, 2026-09-15.
          def binary_lane_problem(id)
            present, fix = case lane_of(id)
                           when :agy then [agy_cli_available?, "install the Antigravity CLI"]
                           when :web_chat then [web_chat_enabled?, "browser chat is excluded by local-only mode or explicit browser opt-out"]
                           when :local_server
                             [local_server_for(id), "no local server lists #{id.delete_prefix('local:')}"]
                           when :hosted then [hosted_endpoint_for(id), "no hosted endpoint lists #{id}"]
                           else [replicate_key?, "set REPLICATE_API_TOKEN or REPLICATE_API_KEY in #{KEY_FILES}"]
                           end
            fix unless present
          end

          # The lanes an id names by its own prefix; the rest need configuration to tell apart.
          SPELLED_LANES = %i[agy web_chat ollama local_server replicate].freeze

          def lane_of(id)
            transport = Master::Io::ModelId.transport(id)
            return transport if SPELLED_LANES.include?(transport)
            return :hosted if hosted_model?(id)

            cli_lane_model?(id) ? :cli_lane : :api
          end

          def tier_ids
            tiers = @rules["models"].is_a?(Hash) ? @rules["models"] : {}
            # Hash insertion order once put an OpenRouter free tier before
            # default. Make the order deliberate: the task tiers are the source
            # of primary order; supplementary pools cannot leapfrog them.
            priority = %w[default primary strong]
            names = priority.select { |name| tiers.key?(name) } + (tiers.keys - priority)
            names.flat_map { |name| Array(tiers[name]) }.filter_map do |row|
              id = row["id"] if row.is_a?(Hash)
              id unless id.to_s.start_with?("web-chat:")
            end
          end

          def cli_lanes = @rules.fetch("cli_lanes", {})

          def cli_lane_ids
            cli_lanes.flat_map { |name, lane| Array(lane["models"]).map { |model| "#{name}:#{model}" } }
          end

          def cli_lane_models(wait: false) = cli_lane_ids.select { |id| cli_lane_problem(id, wait:).nil? }

          # Antigravity publishes its currently selectable reasoning models through
          # the `agy models` listing. MASTER turns each returned slug into a real
          # `agy:<model>` pool member; the dispatcher already sends that form through
          # `agy --model <model>`. A provider catalogue therefore grows and shrinks
          # the pool without a models.yml edit.
          def agy_catalog_models
            remember_agy_catalog unless defined?(@agy_catalog_models)
            @agy_catalog_models
          end

          # Asking `agy models` took 1.5s of every boot, so the listing is kept for a day in
          # .master/agy_models.json, keyed by the binary's path and mtime: an upgraded agy is asked again.
          AGY_CATALOG_TTL_S = 86_400

          def remember_agy_catalog
            binary = agy_binary
            @agy_catalog_models = agy_binary_available?(binary) ? agy_catalog_for(binary) : []
          rescue StandardError => e
            record_pool_discovery_error("antigravity_catalog", e)
            @agy_catalog_models = []
          end

          def agy_catalog_for(binary)
            path = Master::Io::Exec.cli_binary(binary) || binary
            key = [path, File.mtime(path).to_i]
            cached = read_agy_catalog(key)
            return cached if cached

            listed = parse_agy_models(run_probe(binary, "models")).map { |id| "agy:#{id}" }.uniq
            write_agy_catalog(key, listed) unless listed.empty?
            listed
          end

          def agy_catalog_file = File.join(Master::ROOT, ".master", "agy_models.json")

          def read_agy_catalog(key)
            file = agy_catalog_file
            return unless File.file?(file) && Time.now - File.mtime(file) < AGY_CATALOG_TTL_S

            data = JSON.parse(File.read(file))
            data["models"] if data["key"] == key && data["models"].is_a?(Array)
          rescue JSON::ParserError, SystemCallError => e
            record_pool_discovery_error("antigravity_catalog_cache", e)
            nil
          end

          def write_agy_catalog(key, models)
            FileUtils.mkdir_p(File.dirname(agy_catalog_file))
            File.write(agy_catalog_file, JSON.generate(key:, models:))
          rescue SystemCallError => e
            record_pool_discovery_error("antigravity_catalog_cache", e)
          end

          def agy_binary
            value = ENV["AGY_BIN"].to_s.strip
            value = ENV["ANTIGRAVITY_BIN"].to_s.strip if value.empty?
            value.empty? ? "agy" : value
          end

          def agy_binary_available?(binary)
            return File.executable?(binary) if binary.include?(File::SEPARATOR)

            executable_on_path?(binary)
          end

          # Accept stable slug-shaped first tokens emitted by `agy models`, while
          # ignoring headings, quota rows, prose and command footers.
          def parse_agy_models(output)
            output.to_s.lines.filter_map do |line|
              token = line.strip.split(/\s+/, 2).first.to_s
              next unless token.match?(/\A[a-z0-9][a-z0-9._-]{2,}\z/i)
              next unless token.include?("-")
              next if %w[model models reasoning additional available usage remaining].include?(token.downcase)
              token
            end.uniq
          end

          # Models discovered from provider-owned catalogs are first-class pool
          # members. This is the autonomous part: adding a model at a provider
          # does not require a models.yml edit. Catalog metadata is consumed by
          # ComputePool; the router only needs a provider credential.
          def live_catalog_models
            return @live_catalog_models if defined?(@live_catalog_models)
            return @live_catalog_models = [] unless Master.api_key_present?("OPENROUTER_API_KEY")

            @live_catalog_models = catalog_rows("openrouter").filter_map do |row|
              id = row["id"].to_s
              # The list lives as long as the router, so only the day-long refusal keeps a model out.
              next if id.empty? || !Master::Io::LaneState.usable?(id, sources: %i[daily_quota])
              next unless chat_catalog_model?(row)

              id
            end
          rescue StandardError => e
            record_pool_discovery_error("openrouter_catalog", e)
            @live_catalog_models = []
          end

          def chat_catalog_model?(row)
            inputs = row["input_modalities"].to_s.split(",").map(&:strip)
            outputs = row["output_modalities"].to_s.split(",").map(&:strip)
            return true if inputs.empty? && outputs.empty?

            outputs.include?("text") && (inputs.empty? || inputs.include?("text"))
          end

          def catalog_rows(source)
            require_relative "../../../io/catalog_index"
            db = Master::Io::CatalogIndex::DEFAULT_DB
            return [] unless File.file?(db)

            @catalog_index ||= Master::Io::CatalogIndex.new(db_path: db)
            @catalog_index.search(nil, source:, limit: CATALOG_MODEL_LIMIT)
          rescue StandardError => e
            record_pool_discovery_error("#{source}_catalog", e)
            []
          end

          def cli_lane_problem(id, wait:)
            name = id.split(":", 2).first
            lane = cli_lanes.fetch(name)
            binary = lane["binary"]
            problem = binary_problem(binary) || model_path_problem(lane)
            return problem if problem
            return if lane["kind"] == "local" && !lane["model_path_env"].to_s.empty?

            signed_in = probe_value(name, wait:)
            return "checking whether #{binary} is available" if signed_in.nil?

            ("run #{lane['login']}" unless signed_in)
          end

          def binary_problem(binary)
            return "install #{binary}" unless executable_on_path?(binary)

            # The switch LaneSelection honours: without it a sign-in probe that finished in time let
            # a lane turned off for this process back in, so tests passed or failed by speed.
            "#{binary} is turned off for this process" if Io::LaneSelection.cli_disabled?(binary)
          end

          # A local GGUF lane needs its model file before anything else is asked.
          def model_path_problem(lane)
            path_env = lane["model_path_env"].to_s
            return if path_env.empty?

            path = ENV[path_env].to_s
            readable = !path.empty? && File.file?(path) && File.readable?(path)
            "set #{path_env} to a readable local GGUF file" unless readable
          end

          # nil while the probe runs, and always with probes off.
          def probe_value(name, wait:)
            thread = start_pool_probes[name]
            return if thread.nil?
            return thread.value unless thread.alive?

            wait ? thread.join(PROBE_TIMEOUT_S)&.value : nil
          end

          def probe_cli_lane(name)
            lane = cli_lanes.fetch(name)
            return false unless executable_on_path?(lane["binary"])

            output = run_probe(lane["binary"], *Array(lane.dig("signed_in", "args")))
            signed_in_output?(output, lane.fetch("signed_in", {}))
          rescue StandardError => e
            record_pool_discovery_error("cli:#{name}", e)
            false
          end

          def signed_in_output?(output, rule)
            return false if output.nil?
            return output.include?(rule["match"].to_s) if rule["match"]

            !output.downcase.include?(rule["refuse"].to_s.downcase)
          end

          # Use the shared bounded runner: a CLI can exit while a child it spawned
          # still owns stdout/stderr, so waiting only for the direct PID is not a
          # timeout. Exec enforces the deadline across the process group and readers.
          def run_probe(*command, timeout: PROBE_TIMEOUT_S)
            output, status = Master::Io::Exec.capture2e(*command, timeout:, raise_on_timeout: true)
            return unless status&.success?

            output
          rescue Master::Io::Exec::TimeoutError => e
            record_pool_discovery_error("probe:#{command.first}", e)
            nil
          rescue StandardError => e
            record_pool_discovery_error("probe:#{command.first}", e)
            nil
          end

          def executable_on_path?(binary) = !Master::Io::Exec.cli_binary(binary.to_s).nil?

          # A key the provider takes, from providers.yml; an owner/name id and
          # any id the registry does not know go to OpenRouter, as the sender
          # sends them.
          def api_problem(id, wait:)
            # A gateway lane answers to its own boundary, the configured URL,
            # never to a provider key the registry fallback happened to borrow.
            if id.start_with?("gateway:")
              return if ENV["MASTER_LLM_GATEWAY_URL"].to_s.strip != ""

              return "set MASTER_LLM_GATEWAY_URL in #{KEY_FILES}"
            end
            provider = api_provider(id)
            envs = Array((@provider_rows ||= Master.provider_config).dig(provider, "env"))
            # A provider the repo never declared carries no credential to set;
            # name the gap instead of printing an empty env list.
            return "no declared credential for the #{provider} lane (#{id})" if envs.empty?
            return "set #{envs.join(' or ')} in #{KEY_FILES}" unless envs.any? { |env| Master.api_key_present?(env) }
            return unless provider == "openrouter" && !id.end_with?(":free")
            return unless probe_value("openrouter_credits", wait:) == false

            "OpenRouter credit is spent; top up at openrouter.ai/settings/credits"
          end

          def api_provider(id)
            return "openrouter" if id.include?("/")

            (@api_providers ||= {})[id] ||= declared_provider(id) || registry_provider(id)
          end

          # The repo's own providers.yml pattern table answers first: ids the
          # runtime sends outside RubyLLM (glm- via z.ai's openai_compatible
          # lane) resolve differently in the gem registry depending on its
          # version, and an id the gem does not know must not borrow a key.
          def declared_provider(id)
            Master.provider_config(root: Master::ROOT).each do |name, row|
              next unless row.is_a?(Hash) && row["model_pattern"]

              return name.to_s if Regexp.new(row["model_pattern"]).match?(id)
            end
            nil
          end

          # The gem's registry is what the sender resolves an id against, so the
          # pool asks the same one rather than keeping a prefix table beside it.
          def api_provider_for(id) = api_provider(id)

          def registry_provider(id)
            require "ruby_llm"
            RubyLLM.models.find(id).provider.to_s
          rescue StandardError
            "openrouter"
          end

          # false only when OpenRouter says the balance is gone; nil when it cannot say.
          # The measured balance rides beside the answer for the prompt's
          # credit_balance; only a reply carrying both numbers is a measurement.
          def probe_openrouter_credits
            @credit_probe_at = monotonic_now
            key = ENV["OPENROUTER_API_KEY"].to_s
            return if key.empty?

            data = openrouter_credit_data(key)
            return unless data

            total, used = data.values_at("total_credits", "total_usage")
            record_openrouter_balance(total, used)
            total.to_f > used.to_f
          rescue StandardError => e
            record_pool_discovery_error("openrouter_credits", e)
            nil
          end

          def openrouter_credit_data(key)
            body = get_json(CREDITS_URL, headers: { "Authorization" => "Bearer #{key}" }).to_s
            return if body.strip.empty?

            data = JSON.parse(body)
            data = data["data"] if data.is_a?(Hash)
            data if data.is_a?(Hash)
          rescue JSON::ParserError => e
            record_pool_discovery_error("openrouter_credits", e)
            nil
          end

          def record_openrouter_balance(total, used)
            return unless [total, used].all?(Numeric)

            @openrouter_balance = { usd: (total - used).to_f, at: monotonic_now }
          end

          # One probe at a time, and at most once per CREDIT_MAX_AGE_S; with
          # probes off there is no thread to replace and nothing is fetched.
          def refresh_stale_credit_probe
            probes = start_pool_probes
            thread = probes["openrouter_credits"]
            return if thread.nil? || thread.alive?
            return if @credit_probe_at && monotonic_now - @credit_probe_at < CREDIT_MAX_AGE_S

            @credit_probe_at = monotonic_now
            probes["openrouter_credits"] = Thread.new do
              safe_pool_discovery("openrouter_credits") { probe_openrouter_credits }
            end
          end

          def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

          # OpenRouter adds and withdraws :free models every week, and a catalog
          # refreshed by hand once was a month stale, so the free lane offered
          # models that had gone and missed the ones that had come. A day old,
          # it refreshes; live_free_models reads it on the next chain.
          def refresh_provider_catalogs
            require_relative "../../../io/catalog_index"
            index = Master::Io::CatalogIndex.new(db_path: Master::Io::CatalogIndex::DEFAULT_DB)

            catalog_credentials.each do |source, token|
              next unless index.stale?(source, max_age: CATALOG_MAX_AGE_S)

              begin
                index.refresh(source, token:)
              rescue StandardError => e
                record_pool_discovery_error("#{source}_catalog_refresh", e)
              end
            end
            refresh_model_registry
            nil
          end

          # RubyLLM's registry answers context windows, modalities and prices, and
          # a day old it refreshes from rubyllm.com/models.json (the copy the gem
          # ships) and each configured provider's own list. Its models.dev builder
          # is never called: AGENTS.md refuses a models.dev scrape.
          def refresh_model_registry
            return unless defined?(::RubyLLM)

            file = ::RubyLLM.config.model_registry_file
            return if File.file?(file) && Time.now - File.mtime(file) < CATALOG_MAX_AGE_S

            ::RubyLLM.models.refresh
          rescue StandardError => e
            record_pool_discovery_error("model_registry_refresh", e)
            nil
          end

          def catalog_credentials
            {
              "openrouter" => ENV["OPENROUTER_API_KEY"],
              "openai" => ENV["OPENAI_API_KEY"],
              "gemini" => ENV["GEMINI_API_KEY"].to_s.empty? ? ENV["GOOGLE_API_KEY"] : ENV["GEMINI_API_KEY"],
              "deepseek" => ENV["DEEPSEEK_API_KEY"],
              "xai" => ENV["XAI_API_KEY"],
              "mistral" => ENV["MISTRAL_API_KEY"],
            }.select { |_source, token| token && !token.empty? }
          end

          def get_json(url, headers: {}, timeout: PROBE_TIMEOUT_S)
            uri = URI(url)
            request = Net::HTTP::Get.new(uri.request_uri, headers)
            if local_server_uri?(uri)
              # These two configured model servers are explicitly loopback-only
              # and use operator-selected nonstandard ports; they are not public
              # egress targets and therefore do not enter the DNS pin policy.
              http = Net::HTTP.new(uri.hostname, uri.port, nil)
              http.open_timeout = http.read_timeout = timeout
              http.write_timeout = timeout
              response = http.start { |connection| connection.request(request) }
              raise IOError, "local model catalogue response exceeds 1 MB" if response.body.to_s.bytesize > 1_000_000
              return response.body if response.is_a?(Net::HTTPSuccess)

              return
            end

            raise URI::InvalidURIError, "hosted model catalogue requires HTTPS on port 443" unless uri.is_a?(URI::HTTPS) && uri.port == 443

            response = Master::Io::SsrfGuard.request(uri, request, max_bytes: 2_000_000, timeout:)
            response.body if response.is_a?(Net::HTTPSuccess)
          end

          def local_server_uri?(uri)
            return false unless uri.is_a?(URI::HTTP) && uri.userinfo.nil? && uri.fragment.nil?
            return false unless uri.scheme == "http"

            host = uri.hostname.to_s.downcase
            return true if host == "localhost"

            IPAddr.new(host).loopback?
          rescue IPAddr::InvalidAddressError
            false
          end

          def ollama_problem(id)
            return "ollama disabled (set MASTER_OLLAMA_ENABLED=1 to opt in)" unless ollama_enabled?
            return "legacy ollama:cloud ids are not local daemon models" if ollama_cloud_model?(id)

            name = id.sub(%r{\Aollama[:/]}, "")
            installed = ollama_installed_models
            if installed.nil?
              configured = Array(@rules.dig("models", "local")).any? do |row|
                row.is_a?(Hash) && row["id"].to_s == id
              end
              return "ollama unreachable at #{ollama_tags_base_url}" unless configured || @config.model.to_s == id

              # Discovery is inconclusive, not proof that a configured model is
              # missing. Keep the configured local fallback available; report the
              # unreachable daemon only for arbitrary names not in the catalog.
              return
            end
            return "ollama pull #{name}" unless ollama_pulled?(id)
            return if name.end_with?(":cloud", "-cloud")

            ("#{name} needs more memory than this machine has" unless runs_here?(id))
          end

          # Public read: the council's deliberation and the agent both read the
          # local server tier under MASTER_LOCAL_ONLY. It was private, so the
          # candidate list died with NoMethodError and the run's council failed
          # as circuit_open instead of reading what is actually reachable.
          public def local_server_models = local_server_index.keys

          def local_server_index
            return {} unless ENV["MASTER_LOCAL_SERVERS"] == "1"
            return {} if ENV["MASTER_NO_POOL_PROBES"] == "1"

            @local_server_index ||= Array(@rules["local_servers"]).each_with_object({}) do |base, index|
              server_model_ids(base).each { |model| index["local:#{model}"] ||= base }
            end
          end

          def server_model_ids(base)
            body = get_json("#{base.chomp('/')}/models", timeout: SERVER_TIMEOUT_S)
            Array(JSON.parse(body.to_s)["data"]).filter_map { |row| row["id"] }
          rescue StandardError => error
            record_pool_discovery_error("local_server_catalog", error)
            []
          end

          def replicate_models = Array(@rules["replicate_chat"]).map { |slug| "replicate:#{slug}" }

          def replicate_key? = %w[REPLICATE_API_TOKEN REPLICATE_API_KEY].any? { |env| Master.api_key_present?(env) }
        end
      end
    end
  end
end
