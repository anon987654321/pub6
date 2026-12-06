# frozen_string_literal: true

require "digest"
require "json"
require_relative "../io/atomic_write"
require_relative "../io/exec"
require_relative "../trace/dmesg"

module Operator
  # The deep ratchet rows, remembered by the content of the trees each reads. /fix measures the
  # ratchets before its first repair and again after its last; the 2026-11-05 RAILS run spent 15
  # minutes on the stage before any repair, and a RAILS repair moves no row that reads MASTER alone
  # (selftest, law_trace). A row group whose trees hold the same bytes as when it was last measured
  # answers from here; any change in one of them measures it again.
  #
  # The key of a tree is its committed tree id, its working-tree diff and its untracked files'
  # bytes, so an uncommitted edit counts like a commit. A group that measured an unreadable row is
  # not kept: an instrument that failed once must be asked again. MASTER_RATCHET_CACHE=0 measures
  # every row afresh.
  class RatchetCache
    ROOT = File.expand_path("../../..", __dir__)
    PATH = File.join(ROOT, "MASTER", ".master", "ratchet_cache.json")
    FIELDS = %i[name current ceiling direction source note members].freeze
    class FingerprintError < StandardError; end

    def self.enabled? = ENV.fetch("MASTER_RATCHET_CACHE", "1") != "0"

    def self.fetch(group, trees:, row_class:, stale_ok: false, cache_only: false, &) = new.fetch(group, trees:, row_class:, stale_ok:, cache_only:, &)

    def initialize(root: ROOT, path: PATH)
      @root = root
      @path = path
    end

    # An exact receipt is reusable proof. Stale receipts are diagnostic only.
    # A pre-repair cache-only read must never launch a cold audit or reuse a
    # changed-key receipt as evidence of standing failures.
    def fetch(group, trees:, row_class:, stale_ok: false, cache_only: false)
      unless self.class.enabled?
        return deferred(group, row_class, "cache disabled") if cache_only

        return yield
      end

      stored = read[group]
      stored = nil unless stored.is_a?(Hash) && stored["runtime"] == runtime_key
      stored = nil unless stored && valid_rows?(stored["rows"], row_class)
      # With no usable receipt, hashing the checkout cannot change the answer.
      return deferred(group, row_class, "no exact receipt") if cache_only && !stored

      begin
        key = key_for(trees)
      rescue FingerprintError => error
        return deferred(group, row_class, error.message) if cache_only

        Master::Trace::Dmesg.status("measure0", "#{group}: #{error.message}; measuring without cache", io: $stderr)
        return yield
      end
      if cache_only
        return stored["rows"].map { |row| revive(row, row_class) } if stored && stored["key"] == key

        return deferred(group, row_class, "no exact receipt")
      end
      if stale_ok && stored && stored["key"] != key && Array(stored["rows"]).any?
        Master::Trace::Dmesg.status(
          "measure0",
          "#{group}: diagnostic receipt from changed inputs; not proof of the current tree",
        )
        return stored["rows"].map { |row| tagged(revive(row, row_class)) }
      end
      return stored["rows"].map { |row| revive(row, row_class) } if stored && stored["key"] == key

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      Master::Trace::Dmesg.status("measure0", "#{group}: measuring", io: $stderr)
      rows = Array(yield).compact
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      Master::Trace::Dmesg.status("measure0", "#{group}: #{rows.size} rows in #{elapsed.round(1)}s", io: $stderr)
      # A receipt may take minutes to measure. Never attribute results to
      # the starting fingerprint if another writer changed those inputs.
      begin
        return deferred(group, row_class, "measurement inputs changed") unless key == key_for(trees)
      rescue FingerprintError => error
        return deferred(group, row_class, error.message)
      end

      write(group, { "key" => key, "runtime" => runtime_key, "rows" => rows.map { |row| dump(row) } }) if rows.any? && rows.all? { |row| cacheable?(row) }
      rows
    end

    # The receipt rides in the row's own note, so the rendered table, the --json
    # dump and the fix log all carry the staleness where a reader already looks.
    STALE_NOTE = "stale receipt: these trees changed since this measured; the closing measure re-runs it fresh"

    def tagged(row)
      row.note = row.note.to_s.empty? ? STALE_NOTE : "#{row.note}; #{STALE_NOTE}"
      row
    end

    def key_for(trees)
      inputs = Array(trees).map(&:to_s).sort.uniq
      raise FingerprintError, "ratchet fingerprint: empty inputs" if inputs.empty? || inputs.any?(&:empty?)

      # One command per kind of evidence, not three per tree. The path
      # scope stays part of the key even if two trees contain equal bytes.
      head = git("rev-parse", *inputs.map { |tree| "HEAD:#{tree}" }).lines.map(&:strip)
      unless head.size == inputs.size && head.all? { |id| id.match?(/\A[0-9a-f]{40,64}\z/) }
        raise FingerprintError, "ratchet fingerprint: incomplete committed inputs"
      end
      diff = git("diff", "HEAD", "--binary", "--", *inputs)
      listing = git("ls-files", "--others", "--exclude-standard", "-z", "--", *inputs)
      untracked = listing.split("\0").reject(&:empty?).sort.uniq.map { |relative| file_print(relative) }
      Digest::SHA256.hexdigest(["group-v2", runtime_key, *inputs, *head, Digest::SHA256.hexdigest(diff), *untracked].join("\0"))
    rescue SystemCallError => error
      raise FingerprintError, "ratchet fingerprint: #{error.class}"
    end

    private

    def cacheable?(row)
      (row.observed? || (row.readable? && row.current.is_a?(Numeric) && row.ceiling.is_a?(Numeric))) &&
        !row.note.to_s.match?(/\A(?:unreadable|INCONCLUSIVE|NOT_RUN)\b|stale receipt:/i)
    end

    def valid_rows?(rows, row_class)
      rows.is_a?(Array) && rows.any? && rows.all? do |row|
        row.is_a?(Hash) && row["name"].is_a?(String) && %w[down up fixed].include?(row["direction"]) &&
          cacheable?(revive(row, row_class))
      end
    end

    def deferred(group, row_class, reason)
      [row_class.new(name: group, direction: :down, source: "ratchet cache", note: "INCONCLUSIVE: #{reason}; final measurement required")]
    end

    def runtime_key = "#{RUBY_DESCRIPTION}:#{RUBY_PLATFORM}"

    def git(*args)
      output, status = Master::Io::Exec.capture2("git", "-C", @root, *args)
      raise FingerprintError, "ratchet fingerprint: git #{args.first} failed" unless status.success?

      output
    end

    def file_print(relative)
      path = File.join(@root, relative)
      if File.symlink?(path)
        target = File.readlink(path)
        digest = File.file?(path) ? Digest::SHA256.file(path).hexdigest : "not a regular file"
        return "#{relative}\0symlink\0#{target}\0#{digest}"
      end
      return "#{relative}\0missing" unless File.file?(path)

      "#{relative}\0file\0#{File.stat(path).mode & 0o7777}\0#{Digest::SHA256.file(path).hexdigest}"
    end

    # A missing or torn cache file is an empty cache: every group is measured.
    def read
      return {} unless File.file?(@path)

      data = JSON.parse(File.read(@path))
      data.is_a?(Hash) ? data : {}
    rescue JSON::ParserError => e
      warn "ratchet cache unreadable, measuring afresh: #{e.message[0, 80]}"
      {}
    end

    def write(group, entry)
      data = read.merge(group => entry)
      Master::Io::AtomicWrite.write_atomic(@path, JSON.generate(data))
    rescue SystemCallError => e
      warn "ratchet cache not written: #{e.class}: #{e.message}"
    end

    def dump(row)
      FIELDS.to_h { |field| [field.to_s, field == :direction ? row.direction.to_s : row.public_send(field)] }
    end

    def revive(stored, row_class)
      values = FIELDS.to_h { |field| [field, stored[field.to_s]] }
      values[:direction] = values[:direction]&.to_sym
      row_class.new(**values)
    end
  end
end
