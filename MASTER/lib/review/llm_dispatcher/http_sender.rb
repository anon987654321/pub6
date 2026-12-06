# frozen_string_literal: true

require "base64"
require "json"
require "net/http"
require "timeout"
require "uri"
require_relative "replicate_sender"
require_relative "../../io/provider_concurrency"
require_relative "../../io/ssrf_guard"

module Master
  module Review
    class LLMDispatcher
      # Two lanes RubyLLM has no provider for, each one POST away: an
      # OpenAI-compatible server on this machine (mistral.rs, LM Studio,
      # llama-server) and Replicate's hosted language models.
      #
      # The lane's own deadlines are split: a short handshake budget (a lane
      # whose connect or TLS phase is dead never gets past it, and the failure
      # falls through to the circuit breaker as a provider failure) and a
      # read-idle budget (each silent socket read must die on its own; a body
      # that keeps delivering never trips it, so a token arriving every few
      # seconds reads for as long as the provider writes).
      module HttpSender
        include ReplicateSender

        OPEN_TIMEOUT_S = 5
        READ_IDLE_TIMEOUT_S = 60
        MAX_RESPONSE_BYTES = 16_000_000

        private

        # Tests substitute their own idle budget; no operator surface. An operator
        # may widen it for a slow gateway: MASTER_LLM_READ_IDLE_S.
        def read_idle_timeout_s
          Integer(ENV.fetch("MASTER_LLM_READ_IDLE_S", READ_IDLE_TIMEOUT_S.to_s), exception: false) || READ_IDLE_TIMEOUT_S
        end

        def local_server_model?(model_id) = Io::ModelId.local_server?(model_id)

        # The router found which server listed the model; the call goes there.
        def send_local_server(selected_model, messages, sys:, temperature: nil, image: nil, &on_text)
          base = @model_router&.local_server_for(selected_model)
          return Result.err("no local server lists #{selected_model}", category: :model_missing) unless base
          return Result.err("local model endpoint must use loopback HTTP", category: :policy) unless Io::LaneHealth.local?(base)

          messages = fit_to_window(selected_model, messages)
          openai_chat(base, selected_model.delete_prefix("local:"), messages, sys:, temperature:, lane: "local server", image:, &on_text)
        end

        # Context-safe degradation: compact the history to the target's window
        # before the POST. Master.context_window answers the configured or
        # registry window and falls back to the 128k default, so a lane whose
        # window is genuinely unknown compacts only a truly enormous history,
        # while a small local bed compacts at its real one.
        def fit_to_window(selected_model, messages)
          Master::CLI::Routing::ModelRouter::ContextBudget.fit(messages, Master.context_window(selected_model))
        end

        def refuses_sensitive?(endpoint, sensitivity)
          !Master::CLI::Routing::ModelRouter::PrivacyPosture.allows?(hosted_posture(endpoint), sensitivity)
        end

        def hosted_posture(endpoint)
          endpoint[:posture] || Master::CLI::Routing::ModelRouter::PrivacyPosture::UNKNOWN
        end

        # A hosted OpenAI-compatible endpoint the router listed in models.yml
        # openai_compatible; the key rides along only when one is set.
        def hosted_lane?(model_id) = !@model_router&.hosted_endpoint_for(model_id).nil?

        def send_hosted(selected_model, messages, sys:, temperature: nil, image: nil, sensitivity: :normal, &on_text)
          endpoint = @model_router.hosted_endpoint_for(selected_model)
          name, model = selected_model.split(":", 2)
          # A request tagged :sensitive rides only lanes whose declared
          # privacy posture allows it (ModelRouter::PrivacyPosture — the
          # local bed is the one `anonymous` lane today). Unknown refuses:
          # "nobody wrote the policy down" is not consent.
          if refuses_sensitive?(endpoint, sensitivity)
            return Result.err(
              "#{name}: privacy posture #{hosted_posture(endpoint)} refuses :sensitive dispatch",
              category: :privacy,
            )
          end
          # FreeOnly is a send-boundary guarantee, not just a discovery rule.
          # HostedEndpoints drops configured keys when building its anonymous
          # index, but KeyRotator resolves keys at call time; without this gate
          # an endpoint with key_env values could silently turn the "free" lane
          # back into a keyed request.
          key = if Master.free_only?
                  nil
                else
                  Io::KeyRotator.active_key_for(name) || endpoint[:key]
                end
          headers = key ? { "Authorization" => "Bearer #{key}" } : {}
          if name == "gateway" && ENV["MASTER_GATEWAY_MODE"] == "oxllm" && endpoint[:base] == "http://127.0.0.1:8080/v1"
            headers["X-Session-Id"] = @session.gateway_affinity_id
          end
          messages = fit_to_window(selected_model, messages)
          request = lambda do
            openai_chat(endpoint[:base], model, messages, sys:, temperature:, headers:,
                        lane: name, fold_system: endpoint[:fold_system] == true, image:, &on_text)
          end
          return request.call unless endpoint[:max_concurrency]

          Io::ProviderConcurrency.with_slot(
            bucket: endpoint[:quota_bucket] || name,
            limit: endpoint[:max_concurrency],
            wait_seconds: endpoint.fetch(:concurrency_wait_seconds, 15),
          ) { request.call }
        rescue Io::ProviderConcurrency::Saturated
          Result.err("#{name}: concurrency budget is saturated; trying the next lane", category: :timeout)
        end

        # The gateway cap is on the system role only (the agent server refuses a
        # system turn over 32 KiB but accepts the same text as a user turn). A
        # system turn that would be refused is delivered as a leading user turn
        # instead, so the lane carries the constitution it could not otherwise.
        def fold_long_system(rows, limit: 32_768)
          head = rows.first
          return rows unless head.is_a?(Hash) && head[:role].to_s == "system"
          return rows if head[:content].to_s.bytesize <= limit

          [{ role: "user", content: head[:content].to_s }] + rows.drop(1)
        end

        def openai_chat(base, model, messages, sys:, temperature:, lane:, headers: {}, fold_system: false, image: nil, &on_text)
          rows = ollama_messages(messages, sys)
          rows = fold_long_system(rows) if fold_system
          rows = with_hosted_image_rows(rows, image) if image
          body = { model:, messages: rows, stream: true }
          body[:temperature] = temperature if temperature
          request = Net::HTTP::Post.new(URI("#{base.chomp('/')}/chat/completions").request_uri,
                                        headers.merge("Content-Type" => "application/json"))
          request.body = JSON.generate(body)
          reply = read_streaming_lane(base, request, lane, &on_text)
          return reply if reply.is_a?(Result)

          Result.ok(reply)
        rescue Errno::ECONNREFUSED, Errno::EHOSTUNREACH, SocketError => e
          Result.err("#{lane} unreachable at #{base}: #{e.message}", category: :provider_error)
        end

        # A hosted lane carries a vision ask the way the OpenAI-compatible
        # shape does: one trailing user row whose content is a typed part
        # array. answering_model swaps in a vision-capable lane before this
        # point, so a lane that cannot read images never receives one. The
        # primary image rides first and its :extra list follows it, matching
        # the attachment order RubyLLMSender and the CLI lane send.
        def with_hosted_image_rows(rows, image)
          last = rows.last
          replace = last.is_a?(Hash) && last[:role] == "user"
          images = [image, *Array(image[:extra]).reject(&:nil?)]
          parts = images.each_with_index.flat_map do |one, index|
            lead = index.zero? ? IMAGE_LEAD : IMAGE_EXTRA_LEAD
            lead = [last[:content], lead].join("\n") if index.zero? && replace
            [{ type: "text", text: lead },
             { type: "image_url", image_url: { url: hosted_image_data_uri(one) } }]
          end
          row = { role: "user", content: parts }
          replace ? rows[...-1] + [row] : rows + [row]
        end

        IMAGE_LEAD = "The image attached to this request belongs to the question above.".freeze
        IMAGE_EXTRA_LEAD = "An additional image attached to this request.".freeze

        def hosted_image_data_uri(image)
          mime = image[:mime].to_s.empty? ? "image/jpeg" : image[:mime]
          data = if !image[:path].to_s.empty? && File.file?(image[:path])
                   Base64.strict_encode64(File.binread(image[:path]))
                 else
                   image[:data].to_s
                 end
          raise ArgumentError, "hosted vision ask has neither an image path nor data" if data.empty?

          "data:#{mime};base64,#{data}"
        end

        # One lane call with its deadlines split: a short handshake budget
        # (connect plus TLS) and a read-idle budget that every silent socket
        # read must meet. The socket stays open while the body assembles, so
        # an answer that keeps delivering reads to the end however long that
        # takes; one that goes silent dies at the idle budget, not sooner.
        # A dead handshake raises and falls through to the circuit breaker's
        # failure accounting.
        def read_streaming_lane(base, request, lane, &on_text)
          uri = URI("#{base.chomp('/')}/chat/completions")
          http = if local_http_uri?(uri)
                   Net::HTTP.new(uri.hostname, uri.port, nil)
                 else
                   unless uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.userinfo.nil? && uri.fragment.nil?
                     raise URI::InvalidURIError, "hosted OpenAI-compatible lane requires HTTPS on port 443"
                   end
                   address = Master::Io::SsrfGuard.pinned_address(uri) or
                     raise SocketError, "refused non-public or unresolvable hosted endpoint: #{uri.host}"
                   Master::Io::SsrfGuard.http_for(uri, address, timeout: OPEN_TIMEOUT_S)
                 end
          http.open_timeout = OPEN_TIMEOUT_S
          http.read_timeout = read_idle_timeout_s
          http.write_timeout = OPEN_TIMEOUT_S
          http.start do |connection|
            # Keep the stream unread until the callback so the parser receives
            # each bounded chunk. A redirect is a response, never an automatic
            # second connection; a follow-up must re-enter this address policy.
            answer = nil
            connection.request(request) do |response|
              unless response.is_a?(Net::HTTPSuccess)
                response.body = bounded_response_body(response)
                return http_lane_error(lane, response)
              end

              answer = if response["Content-Type"].to_s.include?("event-stream")
                         assemble_stream(response, lane, &on_text)
                       else
                         parsed = JSON.parse(bounded_response_body(response))
                         parsed.dig("choices", 0, "message", "content").to_s
                       end
            end
            answer
          end
        rescue Net::ReadTimeout => e
          Result.err("#{lane} went silent longer than #{read_idle_timeout_s}s: #{e.message}", category: :timeout)
        ensure
          begin
            http.finish if http&.started?
          rescue IOError, SystemCallError
            nil
          end
        end

        def local_http_uri?(uri)
          return false unless uri.is_a?(URI::HTTP) && uri.scheme == "http"
          return false unless uri.userinfo.nil? && uri.fragment.nil?

          host = uri.hostname.to_s.downcase
          return true if host == "localhost"

          IPAddr.new(host).loopback?
        rescue IPAddr::InvalidAddressError
          false
        end

        def bounded_response_body(response)
          body = +"".b
          response.read_body do |chunk|
            raise Master::Io::SsrfGuard::ResponseTooLarge, "provider response exceeds #{MAX_RESPONSE_BYTES} bytes" if
              body.bytesize + chunk.bytesize > MAX_RESPONSE_BYTES

            body << chunk
          end
          body
        end

        # SSE deltas as they arrive. An event is the fields up to the next blank
        # line, and the `event:` field names it; a `data:` line that follows
        # `event: ping` is the ping's payload, not the next chat token, so the
        # name has to be carried until the dispatch rather than ignored. Only
        # the unnamed (default `message`) events are the answer.
        def assemble_stream(response, lane)
          content = +""
          tail = +""
          event = nil
          wire_bytes = 0
          response.read_body do |chunk|
            wire_bytes += chunk.bytesize
            raise Master::Io::SsrfGuard::ResponseTooLarge, "provider stream exceeds #{MAX_RESPONSE_BYTES} bytes" if
              wire_bytes > MAX_RESPONSE_BYTES

            tail << chunk
            while (index = tail.index("\n"))
              (line, tail = tail[0...index], tail[(index + 1)..].to_s)
              field, _, value = line.strip.partition(":")
              case field
              when "event" then event = value.strip
              when "data"
                payload = value.strip
                next if payload.empty? || payload == "[DONE]"
                next unless event.nil? || event == "message"

                delta = JSON.parse(payload).dig("choices", 0, "delta", "content")
                next unless delta.is_a?(String) && !delta.empty?

                content << delta
                yield delta if block_given?
              when "" then event = nil # the blank line ends the event
              end
            end
          end
          content
        rescue JSON::ParserError => e
          Result.err("#{lane} sent a malformed stream: #{e.message}", category: :provider_error)
        end

        # A refused key, a spent balance and a busy host are three different
        # moves for the chain, so each gets the category that makes it.
        def http_lane_error(lane, response)
          said = "#{lane} #{response.code}: #{response.body.to_s[0, 300]}"
          retry_after = response.get_fields("Retry-After")&.first if response.respond_to?(:get_fields)
          # Preserve numeric provider cooldown hints in the diagnostic passed to
          # LaneReply/LaneQuota. Ignore HTTP-date values here; never guess a
          # reset interval from an arbitrary date string.
          said += " Retry-After: #{retry_after}" if response.code == "429" && retry_after.to_s.match?(/\A\d+\z/)
          category = { "401" => :no_api_key, "402" => :budget, "404" => :model_missing, "429" => :rate_limit }
                     .fetch(response.code) { response.code.start_with?("4") ? :validation : :provider_error }
          Result.err(said, category:)
        end
      end
    end
  end
end
