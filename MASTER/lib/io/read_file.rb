# frozen_string_literal: true

require "digest"

module Master
  module Io
    # ReadFile — read file contents with line-range support and undo tracking.
    class ReadFile
      include PathGuard
      TIER = :safe
      NAME = "read_file".freeze
      DESCRIPTION = "Read a file with line numbers and a whole-file SHA-256 receipt. Guarded to project root; complete by default; explicit ranges include coverage receipts.".freeze

      def initialize(root:, undo:, event_bus: nil, ground_truth: nil)
        @root = File.realpath(root)
        @undo = undo
        @bus = event_bus
        @ground_truth = ground_truth
        @cache = {}
      end

      # Clear per-turn cache — called by Agent at the start of each chat turn.
      def reset!
        @cache.clear
      end

      def call(path:, offset: 0, limit: nil, hashline: false, full: false)
        # A requested range is a scope, not an implicit content ceiling.
        offset = [offset.to_i, 0].max
        limit = full || limit.nil? ? nil : [limit.to_i, 1].max
        key = [path, offset, limit, hashline, full]
        resolved = resolve(path, write: false)
        return resolved if resolved.err?

        full_path = resolved.value!
        # A cached slice is reusable only when the backing read belongs to
        # this turn and its bytes/age remain fresh. Probe freshness only when
        # a cached slice exists, and treat an unqueryable ground truth as
        # stale — a re-read re-records the receipt, so nothing skips receipt.
        if @cache.key?(key)
          receipt_fresh =
            if @ground_truth.nil?
              true
            elsif @ground_truth.respond_to?(:fresh_in_current_turn?)
              @ground_truth.fresh_in_current_turn?(full_path)
            elsif @ground_truth.respond_to?(:fresh?)
              @ground_truth.fresh?(full_path)
            end
          return @cache[key] if receipt_fresh
        end
        return Result.err("not found: #{path}", category: :validation) unless File.exist?(full_path)

        formatted = format_file_slice(full_path, offset:, limit:, hashline:, full:)
        return formatted if formatted.is_a?(Result) && formatted.err?

        result = Result.ok(formatted)
        @cache[key] = result
        result
      end

      private

      def format_file_slice(full_path, offset:, limit:, hashline:, full:)
        content = File.binread(full_path).force_encoding(Encoding::UTF_8)
        return Result.err("complete text read requires valid UTF-8", category: :validation) unless content.valid_encoding?

        lines = content.lines
        digest = Digest::SHA256.hexdigest(content)
        if @ground_truth && !@ground_truth.record_read!(full_path, content:)
          return Result.err("read completed but its ground-truth receipt could not be recorded", category: :infrastructure)
        end
        total = lines.size
        slice = limit ? (lines[offset, limit] || []) : (lines[offset..] || [])

        numbered =
          if hashline
            Hashline.format_lines(slice, offset:)
          else
            slice.each_with_index.map { |l, i| "#{offset + i + 1}\t#{l}" }.join
          end
        output = numbered
        output << "\n" unless output.empty? || output.end_with?("\n")
        content_complete = offset.zero? && slice.size == total
        relative_path = full_path.delete_prefix(@root + File::SEPARATOR)
        output << "[read receipt: path=#{relative_path.inspect} sha256=#{digest} bytes=#{content.bytesize} lines=#{total} " \
                  "shown=#{slice.size} offset=#{offset} content=#{content_complete ? "full" : "partial"} " \
                  "next_offset=#{offset + slice.size < total ? offset + slice.size : 'none'} digest_scope=whole_file]"
      end
    end
  end
end
