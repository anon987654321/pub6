# frozen_string_literal: true

require "digest"
require "json"
require "yaml"

module Master
  # What the runtime observed about one inference call. The record carries
  # identities and counts, never prompt text, credentials or provider bodies.
  # Unavailable metadata stays nil; a measured zero stays zero.
  module Provenance
    SCHEMA = YAML.safe_load_file(File.expand_path("../../data/receipt_schema.yml", __dir__)).fetch("provenance").freeze
    ROLES = SCHEMA.fetch("roles").freeze
    STATUSES = SCHEMA.fetch("statuses").freeze
    ROUTES = SCHEMA.fetch("routes").freeze
    REQUIRED = SCHEMA.fetch("required").map(&:to_s).freeze
    OPTIONAL = SCHEMA.fetch("optional").map(&:to_s).freeze
    HEX64 = /\A[0-9a-f]{64}\z/
    COUNTS = %w[input_tokens output_tokens cache_read_tokens cache_write_tokens].freeze

    module_function

    def capture(provider:, system:, history:, reply:, usage:, started:, role: "repair", constitution_digest: nil)
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      counts = token_counts(usage, provider.format)
      record = {
        "provider" => provider.name,
        "model" => provider.model,
        "route" => route(provider),
        "role" => role,
        "prompt_digest" => prompt_digest(system, history),
        "output_digest" => Digest::SHA256.hexdigest(reply.fetch(:text).to_s),
        "metadata_status" => counts.fetch(:metadata_status)
      }
      record["admission"] = provider.admission_status.transform_keys(&:to_s)
      record["constitution_digest"] = constitution_digest if constitution_digest
      record.merge!(counts.except(:metadata_status).transform_keys(&:to_s))
      record["latency_ms"] = ((now - started) * 1000).round
      cost = cost(usage)
      record["cost"] = cost if cost
      record["cost_currency"] = usage["currency"] if cost && usage.is_a?(Hash) && usage["currency"].is_a?(String)
      origin, reason = fallback_of(provider)
      record["fallback_origin"] = origin if origin
      record["fallback_reason"] = reason if reason
      record["evidence_digests"] = []
      record["verification_refs"] = []
      record.compact
    end

    # A provider may know which model it stood in for and why.
    def fallback_of(provider)
      return [] unless provider.respond_to?(:fallback)

      fallback = provider.fallback
      fallback.is_a?(Array) && fallback.size == 2 ? fallback : []
    end

    def token_counts(usage, format)
      return { metadata_status: "unavailable" } unless usage.is_a?(Hash)

      counts = case format
               when :anthropic
                 { input_tokens: usage["input_tokens"], output_tokens: usage["output_tokens"],
                   cache_read_tokens: usage["cache_read_input_tokens"],
                   cache_write_tokens: usage["cache_creation_input_tokens"] }
               else
                 details = usage["prompt_tokens_details"]
                 { input_tokens: usage["prompt_tokens"], output_tokens: usage["completion_tokens"],
                   cache_read_tokens: details.is_a?(Hash) ? details["cached_tokens"] : nil }
               end
      counts.select! { |_, count| count.is_a?(Integer) && count >= 0 }
      measured = counts.size
      expected = format == :anthropic ? 4 : 3
      status = measured.zero? ? "unavailable" : measured == expected ? "measured" : "partial"
      counts.merge(metadata_status: status)
    end

    def cost(usage)
      value = usage.is_a?(Hash) ? (usage["cost"] || usage["cost_usd"]) : nil
      return unless value.is_a?(Numeric) && value.finite? && value >= 0

      value
    end

    def route(provider)
      case provider.name
      when "relay" then "relay"
      when "ollama" then "local"
      when "gateway" then "gateway"
      when "oxllm", "freellmapi", "kilo" then "free_gateway"
      else provider.respond_to?(:keyed?) && provider.keyed? ? "remote" : "keyless"
      end
    end

    def prompt_digest(system, history)
      Digest::SHA256.hexdigest(JSON.generate(
        system: system.to_s,
        history: Array(history).map { |message| message.slice(:role, :text, :calls, :name, :result) }
      ))
    end

    def validate!(record)
      raise ArgumentError, "invalid provenance: expected object" unless record.is_a?(Hash)

      record = record.transform_keys(&:to_s)
      record["admission"] = record["admission"].transform_keys(&:to_s) if record["admission"].is_a?(Hash)
      validate_fields!(record)
      validate_scalars!(record)
      validate_optional!(record)
      record
    end

    def validate_fields!(record)
      missing = REQUIRED - record.keys
      unknown = record.keys - REQUIRED - OPTIONAL
      return if missing.empty? && unknown.empty?

      raise ArgumentError, "invalid provenance fields: missing #{missing.join(', ')}; unknown #{unknown.join(', ')}"
    end

    def validate_scalars!(record)
      %w[provider model route role prompt_digest metadata_status].each do |key|
        value = record[key]
        raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(String) && !value.empty?
      end
      raise ArgumentError, "invalid provenance role" unless ROLES.include?(record["role"])
      raise ArgumentError, "invalid provenance route" unless ROUTES.include?(record["route"])
      raise ArgumentError, "invalid provenance metadata status" unless STATUSES.include?(record["metadata_status"])
      validate_digest!("prompt_digest", record["prompt_digest"])
      validate_digest!("constitution_digest", record["constitution_digest"]) if record.key?("constitution_digest")
      validate_digest!("output_digest", record["output_digest"]) if record.key?("output_digest")
      validate_admission!(record.fetch("admission"))
    end

    def validate_optional!(record)
      COUNTS.each { |key| validate_count!(key, record[key]) if record.key?(key) }
      validate_number!("latency_ms", record["latency_ms"]) if record.key?("latency_ms")
      validate_number!("cost", record["cost"]) if record.key?("cost")
      validate_currency!(record["cost_currency"]) if record.key?("cost_currency")
      %w[fallback_origin fallback_reason].each { |key| validate_optional_text!(key, record[key]) if record.key?(key) }
      validate_digest_list!(record["evidence_digests"], "evidence_digests") if record.key?("evidence_digests")
      validate_string_list!(record["verification_refs"], "verification_refs") if record.key?("verification_refs")
      validate_redacted!(record["redacted"]) if record.key?("redacted")
    end

    def validate_currency!(value)
      raise ArgumentError, "invalid provenance cost currency" unless value.is_a?(String) && !value.empty?
    end

    def validate_optional_text!(key, value)
      return if value.nil? || value.is_a?(String) && !value.empty?

      raise ArgumentError, "invalid provenance #{key}"
    end

    def validate_redacted!(value)
      raise ArgumentError, "invalid provenance redacted" unless value == true || value == false
    end

    def record!(ledger, provenance, target:)
      enrich!(provenance, ledger)
      validate!(provenance)
      ledger.record(tool: "inference", target: target, ok: true,
                    before: provenance["prompt_digest"], after: provenance["output_digest"],
                    provenance: provenance)
    end

    # Bind the inference to the observed evidence and verification receipts it
    # followed. Digests only; no output text enters the provenance record.
    def enrich!(provenance, ledger)
      if provenance["evidence_digests"].to_a.empty?
        runs = ledger.receipts.select { |r| r.tool == "run" && r.ok && r.output.is_a?(String) }.last(3)
        provenance["evidence_digests"] = runs.map { |r| Digest::SHA256.hexdigest(r.output) }
      end
      if provenance["verification_refs"].to_a.empty?
        verified = ledger.receipts.select { |r| r.verification && !r.verification.to_s.empty? }.last(3)
        provenance["verification_refs"] = verified.map(&:id)
      end
      provenance
    end

    def stats(receipts)
      rows = receipts.select { |receipt| receipt.respond_to?(:provenance) && receipt.provenance.is_a?(Hash) }
      groups = rows.group_by do |receipt|
        %w[provider model role].map { |key| value(receipt.provenance, key) }
      end
      groups.sort_by { |provider, model, role| [provider, model, role] }.map do |(provider, model, role), calls|
        measured_row({ provider: provider, model: model, role: role, calls: calls.size }, calls)
      end
    end

    # Break the same counts down by the qualified outcome each inference
    # produced: the verification receipts it references, else the writes it
    # changed, else the pass it belongs to. A qualified outcome is one with a
    # verification receipt; unqualified calls fall under :unqualified.
    def outcome_stats(receipts)
      rows = receipts.select { |receipt| receipt.respond_to?(:provenance) && receipt.provenance.is_a?(Hash) }
      outcomes = rows.group_by do |receipt|
        refs = value(receipt.provenance, "verification_refs")
        if refs.is_a?(Array) && !refs.empty?
          refs.first.to_s
        elsif receipt.verification && !receipt.verification.to_s.empty?
          receipt.verification.to_s
        else
          :unqualified
        end
      end
      outcomes.sort_by { |outcome, _| outcome.to_s }.map do |outcome, calls|
        measured_row({ outcome: outcome.to_s, calls: calls.size }, calls)
      end
    end

    # The measured totals every aggregate row carries: measured calls, average
    # latency, the four token counts and the honest cost block, with nil for
    # anything no call measured — unavailable stays absent, never zero.
    def measured_row(head, calls)
      latencies = calls.filter_map { |receipt| value(receipt.provenance, "latency_ms") }
      row = head.merge(
        measured: calls.count { |receipt| value(receipt.provenance, "metadata_status") != "unavailable" },
        avg_latency_ms: latencies.empty? ? nil : (latencies.sum.to_f / latencies.size).round(1),
        input_tokens: sum(calls, "input_tokens"),
        output_tokens: sum(calls, "output_tokens"),
        cache_read_tokens: sum(calls, "cache_read_tokens"),
        cache_write_tokens: sum(calls, "cache_write_tokens"),
        cost_unavailable: calls.count { |call| value(call.provenance, "cost").nil? }
      )
      merge_cost!(row, calls)
      row.compact
    end

    # Measured costs only. A sum exists only when every priced call shares one
    # currency (or none declares one); mixed currencies report themselves
    # instead of collapsing into a number no reader can spend.
    def merge_cost!(row, calls)
      priced = calls.select { |call| value(call.provenance, "cost") }
      return row if priced.empty?

      currencies = priced.filter_map { |call| value(call.provenance, "cost_currency") }.uniq
      if currencies.size > 1 || currencies.size == 1 && priced.size > priced.count { |call| value(call.provenance, "cost_currency") }
        row[:cost_mixed_currencies] = true
      else
        row[:cost] = sum(calls, "cost")
        row[:cost_currency] = currencies.first if currencies.size == 1
      end
      row
    end

    # Cost and latency per accepted repair: the inference receipts each
    # published commit stands for. An accepted repair is a git_push receipt —
    # RepairPublication records it only after the remote tip confirms the
    # commit — and its segment runs from the previous git_push (or the ledger
    # start) to this one. Sums cover measured values only; a call without
    # measured cost counts in cost_unavailable, never as zero, and mixed
    # currencies report themselves instead of collapsing into one sum.
    def accepted_repair_stats(receipts)
      publications = receipts.select { |receipt| receipt.tool == "git_push" }
      boundaries = publications.map { |receipt| receipts.index(receipt) }
      publications.each_with_index.map do |receipt, index|
        start = index.zero? ? 0 : boundaries[index - 1] + 1
        calls = receipts[start...boundaries[index]].select do |candidate|
          candidate.respond_to?(:provenance) && candidate.provenance.is_a?(Hash)
        end
        row = {
          commit: receipt.output.is_a?(String) ? receipt.output : nil,
          calls: calls.size,
          measured: calls.count { |call| value(call.provenance, "metadata_status") != "unavailable" },
          latency_ms: sum(calls, "latency_ms"),
          input_tokens: sum(calls, "input_tokens"),
          output_tokens: sum(calls, "output_tokens"),
          cache_read_tokens: sum(calls, "cache_read_tokens"),
          cache_write_tokens: sum(calls, "cache_write_tokens"),
          cost_unavailable: calls.count { |call| value(call.provenance, "cost").nil? }
        }
        merge_cost!(row, calls)
        row.compact
      end
    end

    def redact!(record)
      record.keys.each { |key| record[key.to_s] = record.delete(key) unless key.is_a?(String) }
      removed = false
      sensitive = %w[prompt system api_key key authorization credentials token]
      record.each_key do |key|
        next unless sensitive.include?(key.to_s.downcase)

        record.delete(key)
        removed = true
      end
      record["redacted"] = true if removed && !record.key?("redacted")
      record
    end

    def validate_digest!(key, value)
      raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(String) && value.match?(HEX64)
    end

    def validate_admission!(admission)
      valid = admission.is_a?(Hash) && admission.keys.map(&:to_s).sort == %w[evidence status] &&
                admission["status"].is_a?(String) && !admission["status"].empty? &&
                admission["evidence"].is_a?(String) && !admission["evidence"].empty?
      raise ArgumentError, "invalid provenance admission" unless valid
    end

    def validate_count!(key, value)
      raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(Integer) && value >= 0
    end

    def validate_number!(key, value)
      raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(Numeric) && value.finite? && value >= 0
    end

    def validate_digest_list!(value, key)
      raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(Array) && value.all? { |digest| digest.is_a?(String) && digest.match?(HEX64) }
    end

    def validate_string_list!(value, key)
      raise ArgumentError, "invalid provenance #{key}" unless value.is_a?(Array) && value.all? { |ref| ref.is_a?(String) && !ref.empty? }
    end

    def sum(calls, key)
      values = calls.filter_map { |receipt| value(receipt.provenance, key) }
      values.empty? ? nil : values.sum
    end

    def value(record, key)
      record[key] || record[key.to_sym]
    end
  end
end
