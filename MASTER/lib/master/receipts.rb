# frozen_string_literal: true

require "json"
require "time"
require "fileutils"
require "digest"
require "yaml"

module Master
  module ReceiptSchema
    DATA = YAML.safe_load_file(File.expand_path("../../data/receipt_schema.yml", __dir__))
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
