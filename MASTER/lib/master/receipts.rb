# frozen_string_literal: true

require "json"
require "time"
require "fileutils"
require "digest"
require "yaml"
require_relative "provenance"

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
    def skipped_runs = receipts.select(&:skipped?)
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
end
