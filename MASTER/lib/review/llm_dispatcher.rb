# frozen_string_literal: true

require "ruby_llm"
require "digest"
require "json"
require "timeout"
require_relative "../execution"
require_relative "llm_dispatcher/cli_sender"
require_relative "llm_dispatcher/model_pin"
require_relative "pass_clock"
require_relative "llm_dispatcher/react_loop"
require_relative "llm_dispatcher/ollama_sender"
require_relative "llm_dispatcher/ruby_llm_sender"
require_relative "llm_dispatcher/tool_registry"
require_relative "../io/lane_silence"
require_relative "../io/lane_state"
require_relative "llm_dispatcher/http_sender"
require_relative "../cli/routing/availability_policy"

module Master
  module Review
    class LLMDispatcher
      PassClock = Master::Review::PassClock

      COST_PER_TOKEN = 0.000_015
      CACHE_READ_RATIO = 0.10
      CACHE_WRITE_RATIO = 1.25
      CACHE_WINDOW = 4
      REACT_MAX_STEPS = 8
      MS_PER_SECOND = 1000
      AGY_CLI_TIMEOUT_S = 300
      ProviderRequest = Data.define(:model, :messages, :system, :stream, :image, :temperature, :format, :on_text)
      CLAUDE_RE = /\Aclaude-|anthropic\/claude/i.freeze
      # Capability by id pattern, not ruby_llm's Model::Info#supports_vision? or
      # #function_calling?. The gem's registry carries none of the :free ids
      # MASTER routes to most, and ruby_llm_patch.rb answers an unknown id with a
      # capability-less stand-in, so every free model reads as unable. Vision is
      # Io::LaneSelection.vision?'s answer; tools are TOOL_CAPABLE_RE below.
      LLAMA_NEMOTRON_RE = /llama.*nemotron|nemotron.*llama/i.freeze
      TOOL_CALL_RE = /<tool_call>(.*?)<\/tool_call>/m.freeze
      TOOL_RESULT_ROLE = "user"
      LLM_TOOL_MAP = {
        Io::ReadFile => Io::LLM::ReadFile,
        Io::WriteFile => Io::LLM::WriteFile,
        Io::StrReplace => Io::LLM::StrReplace,
        Io::Tree => Io::LLM::Tree,
        Io::ListDir => Io::LLM::ListDir,
        Io::SearchFiles => Io::LLM::SearchFiles,
        Io::Shell => Io::LLM::Shell,
        Io::WebSearch => Io::LLM::WebSearch,
        Io::HostFiles => Io::LLM::HostFiles,
        Io::WebFetch => Io::LLM::WebFetch,
        Io::ExternalAudit => Io::LLM::ExternalAudit,
        Io::VulCheck => Io::LLM::VulCheck,
        Io::Nmap => Io::LLM::Nmap,
        Io::WebBrowse => Io::LLM::WebBrowse,
        Io::BrowserAgent => Io::LLM::Browser,
        Io::Lovdata => Io::LLM::Lovdata,
        Io::Linguist => Io::LLM::Linguist,
        Io::CodePen => Io::LLM::CodePen,
        Io::Gist => Io::LLM::Gist,
        Io::YoutubeTranscript => Io::LLM::YoutubeTranscript,
        Io::GitHubRepoMiner => Io::LLM::GitHubRepoMiner,
        Io::ArxivResearch => Io::LLM::ArxivResearch,
        Io::PluginObserve => Io::LLM::PluginObserve,
        Io::AssistantTasks => Io::LLM::AssistantTasks,
        Io::CapabilityCatalog => Io::LLM::CapabilityCatalog,
        Io::AskLlm => Io::LLM::AskLlm,
        Io::GitContext => Io::LLM::GitContext,
        Io::AstEdit => Io::LLM::AstEdit,
        Io::SearchKnowledge => Io::LLM::SearchKnowledge,
        Io::FeedbackRecord => Io::LLM::FeedbackRecord,
        Io::MemoryRecord => Io::LLM::MemoryRecord,
        Io::SubdomainOrchestrator => Io::LLM::SubdomainOrchestrator,
        Io::DynamicHttp => Io::LLM::DynamicHttp,
      }.freeze

      def self.build_tool_capable_re
        prefixes = Master.models_config.fetch("tool_capable_prefixes", [])
        escaped = prefixes.map { |p| Regexp.escape(p) }
        Regexp.new("\\A(?:#{escaped.join("|")})(?:[:\\/@\\-.].+)?\\z", Regexp::IGNORECASE).freeze
      end

      TOOL_CAPABLE_RE = build_tool_capable_re.freeze

      # The local tier's settings, read here with the rest of models.yml rather
      # than by the sender: one reader per data file.
      def self.ollama_settings
        @ollama_settings ||= Master.models_config.fetch("ollama", {})
      end

      # One lookup per model id, held for the process. The registry is 1,170
      # entries parsed from the gem's models.json, and a cost is recorded on
      # every reply. nil means the registry does not carry the model, which the
      # caller reads as "keep the flat rate" rather than as "free".
      def self.model_info(model)
        @model_info ||= {}
        key = model.to_s
        return @model_info[key] if @model_info.key?(key)

        @model_info[key] = begin
          RubyLLM.models.find(key)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "LLMDispatcher.model_info(#{key})")
          nil
        end
      end

      include CliSender
      include ReactLoop
      include OllamaSender
      include RubyLLMSender
      include ToolRegistry
      include ProviderFailure
      include HttpSender

      def initialize(deps:, system_prompt:)
        @config, @cache, @circuit_breaker = deps.config, deps.cache, deps.circuit_breaker
        @tools, @bus, @system_prompt_proc = deps.tools, deps.bus, system_prompt
        @model_router = deps.model_router
        @availability = Master::CLI::Routing::AvailabilityPolicy.new(root: Master::ROOT)
        @session = deps.session
        @browser_broker = deps.respond_to?(:browser_broker) ? deps.browser_broker : nil
        @tool_registry = load_tool_registry
      end

      # Every LLM call in the tree arrives here — ideation, the council, the
      # semantic rules, the fix loop. With no provider key each one fails slowly
      # somewhere below, so a /fix reading sat at "crit0 deliberation" for ten
      # minutes and printed nothing. One refusal, at the one door.
      #
      # format is a JSON schema a caller needs the reply to obey. The local tier
      # enforces it while decoding; the other providers ignore it, and the
      # caller's parser stays the backstop.
      def send_with_cache(selected_model, messages, system: nil, stream: false, image: nil, temperature: nil, format: nil,
                          local_only: false, &blk)
        call_started = false
        completed_result = nil
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        local_only ||= Master::Io::LaneState.local_only? || Fiber[:master_fresh_semantic] == true
        selected_model = answering_model(selected_model, image) unless local_only
        refusal = local_only_refusal(selected_model, required: true) if local_only
        refusal ||= refusal_before_send(selected_model)
        return refusal if refusal

        if local_only && image_present?(image) && !local_server_model?(selected_model)
          return Result.err("source review requires a loopback vision server for images", category: :inconclusive)
        end

        call_started = true
        @bus&.publish("llm:send", model: selected_model)
        Io::LaneSelection.note_use(selected_model, Fiber[:master_operation])
        detail_capture = Master::Trace::Dmesg.detail_enabled?
        streamed_detail = +""
        streamed_bytes = 0
        last_progress = started
        stream_started = false
        first_token_latency_ms = nil
        provider_started = nil
        stream_handler = if stream && blk
          lambda do |chunk|
            chunk_bytes = chunk.to_s.bytesize
            streamed_bytes += chunk_bytes
            if chunk_bytes.positive? && !stream_started
              stream_started = true
              @bus&.publish("llm:stream_started", model: selected_model)
              first_token_latency_ms = elapsed_ms(provider_started) if provider_started
            end
            last_progress = Process.clock_gettime(Process::CLOCK_MONOTONIC) if chunk_bytes.positive?
            if detail_capture && streamed_detail.bytesize < 2_000
              remaining = 2_000 - streamed_detail.bytesize
              streamed_detail << chunk.to_s.byteslice(0, remaining).to_s
            end
            blk.call(chunk)
          end
        else
          blk
        end
        cache_key = cache_key_for(messages.last[:content], messages[0...-1], selected_model, system, temperature)
        result = breaker_for(selected_model).call(estimate_cost(messages.last[:content], selected_model)) do
          with_progress_deadline(selected_model, stream:, progress: -> { last_progress }) do
            request = lambda do
              provider_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
              send_llm_request(selected_model, messages, system:, stream:, image:, temperature:, format:, local_only:, &stream_handler)
            end
            if Fiber[:master_fresh_semantic]
              request.call
            else
              @cache.fetch(cache_key, selected_model, &request)
            end
          end
        end
        settled = settle(result, selected_model, started, streamed_bytes:)
        if first_token_latency_ms && Result.wrap(settled).ok?
          record_first_token_latency(selected_model, first_token_latency_ms)
        end
        completed_result = settled
        if detail_capture
          response = if stream
            streamed_detail
          elsif settled.respond_to?(:value)
            settled.value.to_s
          elsif settled.respond_to?(:message)
            settled.message.to_s
          else
            settled.to_s
          end
          Master::Trace::Dmesg.detail("llm", "response: #{response}")
          Master::Trace::Dmesg.detail(
            "llm", "latency=#{elapsed_ms(started)}ms response_bytes=#{response.bytesize}",
          )
        end
        settled
      rescue Io::CircuitBreaker::CircuitError => err
        record_provider_outcome(selected_model, err.category, latency_ms: elapsed_ms(started), error: err.message)
        completed_result = Result.err(redact_secrets(err.message), category: err.category)
      rescue Timeout::Error
        # Every dispatcher deadline is actionable, not just council deadlines:
        # park the lane and record a timeout so fallback does not ask it again.
        completed_result = call_deadline_exceeded(selected_model, started)
      rescue StandardError => err
        if completed_result
          # The model has already settled. A later detail/formatting fault must
          # not overwrite its answer or turn its successful provider outcome
          # into a second failed attempt.
          Master::Ground::Swallow.log(err, context: "LLMDispatcher.after_settle", severity: :load_bearing)
          completed_result
        else
          # Provider adapters execute inside CircuitBreaker#execute_with_tracking,
          # which converts their failures to typed Result errors. An exception
          # escaping this boundary came from MASTER's routing/cache/dispatch
          # machinery; blaming the chosen provider would poison healthy lanes.
          diagnostic = "#{err.class}: #{redact_secrets(err.message.to_s)}"
          completed_result = Result.err("MASTER fault: #{diagnostic}", category: :crash)
        end
      ensure
        # A :crash result deliberately bypasses provider-health accounting.
        # Preserve its typed, redacted diagnosis on the completion event so
        # Dmesg can close the unit without pretending the provider failed.
        if call_started
          begin
            finished = { model: selected_model }
            if completed_result.is_a?(Master::Result::Err) && completed_result.category == :crash
              finished[:status] = :crash
              finished.merge!(Master::Execution::Contract.diagnostic_fields(completed_result.message))
            end
            @bus&.publish("llm:call_finished", **finished)
          rescue StandardError => event_error
            Master::Ground::Swallow.log(event_error, context: "LLMDispatcher.call_finished", model: selected_model.to_s)
          end
        end
      end

      def agy_model?(model_id) = Io::ModelId.agy?(model_id)
      def web_chat_model?(model_id) = Io::ModelId.web_chat?(model_id)
      def tool_capable?(model_id) = TOOL_CAPABLE_RE.match?(model_id.to_s.downcase)
      def claude_model?(model_id) = CLAUDE_RE.match?(model_id.to_s)

      private

      # Ground::Redactor owns the pattern list. It was copied here verbatim, and
      # a redaction list that exists twice is a list where the next pattern
      # added to one copy leaves the other still printing the key.
      def redact_secrets(text) = Ground::Redactor.text(text)

      # MASTER_MODEL first, then a vision model when an image rides along.
      def answering_model(selected_model, image)
        # The explicit adult-content lane is isolated from global model pins;
        # its sender rechecks the exact local model opt-in before posting.
        return selected_model if Io::LaneSelection.nsfw_model?(selected_model)

        # A pin is the first choice, not the only one: a pinned lane that is quota-dead
        # or has just failed (parked in the skip cache) yields to the router's lane,
        # so a failover hop is not sent back to the lane that failed.
        # A pin is the only lane unless MASTER_MODEL_STRICT=0 asks for failover: an operator who
        # asked for one model on every lane had a quota-dead Opus hand /fix's repairs to grok-cli
        # mid-run, because the strict switch was a second flag the run had been started without.
        # A per-call pin (MASTER_FIX_VERIFIER_MODEL) is also the operator's, so it still wins.
        return ModelPin.current || forced_model if strict_pin?

        model = [ModelPin.current, forced_model].find { |m| m && Io::LaneState.usable?(m) } || selected_model
        image_present?(image) ? vision_model_for(model) : model
      end

      def strict_pin? = Io::LaneSelection.strict_pin?(ENV) && !forced_model.nil?

      # One model for every lane, for one run. Set MASTER_MODEL and the router's
      # choice is overridden at the single door every request passes through —
      # cheap, default, strong, vision, the council's personas and the fix
      # loop's consensus alike.
      #
      # Deliberately not a config key: a setting that silently redirects every
      # model call belongs to a shell session, not to a file that deploys.
      def forced_model
        value = ENV["MASTER_MODEL"].to_s.strip
        return if value.empty?

        # Once per process: every lane builds its own dispatcher, and a flag on
        # each printed the line eight times before the first reply.
        Master::Trace::Dmesg.once("master0", "MASTER_MODEL forces #{value} on every lane")
        value
      end

      def vision_capable?(model_id) = Io::LaneSelection.vision?(model_id)

      # The dispatcher's deadline is tightened inside a council and for every
      # free-tier completion. A small probe cannot predict the cost of a large prompt.
      def call_deadline_for(model)
        deadline = PassClock.call_deadline(@availability.dispatch_deadline_s)
        return deadline unless Io::LaneSelection.kind(model) == :free

        [deadline, Io::LaneSelection.free_call_timeout_s].min
      end

      # A streaming reply is alive when it keeps producing bytes. Keep the
      # ordinary cap for a silent/non-streaming call, but turn it into an idle
      # deadline for streams so a useful long answer is not mistaken for a hang.
      # The enclosing /fix run budget is still the absolute operation ceiling.
      def with_progress_deadline(model, stream:, progress:)
        timeout = call_deadline_for(model)
        return Timeout.timeout(timeout) { yield } unless stream

        caller = Thread.current
        stopped = false
        state_lock = Mutex.new
        deadline = { timeout:, progress:, state_lock:, stopped: -> { stopped } }
        watchdog = stream_progress_watchdog(caller, deadline)
        yield
      ensure
        state_lock&.synchronize { stopped = true }
        watchdog&.join(1)
      end

      def stream_progress_watchdog(caller, deadline)
        Thread.new do
          loop do

            sleep 0.25
            state = stream_progress_state(deadline)
            break if state[:stopped]

            caller.raise(Timeout::Error) if state[:expired]
          end
        end
      end

      def stream_progress_state(deadline)
        deadline[:state_lock].synchronize do
          stopped = deadline[:stopped].call
          elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - deadline[:progress].call
          { stopped:, expired: !stopped && elapsed >= deadline[:timeout] }
        end
      end

      # A call past its hard deadline is parked for the cool-off and recorded as a
      # provider timeout. Subsequent requests can move to the next available lane.
      def call_deadline_exceeded(model, started)
        seconds = elapsed_ms(started) / 1000
        lane = Io::LaneSilence.lane_of(model)
        Io::LaneSilence.silence(lane, reason: "no answer in #{seconds}s")
        record_provider_outcome(model, :timeout, latency_ms: elapsed_ms(started), error: "deadline")
        unit = PassClock.active? ? "council0" : "llm0"
        cooloff = Io::LaneSilence::SILENCE_COOLOFF_S / 60
        Master::Trace::Dmesg.status(unit,
                                    "#{model} gave no answer in #{seconds}s; #{lane} is skipped for #{cooloff} minutes") if
          Master::Trace::Dmesg.trace?
        Result.err("#{model} exceeded its #{call_deadline_for(model)}s call deadline", category: :timeout)
      end

      # A billing or rate-limit refusal cannot succeed on an in-place retry,
      # and :llm_call_failure is not in fallback_policy.on — classified as
      # :budget / :rate_limit, the chain and the single-shot hop walk on.
      def classified_call_failure(err)
        native_category = ruby_llm_error_category(err)
        if native_category
          category = native_category == :auth_error && !Master.any_api_key_present? ? :no_api_key : native_category
          return Result.err(redact_secrets(err.message.to_s), category:)
        end

        return Result.err(redact_secrets(err.message.to_s), category: :offline) if offline_error?(err)
        return Result.err(key_refusal(err), category: :no_api_key) if missing_key_error?(err)
        return Result.err(redact_secrets(err.message.to_s), category: :budget) if billing_error?(err)
        return Result.err(redact_secrets(err.message.to_s), category: :rate_limit) if rate_limit_error?(err)
        return Result.err(redact_secrets(err.message.to_s), category: :invalid_request) if invalid_request_error?(err)
        return Result.err(redact_secrets(err.message.to_s), category: :budget) if
          Io::LaneReply.read(err.message)&.kind == :spent

        Result.err(redact_secrets(err.message.to_s), category: :llm_call_failure)
      end

      # The two conditions that stop a call before it is made: every lane gone
      # quiet, and this model unreachable. Both answer :no_api_key, which callers
      # treat as permanent and skip rather than retry.
      def refusal_before_send(selected_model)
        return Result.err(PassClock.refusal, category: :timeout) if PassClock.expired?

        rejected = fix_lane_refusal(selected_model)
        return rejected if rejected

        down = Io::LaneState.verdict(selected_model, sources: Io::LaneState::DOWN)
        return Result.err(down.reason, category: :no_api_key) unless down.usable?

        reason = forced_lane_unavailable(selected_model)
        return Result.err(reason[:message], category: reason[:category]) if reason

        return if Master.llm_reachable?(selected_model)

        Result.err(Master.no_api_key_message, category: :no_api_key)
      end

      def local_only_refusal(model, required: false)
        return unless required || Master::Io::LaneState.local_only?
        return if local_model_id?(model)

        Result.err("local-only mode rejects non-local model #{model}", category: :offline)
      end

      def fix_lane_refusal(model)
        return if Io::LaneState.fix_lane_allowed?(model)

        Result.err("/fix lane allowlist rejects #{model}", category: :offline)
      end

      def local_model_id?(model)
        (local_server_model?(model) || ollama_model?(model)) && Io::LaneHealth.local_model?(model)
      end

      def forced_lane_unavailable(model)
        return unless @model_router&.respond_to?(:unreachable_reason)

        id = model.to_s
        return unless Io::ModelId.local?(id)

        reason = @model_router.unreachable_reason(id, wait: false)
        return if reason.to_s.empty? || reason.to_s.start_with?("checking ")

        return revive_local_daemon(model, reason) if reason.start_with?("ollama unreachable")

        category =
          if reason.start_with?("ollama pull")
            :model_missing
          else
            :provider_error
          end
        { message: reason, category: }
      rescue StandardError => e
        @bus&.publish("llm:preflight_error", model:, error_class: e.class.name, **Master::Execution::Contract.diagnostic_fields(e.message))
        nil
      end

      # A local daemon that is down is started once; if it stays down the lane is
      # dead for a minute, so failover does not ask it again on every call.
      def revive_local_daemon(model, reason)
        outcome = Io::LaneHealth.ensure_ollama(base: ollama_base_url)
        return if %i[started up].include?(outcome.state)

        Io::LaneQuota.note(model, reason)
        { message: "#{reason}; #{outcome.message}", category: :offline }
      end

      # The circuit breaker returns provider failures as Err(:provider_error)
      # rather than raising, so send_with_cache's rescue never sees them — and
      # :provider_error is deliberately not failover-eligible (a transient 5xx
      # wants in-place retry). Billing and rate refusals are not transient;
      # measured 2026-08-20: an out-of-credit call arrives here as
      # :provider_error and no lane ever walked.
      #
      # The model is stamped after MASTER_MODEL and the vision swap, so it names
      # the model that was actually asked rather than the one the caller passed.
      def settle(result, selected_model, started, streamed_bytes: 0)
        # MASTER's own fault says nothing about the lane, so it is neither silenced nor scored.
        return result if result.is_a?(Master::Result::Err) && result.category == :crash

        result = classify_empty_reply(result, streamed_bytes:)
        result = reclassify_provider_error(result, model: selected_model)
        # A ReAct protocol rejection is a task failure, not a transport failure:
        # the provider answered, so health and latency accounting must record
        # that answer even though the caller still receives the protocol error.
        react_protocol_failure = result.is_a?(Master::Result::Err) &&
                                 result.message.to_s.start_with?("react: ")
        provider_result = react_protocol_failure ? Master::Result.ok(nil) : result

        note_lane_silence(provider_result, selected_model)
        record_provider_result(model: selected_model, result: provider_result, started:)
        return result if react_protocol_failure

        result.is_a?(Master::Result::Ok) ? result.with_model(selected_model) : result
      end

      # Empty successful replies used to pass the provider gate and become a
      # blank conversational turn. A streamed reply is accepted only when bytes
      # actually reached the stream callback.
      def classify_empty_reply(result, streamed_bytes: 0)
        return result unless result.is_a?(Master::Result::Ok)
        return result unless result.value.is_a?(String) && result.value.strip.empty?
        return result if streamed_bytes.to_i.positive?

        Master::Result.err("provider returned an empty reply", category: :llm_failure)
      end

      # With no key at all, the setup message. With a key the provider refused,
      # its own words: "not wired to any LLM" read false while OpenRouter answered.
      # One line when the last lane goes quiet, so the operator learns it once
      # rather than reading it two hundred times.
      def note_lane_silence(result, model)
        outcome = Result.wrap(result)
        failure = outcome.ok? ? nil : outcome.message.to_s
        Io::LaneQuota.note(model, failure) if failure
        # A permanent model-level refusal (a decision-only model asked to chat,
        # an unknown model id) is not a lane fault: counting it silences every
        # healthy sibling on the provider for five minutes, and the model stays
        # in the catalogue to fail again. ollama_cloud:clef:27b, 2026-11-23.
        return if failure && %i[invalid_request model_missing].include?(outcome.category)

        lane = Io::LaneSilence.lane_of(model)
        return silence_local_runtime(lane, failure) if failure && local_runtime_failure?(model, failure)
        return unless Io::LaneSilence.record(failure.nil?, lane, reason: failure)

        Master::Trace::Dmesg.once("llm0-#{lane}", Io::LaneSilence.message(lane)) if Master::Trace::Dmesg.trace?
        @bus&.publish("llm:lanes_silent", lane:, after: Io::LaneSilence::SILENT_AFTER)
      end

      def silence_local_runtime(lane, failure)
        cooloff = Io::LaneSilence::SILENCE_COOLOFF_S
        Io::LaneSilence.silence(lane, reason: failure)
        last = failure.lines.first.to_s.strip[0, 160]
        Master::Trace::Dmesg.once("llm0-#{lane}",
                                  "#{lane} local runtime failed; skipped for #{cooloff / 60} minutes (last: #{last})") if
          Master::Trace::Dmesg.trace?
        @bus&.publish("llm:lanes_silent", lane:, after: cooloff, reason: :local_runtime_failure)
      end

      # One local runner crash affects every model using its daemon until it recovers.
      def local_runtime_failure?(model, message)
        return false unless Io::ModelId.local?(model)

        message.to_s.match?(/llama-server process has terminated|failed to create (?:shared )?library|model runner.*(?:terminated|crashed|exited)|runner process.*(?:terminated|crashed|exited)/i)
      end

      def key_refusal(err)
        return Master.no_api_key_message unless Master.any_api_key_present?

        "key refused: #{redact_secrets(err.message.to_s)}"
      end

      def reclassify_provider_error(result, model: nil)
        return result unless result.is_a?(Master::Result::Err) && result.category == :provider_error
        # A crashed local model runner is not a transient 5xx: retrying the
        # same runner cannot create its missing native library. Classify it as
        # offline so failover skips the lane instead of spending retry delays.
        return Master::Result.err(result.message, category: :offline) if model && local_runtime_failure?(model, result.message)
        return Master::Result.err(result.message, category: :offline) if offline_error?(result)
        return Master::Result.err(result.message, category: :auth_error) if Io::LaneReply.read(result.message)&.kind == :auth
        return Master::Result.err(result.message, category: :budget) if billing_error?(result)
        return Master::Result.err(result.message, category: :rate_limit) if rate_limit_error?(result)
        return Master::Result.err(result.message, category: :invalid_request) if invalid_request_error?(result)
        return Master::Result.err(result.message, category: :budget) if
          Io::LaneReply.read(result.message)&.kind == :spent

        result
      end

      def image_present?(image)
        return false if image.nil?
        return !image.empty? if image.respond_to?(:empty?)
        image != ""
      end

      def vision_model_for(current)
        return current unless @model_router&.respond_to?(:best_vision_model)

        @model_router.best_vision_model || current
      end

      def system_prompt
        result = @system_prompt_proc.call
        return result unless result.is_a?(Hash)
        [result[:static], result[:dynamic]].compact.join("\n\n").then { |s| s.empty? ? nil : s }
      end

      def send_llm_request(selected_model, messages, system: nil, stream: false, image: nil, temperature: nil, format: nil,
                           local_only: false, &blk)
        sys = system || system_prompt
        # The Redactor used to stand only on the log and persistence paths; the
        # outbound provider call was the one path it never covered, so content
        # that legitimately entered prompt context went to providers verbatim.
        # Prompt context routinely quotes the repository the agent runs in, and
        # a secret that reached a prompt would reach the provider verbatim.
        # Every lane branches below this point, so redacting here covers all of
        # them. The 32+ character alphanumeric run is redacted too — a bare git
        # SHA is the accepted collateral, the same trade the persistence path
        # already makes.
        messages = redact_outbound_messages(messages)
        sys = sys.nil? ? nil : Ground::Redactor.text(sys.to_s)
        if local_only
          return send_local_server(selected_model, messages, sys:, temperature:, image:, &blk) if local_server_model?(selected_model)

          return send_ollama(selected_model, messages, sys:, stream:, temperature:, format:, &blk)
        end
        if Master::Trace::Dmesg.detail_enabled?
          prompt = messages.map do |entry|
            role = entry[:role] || entry["role"] || "message"
            content = entry[:content] || entry["content"]
            body = content.is_a?(String) ? content : "[structured content: #{content.class}]"
            "#{role}: #{body}"
          end.join("\n")
          Master::Trace::Dmesg.detail("llm", "system: #{sys}") unless sys.to_s.empty?
          Master::Trace::Dmesg.detail("llm", "prompt:\n#{prompt}")
          Master::Trace::Dmesg.detail(
            "llm", "model=#{selected_model} stream=#{stream} temperature=#{temperature.inspect}",
          )
        end
        if format.nil? && !Fiber[:master_no_tools] && @tools.any? &&
           !Io::LaneSelection.nsfw_model?(selected_model) &&
           !tool_capable?(selected_model)
          return react_tool_loop(selected_model, messages, sys:, stream:, image:, &blk)
        end

        dispatch_provider(ProviderRequest.new(
          model: selected_model, messages:, system: sys, stream:, image:, temperature:, format:, on_text: blk
        ))
      end

      def dispatch_provider(request)
        if browser_local_lane?(request)
          return Result.err("local provider lanes are unavailable to browser conversations", category: :policy)
        end

        dispatch_special_provider(request) || dispatch_general_provider(request)
      end

      def dispatch_special_provider(request)
        model, messages, sys, stream, = request.deconstruct
        return send_agy_cli(model.delete_prefix("agy:"), messages, sys:, stream:, &request.on_text) if agy_model?(model)
        return send_web_chat(model.delete_prefix("web-chat:"), messages, sys:) if web_chat_model?(model)
        return unless cli_lane_model?(model)

        send_cli_lane(CliInput.new(selected_model: model, messages:, sys:, stream:, on_text: request.on_text))
      end

      def dispatch_general_provider(request)
        model, messages, sys, stream, image, temperature, format, on_text = request.deconstruct
        return send_local_server(model, messages, sys:, temperature:, image:, &on_text) if local_server_model?(model)
        return send_hosted(model, messages, sys:, temperature:, image:, &on_text) if hosted_lane?(model)
        return send_replicate_chat(model, messages, sys:) if replicate_chat_model?(model)
        return send_ollama(model, messages, sys:, stream:, temperature:, format:, &on_text) if ollama_model?(model)

        send_ruby_llm_with_manual_tool_fallback(model, messages, sys:, stream:, image:, temperature:, format:, &on_text)
      end

      def browser_local_lane?(request)
        return false unless Fiber[:master_web] == true

        agy_model?(request.model) || web_chat_model?(request.model) || cli_lane_model?(request.model)
      end

      # Message rows are {role:, content:} hashes. Only String content is
      # redacted: a structured content payload (content blocks a lane builds
      # for itself) passes through untouched rather than being flattened by
      # #to_s, and a row a lane adds for its own bookkeeping rides along
      # unchanged. Redaction never mutates the caller's array: a frozen entry
      # or a frozen array stays readable by whoever handed it over, and what
      # leaves is a fresh copy.
      def redact_outbound_messages(messages)
        messages.map do |entry|
          next entry unless entry.is_a?(Hash) && entry[:content].is_a?(String)

          entry.merge(content: Ground::Redactor.text(entry[:content]))
        end
      end

      def send_web_chat(provider, messages, sys:)
        Result.ok(Io::WebChat.call(provider:, prompt: text_prompt_for(messages), system: sys,
                                   broker: @browser_broker))
      rescue StandardError => e
        category = Io::WebChat.failure_category(e)
        Result.err("web-chat: #{e.message}", category:)
      end

      def breaker_for(model_id)
        @circuit_breaker.respond_to?(:for) ? @circuit_breaker.for(model_id) : @circuit_breaker
      end

      # system must be part of the key: two calls can share the same message
      # text (e.g. Enhance's ask_once and the real turn's chat both receive
      # the identical user message) but mean entirely different requests
      # under different instructions — omitting it let one call's cached
      # completion serve back as the other's answer.
      def cache_key_for(message, context, model = nil, system = nil, temperature = nil)
        parts = model ? "#{model}\n#{message}" : message
        parts = "#{parts}\nsys:#{system}" if system
        parts = "#{parts}\ntemp:#{temperature}" if temperature
        return Digest::SHA256.hexdigest(parts) if context.empty?
        window = context.last(CACHE_WINDOW).map { |msg| "#{msg[:role]}:#{msg[:content]}" }.join("\n")
        Digest::SHA256.hexdigest("#{parts}\n#{window}")
      end

      # Signed-in command-line lanes are quota-metered rather than billed per API call.
      # Keyless, free-tier and local lanes bill nothing per call either, so the
      # token-dollar guess is real only for metered remote lanes. Guessing $1.15
      # against a $0 lane parked kilo and ovh on 2026-11-16 ("single call
      # $1.1541 exceeds max_per_file $1.0") while no keyed lane existed, and the
      # /fix model phase stalled with every lane "offline" although the free
      # lanes were healthy. The session budget keeps metering what spends money;
      # max_per_file still refuses outsized calls on metered lanes.
      def estimate_cost(prompt, model = nil)
        return 0.0 if model && cli_lane_model?(model)
        return 0.0 if model && unmetered_lane?(model)

        Master::Trace::Session.estimate_tokens(prompt) * COST_PER_TOKEN
      end

      # A lane the dollar estimate does not describe: local compute, a keyless
      # gateway, a free-tier id or the local-uncensored lane. Io::LaneSelection
      # owns the classification; the dispatcher does not keep a second list.
      def unmetered_lane?(model)
        !%i[remote paid_tail].include?(Io::LaneSelection.kind(model))
      end

      def elapsed_ms(started)
        return 0 unless started
        ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * MS_PER_SECOND).round
      end

      def record_first_token_latency(model, latency_ms)
        return unless @model_router&.respond_to?(:record_first_token)

        @model_router.record_first_token(model:, latency_ms:)
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "LLMDispatcher.record_first_token", model: model.to_s)
      end
      def record_provider_result(model:, result:, started:)
        latency_ms = elapsed_ms(started)
        if Result.wrap(result).ok?
          record_provider_outcome(model, :success, latency_ms:)
        else
          record_provider_outcome(model, failure_status(result), latency_ms:,
                                  error: result.respond_to?(:message) ? result.message : result.to_s)
        end
      end

      def failure_status(result)
        cat = result.respond_to?(:category) ? result.category : :provider_error
        case cat
        when :rate_limit then :rate_limit
        when :timeout then :timeout
        when :budget, :exhausted then :quota_exceeded
        when :provider_error then :provider_error
        when :model_missing then :model_missing
        else :failure
        end
      end

      def record_provider_outcome(model, status, latency_ms: nil, error: nil)
        # Every model call in the tree passes here, so this is the one place a
        # provider limit can be observed to have lifted. A paid call that came
        # back is the only evidence that matters; the check re-probes on its own
        # backoff and this is what closes the loop when the probe succeeds.
        if status == :success
          Io::ModelQuota.record(model)
          record_free_catalog_latency(model, latency_ms)
          Io::QuotaCheck.clear!
          Io::ModelSkipCache.succeeded!(model)
          # A verified OpenRouter answer proves the shared credential works
          # again; clear only its credential hold, never vendor quota state.
          Io::LaneQuota.revive(Io::LaneQuota::OPENROUTER_AUTH_LANE) if Io::LaneQuota.openrouter_model?(model)
        else
          park = Io::ModelSkipCache::INCAPABLE_PARK_MS if status == :invalid_request && Io::LaneReply.incapable?(error)
          Io::ModelSkipCache.skip!(model, reason: error || status.to_s, category: status, for_ms: park)
        end
        # Process-local free-floor counting: the pass-0 child's outcomes never
        # reach the parent's RunPulse, so LaneSelection counts for itself.
        Io::LaneSelection.note_provider_outcome(model, status)
        @model_router&.record_provider_outcome(model:, status:, latency_ms:, error:)
        @bus&.publish(
          "llm:provider_outcome",
          model:, status:, latency_ms:,
          **Master::Execution::Contract.diagnostic_fields(error)
        )
      rescue StandardError => e
        @bus&.publish(
          "provider_health:record_error",
          model:,
          **Master::Execution::Contract.diagnostic_fields(e.message),
        )
      end

      # A successful free call is the measured answer time the free-lane
      # ranking wants; the catalog keeps it for the next process. A paid call
      # carries no free_latency row, and a missing catalog file is not an
      # error - the measurement simply has nowhere to land.
      def record_free_catalog_latency(model, latency_ms)
        return unless latency_ms.is_a?(Numeric) && latency_ms.positive?
        return unless Io::LaneSelection.kind(model) == :free

        require_relative "../io/catalog_index"
        db = Io::CatalogIndex::DEFAULT_DB
        return unless File.file?(db)

        Io::CatalogIndex.new(db_path: db).record_free_latency(
          source: "openrouter", id: model.to_s, seconds: latency_ms / 1000.0
        )
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "LLMDispatcher.record_free_catalog_latency", model: model.to_s)
      end

    end
  end
end
