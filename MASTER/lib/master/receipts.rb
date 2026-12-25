# frozen_string_literal: true

require "json"
require "time"
require "fileutils"
require "digest"
require "yaml"

module Master
  module ReceiptSchema
    DATA = YAML.safe_load_file(File.expand_path("../../data/evidence.yml", __dir__)).fetch("receipt_schema")
    STATUSES = DATA.fetch("status_values").freeze

    module_function

    # The suite's own summary line, read as measurement. A command that exits
    # zero after skipping cases has not run those cases; callers must not read
    # skips as passes.
    def summarize_tests(output)
      text = output.to_s
      pattern = /(\d+) (?:runs|tests), (\d+) assertions?, (\d+) failures?, (\d+) errors?, (\d+) skips?/
      match = text.match(pattern)
      return {} unless match

      %i[runs assertions failures errors skips].zip(match.captures.map(&:to_i)).to_h
    end

    def validate!(kind, record)
      raise ArgumentError, "invalid #{kind}: expected object" unless record.is_a?(Hash)

      definition = DATA.fetch(kind)
      keys = record.keys.map(&:to_s)
      required = definition.fetch("required")
      missing = required - keys
      unknown = keys - required - definition.fetch("optional")
      unless missing.empty? && unknown.empty?
        raise ArgumentError, "invalid #{kind} fields: missing #{missing.join(', ')}; unknown #{unknown.join(', ')}"
      end
      provenance = record["provenance"] || record[:provenance]
      Provenance.validate!(provenance) if provenance
      record
    end

    def mission!(record)
      validate!("mission", record)
      validate_phase!(record)
      validate_identities!(record) if record.key?("identities")
      validate_pass_budget!(record) if record.key?("pass_limit") || record.key?("passes_started")
      validate_phase_history!(record) if record["phase_history"]
      validate_deferrals!(record) if record.key?("deferrals")
      validate_sequence!(record)
      if record.key?("free_only") && record["free_only"] != true
        raise ArgumentError, "invalid free repair policy"
      end
      if record.key?("superseded_mission") &&
         !record["superseded_mission"].to_s.match?(/\A[0-9a-f]{32}\z/)
        raise ArgumentError, "invalid superseded mission identity"
      end
      record
    end

    def validate_sequence!(record)
      paths = ->(group) { group.is_a?(Array) && group.all? { |path| path.is_a?(String) && !path.empty? } }
      remaining = record.fetch("remaining_groups", [])
      prior = record.fetch("prior_missions", [])
      valid = remaining.is_a?(Array) && remaining.all? { |group| paths.call(group) && !group.empty? } &&
              prior.is_a?(Array) && prior.all? do |row|
                row.is_a?(Hash) && row.keys.sort == %w[args id reason status] &&
                  row["id"].is_a?(String) && row["id"].match?(/\A[0-9a-f]{32}\z/) &&
                  paths.call(row["args"]) && STATUSES.include?(row["status"]) && row["reason"].is_a?(String)
              end
      raise ArgumentError, "invalid repair sequence" unless valid && prior.map { |row| row["id"] }.uniq.size == prior.size
    end

    def validate_deferrals!(record)
      keys = %w[owner reason deferred_at revisited_at]
      valid = record.fetch("deferrals").is_a?(Array) && record.fetch("deferrals").all? do |entry|
        entry.is_a?(Hash) && (entry.keys - keys).empty? &&
          %w[owner reason deferred_at].all? { |key| entry[key].is_a?(String) && !entry[key].empty? } &&
          (entry.key?("revisited_at") ? entry["revisited_at"].is_a?(String) && !entry["revisited_at"].empty? : true)
      end
      raise ArgumentError, "invalid deferral ledger" unless valid
    end

    def mission_phases(mission_type = "repair")
      table = DATA.fetch("mission").fetch("phases_by_type")
      table.fetch(mission_type.to_s) { raise ArgumentError, "unknown mission type: #{mission_type}" }
    end

    def validate_phase!(record)
      kind = record.fetch("mission_type", "repair")
      unless mission_phases(kind).include?(record.fetch("phase")) &&
             (record["status"].nil? || STATUSES.include?(record["status"]))
        raise ArgumentError, "invalid #{kind} checkpoint phase or status"
      end
      if record.key?("constitution_digest") && !record["constitution_digest"].to_s.match?(/\A[0-9a-f]{64}\z/)
        raise ArgumentError, "invalid mission constitution digest"
      end
    end

    def validate_identities!(record)
      identities = record.fetch("identities")
      valid = identities.is_a?(Hash) && identities.all? do |path, digest|
        path.is_a?(String) && (digest.nil? || digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/))
      end
      raise ArgumentError, "invalid repair source identities" unless valid
    end

    def validate_pass_budget!(record)
      limit = record["pass_limit"]
      started = record["passes_started"]
      valid = limit.is_a?(Integer) && limit.positive? && started.is_a?(Integer) && started.between?(0, limit)
      raise ArgumentError, "invalid repair pass budget" unless valid
    end

    def validate_phase_history!(record)
      history = record["phase_history"]
      raise ArgumentError, "invalid repair phase history" unless history.is_a?(Array) && !history.empty?

      history.each { |transition| validate!("phase_transition", transition) }
      phases = mission_phases(record.fetch("mission_type", "repair"))
      linked = history.all? do |entry|
        phases.include?(entry["to"]) && (entry["from"].nil? || phases.include?(entry["from"])) &&
          (entry["status"].nil? || STATUSES.include?(entry["status"]))
      end
      chained = history.each_cons(2).all? { |previous, current| previous["to"] == current["from"] }
      unless linked && chained && history.last.fetch("to") == record.fetch("phase")
        raise ArgumentError, "invalid repair phase history chain"
      end
    end
  end

  # Evidence the runtime observes itself. The model never writes a receipt.
  Receipt = Struct.new(*ReceiptSchema::DATA.fetch("receipt").fetch("fields").map(&:to_sym), keyword_init: true) do
    def write? = %w[write edit remove].include?(tool) && ok && before != after
    def run? = tool == "run"
    def passed_run? = run? && ok && self.exit == 0
    def observation? = ok && %w[read list search run].include?(tool)

    # Derived from observed receipts, not a second copy of their content.
    def review_evidence
      if ok && tool == "read" && before.to_s.match?(/\A[0-9a-f]{64}\z/)
        { evidence_class: "full_source_read_receipt", evidence: { receipt: id, sha256: before } }
      elsif verification == "test_suite" && run? && exit.is_a?(Integer) && output.is_a?(String)
        { evidence_class: "test_suite_receipt", evidence: { receipt: id, tests: target, exit: self.exit, ok: ok, output_sha256: Digest::SHA256.hexdigest(output) } }
      elsif tool == "sandbox_probe" && output.is_a?(String)
        { evidence_class: "sandbox_probe", evidence: { receipt: id } }
      end
    end

    # A suite that skipped cases did not pass those cases. The count comes from
    # the command's own summary line, never from the exit status alone.
    def skipped?
      counts = ReceiptSchema.summarize_tests(output)
      run? && ok && counts.fetch(:skips, 0).positive?
    end
  end

  class Ledger
    attr_reader :receipts

    def initialize(dir: nil, resume: false, read_only: false, command: nil, env: nil)
      @receipts = []
      @read_only = read_only
      @mutex = Mutex.new
      @command = command
      @env = env
      @path = dir && File.join(File.expand_path(dir), "receipts.jsonl")
      if @path
        FileUtils.mkdir_p(File.dirname(@path), mode: 0o700) unless read_only
        dirname = File.dirname(@path)
        if File.directory?(dirname)
          stat = File.lstat(dirname)
          unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
            raise ArgumentError, "receipt state directory must be private"
          end
        end
      end
      @durable = resume
      load_receipts if @path && File.exist?(@path) && (read_only || resume)
    end

    def record(**fields)
      raise ArgumentError, "receipt journal is read-only" if @read_only

      fields[:command] ||= @command if @command
      fields[:env] ||= @env if @env

      # Serialize both in-memory collection changes and the durable append.
      # The process lock makes the ID read and append one transaction, so two
      # workers cannot allocate the same rN. The thread-local stamp hands the
      # recording thread its own receipt: a parallel worker reads its proof
      # without racing another worker's append through the shared array.
      @mutex.synchronize do
        Thread.handle_interrupt(Interrupt => :never) do
          receipt = @path ? append_receipt(**fields) : memory_receipt(**fields)
          @receipts << receipt unless receipt.equal?(@receipts.last)
          Thread.current[:master_last_recorded] = receipt
          receipt
        end
      end
    end

    def memory_receipt(**fields)
      build_receipt("r#{@receipts.size + 1}", **fields)
    end

    def append_receipt(**fields)
      with_private_file(File::RDWR | File::CREAT) do |file|
        file.flock(File::LOCK_EX)
        existing = parse_receipts(file)
        receipt = build_receipt("r#{existing.size + 1}", **fields)
        file.seek(0, IO::SEEK_END)
        file.puts(JSON.generate(receipt.to_h))
        file.flush
        file.fsync if @durable
        @receipts = existing
        receipt
      end
    end

    def build_receipt(id, **fields)
      receipt = Receipt.new(id: id, at: Time.now.utc.iso8601, **fields)
      ReceiptSchema.validate!("receipt", receipt.to_h)
      receipt
    end

    def load_receipts
      with_private_file(File::RDONLY) do |file|
        file.flock(File::LOCK_SH)
        @receipts = parse_receipts(file)
      end
    rescue JSON::ParserError
      raise ArgumentError, "invalid repair receipt journal"
    end

    def parse_receipts(file)
      file.rewind
      receipts = []
      file.each_line do |line|
        raise ArgumentError, "incomplete repair receipt journal" unless line.end_with?("\n")

        fields = ReceiptSchema.validate!("receipt", JSON.parse(line, symbolize_names: true))
        receipt = Receipt.new(**fields)
        raise ArgumentError, "nonsequential repair receipt journal" unless receipt.id == "r#{receipts.size + 1}"

        receipts << receipt
      end
      receipts
    end

    # Validate the opened inode before reading or writing any evidence.
    # Nonblocking open also avoids waiting on a substituted FIFO.
    def with_private_file(flags)
      File.open(@path, flags | File::NOFOLLOW | File::NONBLOCK, 0o600) do |file|
        stat = file.stat
        unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?
          raise ArgumentError, "receipt journal must be a private regular file"
        end

        yield file
      end
    end
    private :with_private_file

    # Verdicts must not reuse another task's successful observations.
    def since(index)
      view = self.class.new
      view.receipts.concat(receipts.drop(index))
      view
    end

    def writes = receipts.select(&:write?)
    def written_paths = latest_writes.map(&:target)
    def removed_paths = latest_writes.select { |write| write.tool == "remove" && write.after.nil? }.map(&:target)

    def read_content?(path, digest, events: receipts)
      events.any? { |r| r.tool == "read" && r.ok && r.target == path && r.before == digest }
    end

    def missing_current_reads(root, paths)
      paths.reject do |path|
        full = File.join(root, path)
        if File.file?(full)
          read_content?(path, Digest::SHA256.file(full).hexdigest)
        else
          !File.exist?(full) && !File.symlink?(full) && read_content?(path, nil)
        end
      end
    end

    def latest_writes = writes.reverse.uniq(&:target).reverse

    def unreviewed_changes
      latest_writes.reject do |write|
        receipts.drop_while { |r| r.id != write.id }.any? do |r|
          r.tool == "integration_review" && r.ok && r.target == write.target &&
            r.after == write.after && !r.output.to_s.strip.empty?
        end
      end
    end

    def record_integration_review(changes, reply)
      review = reply.to_s[/^integration:[ \t]*(\S[^\n]*)/i, 1]
      return unless review

      pending = unreviewed_changes & changes
      pending.each do |write|
        next unless read_content?(write.target, write.after, events: receipts.drop_while { |r| r.id != write.id })

        record(tool: "integration_review", target: write.target, after: write.after, ok: true, output: review)
      end
    end

    def integration_gap
      unread = unread_changes
      return "missing original or final read: #{unread.join(', ')}" if unread.any?

      pending = unreviewed_changes.map(&:target)
      "contextual review missing: #{pending.join(', ')}" if pending.any?
    end

    # A changed artifact needs observed context, not merely a passing command.
    def unread_changes
      written_paths.reject do |path|
        events = receipts.select { |receipt| receipt.target == path }
        first = events.index(&:write?)
        last = events.rindex(&:write?)
        before = events[first].before
        after = events[last].after
        (before.nil? || read_content?(path, before, events: events.take(first))) &&
          read_content?(path, after, events: events.drop(last + 1))
      end
    end

    # Trust the runtime's evidence class, never the spelling of a command.
    # A syntax check qualifies only for the single changed file and exact bytes.
    # Full repair still requires the product owner's closing verification.
    def verification
      changes = latest_writes
      last_write = receipts.rindex(&:write?) || -1
      candidate = receipts[(last_write + 1)..].reverse.find do |receipt|
        next false unless receipt.run?

        case receipt.verification
        when "test_suite", "check" then true
        when "syntax"
          changes.one? && receipt.subject == changes.first.target &&
            !receipt.before.nil? && receipt.before == receipt.after && receipt.after == changes.first.after
        else false
        end
      end
      candidate if candidate&.passed_run?
    end

    # A redacted, run-specific view of the ledger: metadata only, no file
    # content or sensitive fields. Safe to expose as a receipt.
    def redacted_receipts
      receipts.map do |r|
        {
          id: r.id,
          at: r.at,
          tool: r.tool,
          target: r.target,
          ok: r.ok,
          exit: r.exit,
          before: redact_digest(r.before),
          after: redact_digest(r.after),
          output_sha256: r.output.is_a?(String) ? Digest::SHA256.hexdigest(r.output) : nil,
          verification: r.verification,
          subject: r.subject,
          intent: r.intent,
          status: r.status,
          provenance: r.provenance,
        }.compact
      end
    end

    # A single-line redacted summary of the ledger state.
    def redacted_summary
      {
        receipts: receipts.size,
        writes: writes.size,
        unreviewed: unreviewed_changes.size,
        integration_gap: integration_gap,
        verification: verification&.tool,
      }.compact
    end

    private

    def redact_digest(value)
      return nil if value.nil?
      return value if value.to_s.match?(/\A[0-9a-f]{64}\z/) # already a digest
      Digest::SHA256.hexdigest(value.to_s) # redact raw content
    end
  end

  # What the runtime observed about one inference call. The record carries
  # identities and counts, never prompt text, credentials or provider bodies.
  # Unavailable metadata stays nil; a measured zero stays zero.
  module Provenance
    SCHEMA = YAML.safe_load_file(File.expand_path("../../data/evidence.yml", __dir__)).fetch("receipt_schema").fetch("provenance").freeze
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

