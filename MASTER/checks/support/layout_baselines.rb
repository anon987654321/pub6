# frozen_string_literal: true

require "json"
require "fileutils"
require_relative "../../lib/io/atomic_write"

module Deploy
  # One JSON catalog per app and viewport. Entries retain their canonical surface IDs.
  class LayoutBaselines
    Reference = Data.define(:path, :id, :packed) do
      def to_s = packed ? "#{path}##{id}" : path
    end
    Change = Data.define(:before, :after)

    def initialize(directory:)
      @directory = directory
    end

    def reference(id)
      app, label, viewport = id.split("/")
      unless [app, label, viewport].all? { |part| part&.match?(/\A[a-z0-9_-]+\z/i) } && id.count("/") == 2
        raise ArgumentError, "invalid layout surface ID: #{id.inspect}"
      end

      packed = Reference.new(File.join(@directory, "#{app}-#{viewport}.json"), id, true)
      legacy = File.join(@directory, "#{app}-#{label}-#{viewport}.json")
      return Reference.new(legacy, id, false) if File.file?(legacy) && read(packed).nil?

      packed
    end

    def read(reference)
      document = parse(read_bytes(reference.path), reference)
      entry(document, reference)
    end

    # Serialize both baseline writers without adding a lock file to the checkout.
    def with_write_lock
      FileUtils.mkdir_p(@directory)
      File.open(@directory, File::RDONLY) do |directory|
        raise IOError, "could not lock layout baselines" unless directory.flock(File::LOCK_EX)

        yield
      end
    end

    # Called under the write lock. Validate all expected entries before writing.
    def write(changes)
      attempted = []

      replacements(changes).each do |path, before, after|
        raise IOError, "layout catalog changed during update: #{path}" unless read_bytes(path) == before

        attempted << [path, before, after]
        Master::Io::AtomicWrite.write_atomic(path, after)
      end
      yield if block_given?
    rescue StandardError
      restore(attempted) if attempted
      raise
    end

    private

    def replacements(changes)
      changes.group_by { |reference, _change| reference.path }.map do |path, rows|
        before = read_bytes(path)
        document = parse(before, rows.first.first)
        after = revised_document(document, rows)
        [path, before, JSON.pretty_generate(after) + "\n"]
      end
    end

    def read_bytes(path)
      File.binread(path) if File.exist?(path)
    end

    def parse(bytes, reference)
      return unless bytes

      document = JSON.parse(bytes)
      return index_catalog(document, reference.path) if reference.packed

      raise JSON::ParserError, "layout baseline #{reference.path} must be a JSON object" unless document.is_a?(Hash)

      document
    end

    def index_catalog(document, path)
      raise JSON::ParserError, "layout catalog #{path} must be a JSON array" unless document.is_a?(Array)

      document.each_with_object({}) do |row, index|
        id = row.delete("surface") if row.is_a?(Hash)
        unless id.is_a?(String) && !id.empty? && !index.key?(id)
          raise JSON::ParserError, "invalid or duplicate surface ID in #{path}"
        end

        index[id] = row
      end
    end

    def entry(document, reference)
      reference.packed ? document&.[](reference.id) : document
    end

    def revised_document(document, rows)
      rows.each do |reference, change|
        next if entry(document, reference) == change.before

        raise IOError, "layout baseline changed since comparison: #{reference}"
      end

      reference, change = rows.first
      return change.after unless reference.packed

      updates = rows.to_h { |ref, row| [ref.id, row.after] }
      (document || {}).merge(updates).sort.map { |id, snapshot| { "surface" => id }.merge(snapshot) }
    end

    def restore(attempted)
      attempted.reverse_each do |path, before, after|
        next unless read_bytes(path) == after

        if before
          Master::Io::AtomicWrite.write_atomic(path, before)
        else
          File.unlink(path)
        end
      end
    end
  end
end
