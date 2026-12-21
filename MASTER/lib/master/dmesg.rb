# frozen_string_literal: true

require "json"
require "time"
require_relative "receipts"

module Master
  # `master dmesg` reads the receipt journal as plain events. It owns no
  # second log: every line comes from an existing receipt, and nothing is
  # written back.
  class Dmesg
    Error = Class.new(StandardError)
    USAGE = "usage: master dmesg [--follow] [--failed] [--mission ID] [--json] [--last N]"
    JOURNAL = "receipts.jsonl"
    MISSION_ID = /\A[0-9a-f]{32}\z/
    STATUSES = %w[PASS FAIL INCONCLUSIVE REFUSED].freeze

    Event = Struct.new(:source, :at, :id, :status, :target, :action, :exit, :verification, :verified,
                       keyword_init: true)

    def initialize(base:, io:, input: $stdin, env: ENV, clock: -> { Time.now.utc }, sleeper: ->(seconds) { sleep seconds })
      @base = base
      @io = io
      @input = input
      @env = env
      @clock = clock
      @sleeper = sleeper
    end

    def run(args, stop: nil)
      options = parse(args)
      events, warnings = read_events(options.fetch(:dir))
      events = events.select { |event| event.status != "PASS" } if options.fetch(:failed)
      events = events.last(options.fetch(:last)) if options.fetch(:last)
      emit(events, json: options.fetch(:json))
      follow(options, stop: stop) if options.fetch(:follow)
      { count: events.size, warnings: warnings }
    end

    private

    def parse(args)
      options = { dir: @base, follow: false, failed: false, json: false, last: nil }
      until args.empty?
        argument = args.shift
        case argument
        when "--follow" then options[:follow] = true
        when "--failed" then options[:failed] = true
        when "--json" then options[:json] = true
        when "--mission" then options[:dir] = mission_dir(args.shift)
        when "--last" then options[:last] = count(args.shift)
        else raise Error, USAGE
        end
      end
      options
    end

    def mission_dir(id)
      raise Error, USAGE unless id&.match?(MISSION_ID)

      dir = File.join(@base, "repair", id)
      raise Error, "mission not found: #{id}" unless File.directory?(dir) && !File.symlink?(dir)

      dir
    end

    def count(value)
      raise Error, USAGE unless value&.match?(/\A[1-9][0-9]*\z/)

      value.to_i
    end

    def read_events(dir)
      warnings = []
      events = journal_paths(dir).flat_map do |path|
        receipts, notes = read_journal(path)
        warnings.concat(notes)
        receipts.map { |receipt| event(receipt) }
      end
      [events, warnings]
    end

    # Newest rotation first, then the live journal. A crash may leave one
    # incomplete tail; stop there and name it rather than dropping the rest.
    def journal_paths(dir)
      current = File.join(dir, JOURNAL)
      rotated = Dir.glob("#{current}.*").select { |path| path.match?(/\A#{Regexp.escape(current)}\.[0-9]+\z/) }
      rotated.sort_by { |path| -path[/\.([0-9]+)\z/, 1].to_i } + [current]
    end

    def read_journal(path)
      return [[], []] unless File.exist?(path) || File.symlink?(path)

      receipts = []
      notes = []
      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        validate_private(file, path)
        file.flock(File::LOCK_SH)
        file.each_line.with_index(1) do |line, number|
          unless line.end_with?("\n")
            notes << "interrupted receipt tail in #{File.basename(path)} at line #{number}"
            break
          end
          begin
            fields = ReceiptSchema.validate!("receipt", JSON.parse(line, symbolize_names: true))
            receipts << Receipt.new(**fields)
          rescue JSON::ParserError, ArgumentError
            notes << "unreadable receipt in #{File.basename(path)} at line #{number}"
            break
          end
        end
      end
      [receipts, notes]
    rescue SystemCallError => error
      [[], ["unreadable receipt journal #{File.basename(path)}: #{error.class}"]]
    end

    def validate_private(file, path)
      stat = file.stat
      return if stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero?

      raise Error, "receipt journal must be a private regular file: #{File.basename(path)}"
    end

    def event(receipt)
      Event.new(source: source(receipt), at: utc_at(receipt.at), id: identifier(receipt.id),
                status: status(receipt), target: target(receipt.target), action: action(receipt),
                exit: receipt.exit, verification: clean(receipt.verification, nil), verified: verification(receipt))
    end

    def source(receipt)
      value = receipt.tool.to_s.downcase
      value.match?(/\A[a-z][a-z0-9_]*\z/) ? value : "receipt"
    end

    def identifier(value)
      value.to_s.match?(/\Ar[1-9][0-9]*\z/) ? value.to_s : "receipt"
    end

    def utc_at(value)
      Time.iso8601(value.to_s).utc.iso8601
    rescue ArgumentError
      clean(value, "-")
    end

    def status(receipt)
      declared = receipt.respond_to?(:status) ? receipt.status : nil
      return declared if STATUSES.include?(declared)

      observed = output_status(receipt.output)
      return observed if observed

      receipt.ok ? "PASS" : "FAIL"
    end

    def output_status(output)
      return unless output.is_a?(String) && output.lstrip.start_with?("{")

      parsed = JSON.parse(output)
      parsed["status"] if parsed.is_a?(Hash) && STATUSES.include?(parsed["status"])
    rescue JSON::ParserError
      nil
    end

    def action(receipt)
      case receipt.tool.to_s
      when "read", "list", "search" then "observed"
      when "write", "edit", "remove" then "changed"
      when "run" then "ran"
      when "mission_result" then "result"
      else "recorded"
      end
    end

    def verification(receipt)
      return if receipt.verification.nil?

      receipt.ok ? "yes" : "no"
    end

    def target(value)
      text = clean(value, "-")
      text.match?(/(?:token|secret|password|passwd|api[_-]?key|credential)/i) ? "[redacted]" : text
    end

    def clean(value, fallback)
      return fallback if value.nil? || value.to_s.empty?

      value.to_s.gsub(/\e\[[0-9;?]*[ -\/]*[@-~]/, "").gsub(/[\x00-\x1f\x7f]/) do |character|
        case character
        when "\n" then "\\n"
        when "\r" then "\\r"
        when "\t" then "\\t"
        else format("\\x%02X", character.ord)
        end
      end
    end

    def emit(events, json:)
      events.each do |event|
        @io.puts(json ? JSON.generate(event.to_h) : line(event))
        @io.flush
      end
    end

    def line(event)
      parts = [event.at, event.id, event.status, "target=#{event.target}", "action=#{event.action}"]
      parts << "exit=#{clean(event.exit, '-')}" unless event.exit.nil?
      parts << "verification=#{event.verification}" if event.verification
      parts << "verified=#{event.verified}" if event.verified
      "#{event.source}: #{parts.join(' ')}"
    end

    def follow(options, stop:)
      path = File.join(options.fetch(:dir), JOURNAL)
      offset = File.size?(path).to_i
      loop do
        break if stop&.call

        @sleeper.call(1)
        offset = follow_once(path, offset, options)
      end
    rescue Interrupt
      nil
    end

    def follow_once(path, offset, options)
      return offset unless File.exist?(path)

      size = File.size(path)
      return 0 if size < offset

      return offset if size == offset

      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        validate_private(file, path)
        file.flock(File::LOCK_SH)
        file.seek(offset)
        data = file.read.to_s
        complete = data.rindex("\n") ? data.rindex("\n") + 1 : 0
        events = complete_receipts(data[0, complete]).map { |receipt| event(receipt) }
        events = events.select { |event| event.status != "PASS" } if options.fetch(:failed)
        emit(events, json: options.fetch(:json))
        offset + complete
      end
    rescue SystemCallError => error
      raise Error, "unreadable receipt journal: #{error.class}"
    end

    def complete_receipts(data)
      data.lines.filter_map do |line|
        next unless line.end_with?("\n")

        Receipt.new(**ReceiptSchema.validate!("receipt", JSON.parse(line, symbolize_names: true)))
      rescue JSON::ParserError, ArgumentError
        nil
      end
    end
  end
end