require "digest"
require "fileutils"
require "json"
require "open3"
require "securerandom"
require "tempfile"
require "time"

module Master
  # Private, per-checkout repair history. Keep interrupted preimages and receipts;
  # never reset, stash, or restore an operator's work automatically.
  class RepairJournal
    Error = Class.new(StandardError)
    MAX_PROVIDER_RETRIES = 3
    OTHER_KINDS = %w[research council].freeze
    PAUSE_CAUSES = %w[provider_unavailable task_blocked safety_stop].freeze
    TRANSIENT_PAUSE_CAUSES = %w[provider_unavailable].freeze
    attr_reader :dir, :state, :lease

    def initialize(root:, base:, mission_type: "repair", command: nil, env: nil)
      @root = File.realpath(root)
      @base = File.expand_path(mission_type, base)
      require_external_state!(@base)
      require_external_state!(resolved_state_path(@base))
      private_directory(@base)
      require_external_state!(File.realpath(@base))
      @command = command
      @env = env
    end

    def mission_type
      File.basename(@base)
    end

    def run(args, resume_only: false, &block)
      run_sequence([args], resume_only:, &block).fetch(0)
    end

    # Serialize the entire explicit sequence, not just the individual repairs.
    # Every tree has its own mission directory, ledger and checkpoint.
    def run_sequence(groups, resume_only: false, free_only: false, &block)
      previous_lease = @lease
      raise Error, "resume requires a single mission" if resume_only && groups.size != 1

      self.class.with_private_file(File.join(@base, "lock"), File::RDWR | File::CREAT, "unsafe repair lock") do |lock|
        raise Error, "another repair owns this checkout" unless lock.flock(File::LOCK_EX | File::LOCK_NB)

        @lease = lock
        groups, prior, resume_first, superseded = sequence_plan(groups, resume_only)
        # Preserve the inference boundary across both interrupted missions and
        # the gap between owners in an unfinished sequence, under the lease.
        previous = self.class.current(base: File.dirname(@base), mission_type: mission_type)
        continuing = !superseded && previous &&
                     (previous["phase"] != "finished" || !previous.fetch("remaining_groups", []).empty?)
        free_only ||= continuing && previous["free_only"]
        results = []
        groups.each_with_index do |args, index|
          open_mission(args, resume_only: resume_first && index.zero?,
                       remaining: groups.drop(index + 1), prior: prior,
                       superseded: index.zero? ? superseded : nil, free_only: free_only)
          results << run_with_recovery(&block)
          break unless @state.fetch("phase") == "finished"

          prior = prior + [mission_reference(@state, File.basename(@dir))]
        end
        results
      end
    ensure
      @lease = previous_lease
    end

    # Report prior completed trees without replaying their inference or
    # substituting the current tree's verdict for the entire sequence.
    def sequence_report
      @state.fetch("prior_missions", []) + [mission_reference(@state, File.basename(@dir))]
    end

    # A mission that owns no checkout scope (research, capture). The revision
    # still binds the evidence: an interrupted mission resumes at the same
    # revision, and a moved revision starts a new mission and leaves the old
    # one on disk. Repair keeps its stricter clean-advance rule in
    # run_sequence; this path never rewrites or resumes across revisions.
    def run_scoped(args, resume_only: false, &block)
      previous_lease = @lease
      self.class.with_private_file(File.join(@base, "lock"), File::RDWR | File::CREAT, "unsafe mission lock") do |lock|
        raise Error, "another #{mission_type} mission owns this checkout" unless lock.flock(File::LOCK_EX | File::LOCK_NB)

        @lease = lock
        open_scoped_mission(args, resume_only: resume_only)
        run_with_recovery(&block)
      end
    ensure
      @lease = previous_lease
    end

    # Read the last durable state without taking the repair lease or changing it.
    def self.current(base:, mission_type: "repair")
      current_record(base: base, mission_type: mission_type)&.last
    end

    # The last checkpoint when it is not finished. Read-only, like current.
    def self.unfinished(base:, mission_type: "repair")
      state = current(base: base, mission_type: mission_type)
      return nil unless state.is_a?(Hash) && state["phase"] && state["phase"] != "finished"

      state
    end

    # Observe the actual checkout lease, not a PID or historical checkpoint.
    # A held lease proves exclusion only; it does not prove worker progress.
    def self.lease_held?(base:, mission_type: "repair")
      path = File.join(base, mission_type, "lock")
      return nil unless File.exist?(path) || File.symlink?(path)

      with_private_file(path, File::RDONLY, "unsafe repair lock") do |lock|
        !lock.flock(File::LOCK_SH | File::LOCK_NB)
      end
    rescue Errno::ENOENT
      nil
    rescue SystemCallError => error
      raise Error, "unreadable repair lock: #{error.class}"
    end

    # A held lease with no checkpoint movement for a long time is a stale
    # ownership lead, not proof that the worker died: a single model call can
    # exceed the threshold. Status reports it; nothing reclaims the lease.
    STALE_OWNERSHIP_SECONDS = 900

    def self.ownership(base:, stale_after: STALE_OWNERSHIP_SECONDS, now: Time.now, mission_type: "repair")
      ownership_from(held: lease_held?(base:, mission_type: mission_type), state: current(base:, mission_type: mission_type), now: now, stale_after: stale_after)
    end

    def self.ownership_from(held:, state:, now: Time.now, stale_after: STALE_OWNERSHIP_SECONDS)
      return { held: held, stale: false, age_s: nil } unless held && state.is_a?(Hash)

      updated = state["updated"]
      return { held: held, stale: false, age_s: nil } unless updated

      age = (now - Time.iso8601(updated)).round
      { held: held, stale: age > stale_after, age_s: age, phase: state["phase"] }
    rescue ArgumentError
      { held: held, stale: false, age_s: nil }
    end

    # Status and resume must agree on the identity and safety of a checkpoint.
    def self.current_record(base:, mission_type: "repair")
      directory = File.join(base, mission_type)
      pointer = File.join(directory, "current")
      return unless File.exist?(pointer) || File.symlink?(pointer)

      raise Error, "unsafe repair checkpoint pointer" unless File.lstat(pointer).file?

      id = with_private_file(pointer, File::RDONLY, "unsafe repair checkpoint pointer", &:read).strip
      raise Error, "invalid repair checkpoint pointer" unless id.match?(/\A[0-9a-f]{32}\z/)

      path = File.join(directory, id, "mission.json")
      # Ancestors of base may be links (macOS /var); nothing below it may be.
      trusted = File.join(File.realpath(base), mission_type, id, "mission.json")
      unless File.realpath(path) == trusted && File.lstat(path).file?
        raise Error, "unsafe repair checkpoint path"
      end

      state = JSON.parse(with_private_file(path, File::RDONLY, "unsafe repair checkpoint path", &:read))
      raise Error, "invalid repair checkpoint" unless state.is_a?(Hash)

      [id, ReceiptSchema.mission!(state)]
    rescue JSON::ParserError, SystemCallError, ArgumentError => e
      raise Error, "unreadable repair checkpoint: #{e.class}"
    end

    # Validate the opened inode, not just the path. A substituted FIFO must
    # never stall status or recovery; shared inodes cannot own private evidence.
    def self.with_private_file(path, flags, message)
      File.open(path, flags | File::NOFOLLOW | File::NONBLOCK, 0o600) do |file|
        stat = file.stat
        unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?
          raise Error, message
        end

        yield file
      end
    end

    def args = @state.fetch("args")
    def scope = @state["files"]
    def omitted = @state.fetch("omitted", [])

    def admit(files, omitted)
      return if scope

      checkpoint("admitted", files: files, omitted: omitted)
    end

    # The first observed identities are the write preconditions for the mission.
    # Reconciled writes advance only their own paths, never unrelated files.
    def expected_identities(observed, ledger)
      unless @state.key?("identities")
        checkpoint("baseline", identities: observed.to_h)
      end
      expected = @state.fetch("identities").dup
      ledger.latest_writes.each do |write|
        expected[write.target] = write.after if expected.key?(write.target)
      end
      expected
    end

    def bind_constitution(digest)
      previous = @state["constitution_digest"]
      raise Error, "repair belongs to a different constitution; inspect #{@dir}" if previous && previous != digest

      checkpoint(@state.fetch("phase"), constitution_digest: digest) unless previous
    end

    def pass_budget(limit)
      return [@state.fetch("passes_started"), @state.fetch("pass_limit")] if @state.key?("pass_limit")

      # Older checkpoints recorded the latest pass, not a durable budget.
      started = @state.fetch("pass", 0)
      limit = [limit, started].max
      checkpoint("baseline", pass_limit: limit, passes_started: started)
      [started, limit]
    end

    def start_pass(number)
      unless number == @state.fetch("passes_started") + 1 && number <= @state.fetch("pass_limit")
        raise Error, "repair pass budget exhausted or nonsequential"
      end
      checkpoint("repair", passes_started: number)
    end

    def rejected_feedback(ledger, measured)
      receipt = ledger.receipts.reverse.find { |r| r.tool == "council_patch" }
      return unless Council.rejected_patch?(receipt)

      paths = JSON.parse(receipt.output).fetch("paths", ledger.written_paths)
      patch = Council.current_patch(@root, ledger.latest_writes, paths: paths)
      rejected = Digest::SHA256.hexdigest(patch) == receipt.before
      { state: rejected ? measured : nil, reason: "prior council rejection",
        votes: receipt.output, digest: receipt.before }
    rescue Provider::Error
      { state: nil, reason: "prior council rejection", votes: receipt.output, digest: receipt.before }
    end

    # A pause is an explicit interruption class, not a generic failure. Only
    # provider_unavailable may be retried automatically; task blockers need
    # a new decision and safety stops must stop the sequence.
    def pause(reason, cause: :task_blocked)
      cause = cause.to_s
      raise Error, "unknown pause cause: #{cause}" unless PAUSE_CAUSES.include?(cause)

      interrupt_phase(cause, reason: reason)
    end

    # Record which provider was admitted for this mission and under what
    # policy. A persisted admission lets a resumed sequence skip re-admission
    # and never ask the operator twice for the same route.
    def record_provider_admission(provider, label: nil)
      data = { "provider" => provider.to_s }
      data["label"] = label if label
      checkpoint(@state.fetch("phase"), provider_admission: data)
    end

    # Deferred work stays in the ledger until a resume revisits it: a task
    # blocker names the owner and why, and replaying the mission after the
    # prerequisites changed is the revisit.
    def defer(owner, reason)
      now = Time.now.utc.iso8601
      entry = { "owner" => owner.to_s, "reason" => reason.to_s, "deferred_at" => now }
      checkpoint(@state.fetch("phase"), deferrals: deferrals + [entry])
    end

    def deferrals
      @state.fetch("deferrals", [])
    end

    def checkpoint(phase, **fields)
      now = Time.now.utc.iso8601
      transition = { "from" => @state["phase"], "to" => phase, "at" => now }
      %i[status pass interruption_reason].each { |key| transition[key.to_s] = fields[key] if fields.key?(key) }
      history = @state.fetch("phase_history", []) + [transition]
      next_state = ReceiptSchema.mission!(@state.merge(fields.transform_keys(&:to_s), "phase" => phase,
                                                       "updated" => now, "phase_history" => history))
      atomic(File.join(@dir, "mission.json"), JSON.generate(next_state))
      @state = next_state
    end

    # Only the latest committed removal in this mission can supply a restore
    # preimage. The caller still checks current absence and admitted ownership.
    def removal_preimage(path, ledger)
      raise Error, "restore requires active repair ownership" unless @lease && scope&.include?(path)

      receipt = ledger.latest_writes.find { |row| row.target == path }
      raise Error, "no mission-owned removal: #{path}" unless receipt&.tool == "remove" && receipt.intent

      history = intents.select { |row| row.fetch("path") == path }
      index = history.index { |row| row.fetch("id") == receipt.intent }
      raise Error, "missing removal intent: #{path}" unless index

      entry = history.fetch(index)
      verify_receipt(ledger, entry)
      # An interrupted restore can leave a later intent whose mutation
      # never occurred. Reconciliation proves that absence; retry is safe.
      history.drop(index + 1).each do |later|
        aborted = verify_receipt(ledger, later)
        unless aborted.tool == "write_aborted" && later["before"].nil?
          raise Error, "removal intent superseded: #{path}"
        end
      end
      raise Error, "invalid removal preimage: #{path}" unless entry.fetch("before") && entry.fetch("after").nil?

      [read_journal_file("#{receipt.intent}.before"), entry.fetch("mode"), receipt.id]
    end

    # Persist original bytes and the intended digest before the atomic rename.
    # The receipt includes the intent ID only after the source is replaced.
    def prepare(tool, path, original, content, mode)
      return if original == content

      id = format("%08d", @next_intent)
      @next_intent += 1
      data = { "id" => id, "tool" => tool, "path" => path, "before" => digest(original),
               "after" => digest(content), "mode" => mode }
      ReceiptSchema.validate!("write_intent", data)
      atomic(File.join(@dir, "#{id}.before"), original) unless original.nil?
      atomic(File.join(@dir, "#{id}.json"), JSON.generate(data))
      id
    end

    private

    # A transient provider interruption keeps the same mission, lease and
    # durable checkpoint. The mission is not finished, so a later sequence
    # step cannot mistake the retry for completed work. A permanent refusal
    # or an exhausted budget leaves the mission interrupted for a person.
    def run_with_recovery(&block)
      retries = 0
      loop do
        result = run_mission(&block)
        return result unless retryable_interruption?

        # The pause cause is the runtime's own classification; the free-text
        # reason may be terse, so it never overrides that decision.
        decision = RetryPolicy.decide(attempt: retries + 1, message: @state["reason"].to_s,
                                      max_attempts: MAX_PROVIDER_RETRIES,
                                      base: retry_base, cap: retry_cap, kind: :transient)
        unless decision.retry?
          Log.out(channel, "provider interruption #{decision.reason}; mission remains interrupted")
          return result
        end

        retries += 1
        interrupted = @state["interrupted_phase"] || "unknown"
        Log.out(channel, "interrupted #{interrupted}; retry #{retries}/#{MAX_PROVIDER_RETRIES} in #{format('%.1fs', decision.delay_s)}")
        RetryPolicy.wait(decision.delay_s, sleeper: retry_sleeper)
        checkpoint("resuming", status: nil, reason: nil)
      end
    end

    def channel = mission_type == "repair" ? "fix" : mission_type

    def retry_base = Float(ENV.fetch("MASTER_FIX_RETRY_BASE_S", RetryPolicy::DEFAULT_BASE_S.to_s))
    def retry_cap = Float(ENV.fetch("MASTER_FIX_RETRY_CAP_S", RetryPolicy::DEFAULT_CAP_S.to_s))
    def retry_sleeper = ->(seconds) { sleep(seconds) }

    def retryable_interruption?
      @state.fetch("phase") == "interrupted" &&
        TRANSIENT_PAUSE_CAUSES.include?(@state["interruption_reason"]) &&
        pass_budget_available?
    end

    # Retrying must not start an empty pass after the durable budget is spent.
    # Without budget the mission stays interrupted for an explicit resume.
    def pass_budget_available?
      started = @state["passes_started"]
      limit = @state["pass_limit"]
      started.nil? || limit.nil? || started < limit
    end

    def run_mission
      ledger = Ledger.new(dir: @dir, resume: true, command: @command, env: @env)
      reconcile_commands(ledger)
      reconcile(ledger)
      result = yield self, ledger
      reconcile(ledger)
      finish_phase(result, ledger)
      result
    rescue Interrupt
      interrupt_phase("operator_interrupt")
      raise
    rescue StandardError => e
      interrupt_phase("phase_error", failure_class: e.class.name)
      raise
    end

    def finish_phase(result, ledger)
      if @state.fetch("phase") == "model preflight"
        interrupt_phase("preflight_failed", status: result.status, reason: result.reason)
      elsif @state.fetch("phase") != "interrupted"
        # Append first: a crash before the checkpoint leaves an unfinished mission.
        # A result receipt records the runtime's verdict, not a new verification.
        receipt = ledger.record(tool: "mission_result", target: File.basename(@dir), ok: result.status == "PASS",
                                status: result.status,
                                output: JSON.generate(status: result.status, reason: result.reason, cause: result.cause,
                                                      head: @state.fetch("head"), constitution: @state["constitution_digest"],
                                                      scope: scope || args))
        checkpoint("finished", status: result.status, reason: result.reason, result_receipt: receipt.id)
      end
    end

    def sequence_plan(groups, resume_only)
      record = self.class.current_record(base: File.dirname(@base), mission_type: mission_type)
      return [groups, [], resume_only] unless record

      id, state = record
      remaining = state.fetch("remaining_groups", [])
      finished = state.fetch("phase") == "finished"
      return [groups, [], resume_only] if remaining.empty? && finished

      raise Error, "interrupted repair belongs to another checkout" unless state.fetch("root") == @root
      if state.fetch("head") != head
        raise Error, "interrupted repair belongs to another HEAD; inspect #{@base}/#{id}" if resume_only

        require_clean_advance!(state)
        # New scope, new inventory and evidence. The old sequence is preserved
        # verbatim; its results cannot certify anything at the new revision.
        return [groups, [], false, id]
      end

      pending = finished ? remaining : [state.fetch("args"), *remaining]
      # Finish what was started, then do what was asked. Neither is refused.
      pending += groups.reject { |group| group.empty? || pending.include?(group) } unless resume_only
      prior = state.fetch("prior_missions", [])
      prior += [mission_reference(state, id)] if finished
      [pending, prior, !finished]
    end

    def mission_reference(state, id)
      { "id" => id, "args" => state.fetch("args"),
        "status" => state["status"] || "INCONCLUSIVE", "reason" => state["reason"].to_s }
    end

    def require_clean_advance!(state)
      current = head
      previous = state.fetch("head")
      unless previous.match?(/\A[0-9a-f]{40,64}\z/) &&
             system("git", "-C", @root, "merge-base", "--is-ancestor", previous, current, out: File::NULL, err: File::NULL)
        raise Error, "repair HEAD did not advance by ancestry; preserve and review the old journal"
      end

      changes, status = Open3.capture2("git", "-C", @root, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
      raise Error, "repair checkout state unavailable" unless status.success? && head == current

      # Local edits belong to their owner. A fresh mission reads them as its
      # baseline and publication refuses to commit them.
      Log.out("repair", "kept #{changes.lines.size} local changes; they are not this repair's work") unless changes.empty?
      current
    end

    def open_scoped_mission(args, resume_only:)
      previous = self.class.current_record(base: File.dirname(@base), mission_type: mission_type)
      if previous
        id, @state = previous
        @dir = File.join(@base, id)
        private_directory(@dir)
        if @state.fetch("phase") != "finished" && @state.fetch("head") == head
          return resume(args)
        end

        Log.out(mission_type, "preserved unfinished mission #{id} at #{@state.fetch('head')[0, 7]}; new mission at #{head[0, 7]}") unless @state.fetch("phase") == "finished"
      end
      raise Error, "no unfinished #{mission_type} mission to resume" if resume_only

      fresh_mission(args, fresh_head: head, remaining: [], prior: [], superseded: nil, free_only: false)
    rescue JSON::ParserError, KeyError, ArgumentError => e
      raise Error, "invalid #{mission_type} checkpoint: #{e.class}"
    end

    def open_mission(args, resume_only:, remaining: [], prior: [], superseded: nil, free_only: false)
      previous = self.class.current_record(base: File.dirname(@base), mission_type: mission_type)
      if previous
        id, @state = previous
        @dir = File.join(@base, id)
        private_directory(@dir)
        if superseded
          raise Error, "repair checkpoint changed during recovery" unless id == superseded && !resume_only
          fresh_head = require_clean_advance!(@state)
        else
          return resume(args, free_only: free_only) unless @state.fetch("phase") == "finished"
        end
      elsif superseded
        raise Error, "repair checkpoint disappeared during recovery"
      end

      raise Error, "no unfinished repair to resume" if resume_only

      fresh_mission(args, fresh_head: fresh_head, remaining: remaining, prior: prior,
                    superseded: superseded, free_only: free_only)
    rescue JSON::ParserError, KeyError, ArgumentError => e
      raise Error, "invalid repair checkpoint: #{e.class}"
    end

    # Method under the review threshold; behavior unchanged; evidence: test_repair_journal.
    def fresh_mission(args, fresh_head:, remaining:, prior:, superseded:, free_only:)
      pointer = File.join(@base, "current")
      id = SecureRandom.hex(16)
      @dir = File.join(@base, id)
      private_directory(@dir)
      @state = { "root" => @root, "head" => fresh_head || head, "args" => args, "mission_type" => mission_type }
      @state["free_only"] = true if free_only
      @state["superseded_mission"] = superseded if superseded
      @state["remaining_groups"] = remaining unless remaining.empty?
      @state["prior_missions"] = prior unless prior.empty?
      checkpoint("started")
      atomic(pointer, id)
      Log.out("repair", "preserved stale mission #{superseded}; new mission #{id} at #{fresh_head[0, 7]}") if superseded
    end

    # Repair resumes only on the same committed HEAD, because its write
    # preconditions belong to those bytes. A mission whose subject is an
    # argument (a query, a review) resumes on that subject instead.
    def resume(args, free_only: false)
      unless @state.fetch("root") == @root && resumable?(args)
        raise Error, "interrupted #{mission_type} belongs to another #{resume_subject}; inspect #{@dir}/mission.json"
      end
      # Holding the lease proves the old writer no longer owns it, not that
      # its unfinished phase succeeded. Preserve the missing transition before
      # attempting reconciliation; never infer completion from a dead process.
      interrupt_phase("transition_missing") unless @state.fetch("phase") == "interrupted"
      policy = free_only || @state["free_only"] ? { free_only: true } : {}
      abandoned = @state.fetch("interrupted_phase")
      action = @state.fetch("interruption_reason")
      now = Time.now.utc.iso8601
      revisited = deferrals.map { |entry| entry.merge("revisited_at" => now) }
      checkpoint("resuming", status: nil, reason: nil, deferrals: revisited, **policy)
      Log.out(mission_type, "resuming from #{abandoned} after #{action}")
    end

    def resumable?(args)
      same_subject = args.empty? || args == @state.fetch("args")
      return same_subject unless mission_type == "repair"

      same_subject && @state.fetch("head") == head
    end

    def resume_subject = mission_type == "repair" ? "HEAD or scope" : "subject"

    def interrupt_phase(cause, status: "INCONCLUSIVE", reason: nil, failure_class: nil)
      checkpoint("interrupted", interrupted_phase: @state.fetch("phase"),
                 interruption_reason: cause, status: status, reason: reason, failure_class: failure_class)
    end

    def head
      out, status = Open3.capture2("git", "-C", @root, "rev-parse", "HEAD")
      raise Error, "repair requires a committed Git HEAD" unless status.success?

      out.strip
    end

    def intents
      Dir.glob("[0-9]*.json", base: @dir).sort.map do |name|
        entry = ReceiptSchema.validate!("write_intent", JSON.parse(read_journal_file(name)))
        unless name.match?(/\A\d{8}\.json\z/) && entry.fetch("id") == name.delete_suffix(".json")
          raise Error, "write intent identity mismatch: #{name}; inspect #{@dir}"
        end
        verify_preimage(entry)
        entry
      end
    end

    def verify_preimage(entry)
      return if entry["before"].nil?

      name = "#{entry.fetch('id')}.before"
      return if Digest::SHA256.hexdigest(read_journal_file(name)) == entry.fetch("before")

      raise Error, "write preimage digest mismatch: #{name}; inspect #{@dir}"
    end

    def read_journal_file(name)
      path = File.join(@dir, name)
      raise Error, "unsafe journal file: #{name}; inspect #{@dir}" unless File.lstat(path).file?

      self.class.with_private_file(path, File::RDONLY, "unsafe journal file: #{name}; inspect #{@dir}") do |file|
        file.binmode
        file.read
      end
    rescue SystemCallError => e
      raise Error, "unreadable journal file: #{name} (#{e.class}); inspect #{@dir}"
    end

    # An orphaned command is missing its terminal receipt, not a passing check.
    # Do not signal an unverified PID or presume its descendants have exited.
    def reconcile_commands(ledger)
      starts = ledger.receipts.select { |receipt| receipt.tool == "run_started" }
      terminal = ledger.receipts.select { |receipt| %w[run run_interrupted].include?(receipt.tool) }.map(&:intent)
      starts.reject { |receipt| terminal.include?(receipt.id) }.each do |receipt|
        ledger.record(tool: "run_interrupted", target: receipt.target, ok: false, intent: receipt.id,
                      output: "transition_missing: command exit unobserved; child termination unverified")
      end
    end

    def reconcile(ledger)
      entries_by_path = intents
      @next_intent = entries_by_path.map { |entry| Integer(entry.fetch("id"), 10) }.max.to_i + 1
      entries_by_path.group_by { |intent| intent.fetch("path") }.each_value do |entries|
        entries[0...-1].each { |entry| verify_receipt(ledger, entry) }
        reconcile_last(ledger, entries.last)
      end
    rescue JSON::ParserError, KeyError, ArgumentError => e
      raise Error, "invalid write journal: #{e.class}"
    end

    def verify_receipt(ledger, entry)
      receipt = ledger.receipts.find { |r| r.intent == entry.fetch("id") }
      return receipt if receipt && receipt.tool == "write_aborted" && receipt.target == entry.fetch("path") && receipt.before == entry["before"]
      unless receipt && receipt.write? && receipt.target == entry.fetch("path") && receipt.before == entry["before"] &&
             receipt.after == entry.fetch("after") && receipt.tool == entry.fetch("tool")
        raise Error, "unresolved earlier write for #{entry.fetch('path')}; inspect #{@dir}"
      end
      receipt
    end

    def reconcile_last(ledger, entry)
      path = entry.fetch("path")
      actual = observed_digest(path, entry)
      if ledger.receipts.any? { |r| r.intent == entry.fetch("id") }
        verify_reconciled(ledger, entry, actual)
      elsif actual == entry.fetch("after")
        ledger.record(tool: entry.fetch("tool"), target: path, before: entry["before"], after: actual,
                      ok: true, intent: entry.fetch("id"), output: "recovered from durable write intent and observed source digest")
      elsif actual == entry["before"]
        ledger.record(tool: "write_aborted", target: path, before: actual, ok: false,
                      intent: entry.fetch("id"), output: "mutation did not occur; preimage still present")
      else
        raise Error, "source changed during interrupted write: #{path}; preserved at #{@dir}"
      end
    end

    def observed_digest(path, entry)
      full = File.expand_path(path, @root)
      unless full.start_with?("#{@root}/") && !File.symlink?(full) && File.realpath(File.dirname(full)) == File.dirname(full)
        raise Error, "interrupted source missing or unsafe: #{path}; inspect #{@dir}"
      end
      if File.file?(full) && File.realpath(full) == full
        unless (File.stat(full).mode & 0o777) == entry.fetch("mode")
          raise Error, "source mode changed since write intent: #{path}; preserved at #{@dir}"
        end
        return Digest::SHA256.file(full).hexdigest
      end
      # An unapplied creation or an applied removal.
      return nil if !File.exist?(full) && (entry["before"].nil? || entry.fetch("tool") == "remove")

      raise Error, "interrupted source missing or unsafe: #{path}; inspect #{@dir}"
    end

    def verify_reconciled(ledger, entry, actual)
      receipt = verify_receipt(ledger, entry)
      expected = receipt.tool == "write_aborted" ? entry["before"] : entry.fetch("after")
      return if actual == expected

      raise Error, "source changed since checkpoint: #{entry.fetch('path')}; preserved at #{@dir}"
    end

    def digest(bytes) = bytes && Digest::SHA256.hexdigest(bytes)

    def require_external_state!(path)
      raise Error, "repair state must live outside checkout" if path == @root || path.start_with?("#{@root}/")
    end

    # Resolve existing ancestors before mkdir_p, including a symlinked parent.
    def resolved_state_path(path)
      suffix = []
      until File.exist?(path) || File.symlink?(path)
        suffix.unshift(File.basename(path))
        path = File.dirname(path)
      end
      File.join(File.realpath(path), *suffix)
    end

    def private_directory(path)
      FileUtils.mkdir_p(path, mode: 0o700)
      stat = File.lstat(path)
      unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero?
        raise Error, "repair state directory must be private: #{path}"
      end
    end

    def atomic(path, bytes)
      Tempfile.create([".checkpoint-", ".tmp"], File.dirname(path)) do |file|
        file.binmode
        file.write(bytes)
        file.flush
        file.fsync
        File.rename(file.path, path)
      end
      File.open(File.dirname(path), File::RDONLY, &:fsync)
    end
  end
end
