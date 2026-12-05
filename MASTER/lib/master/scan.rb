# frozen_string_literal: true

require "open3"

module Master
  # Runs every applicable detector over a set of files. Nothing leaves the
  # population silently: binaries, oversized files and fixtures are reported.
  class Scan
    MAX_BYTES = 1_000_000
    FIXTURE_DIR = "test/fixtures/laws/"

    attr_reader :findings, :skipped, :files

    # Files under the given paths: git's view (tracked plus unignored) when
    # inside a work tree, the filesystem otherwise.
    def self.files(root, paths = ["."])
      out, status = Open3.capture2("git", "-C", root, "ls-files", "-co", "--exclude-standard", "-z", "--", *paths)
      list = if status.success?
               out.split("\0")
             else
               paths.flat_map { |p| File.file?(File.join(root, p)) ? [p] : Dir.glob("#{p}/**/*", base: root) }
             end
      list.select { |p| File.file?(File.join(root, p)) }.sort.uniq
    end

    def initialize(files, root:)
      @root = root
      @files = files
      @findings = []
      @skipped = {}
    end

    def run(laws = Law.all)
      @files.each do |path|
        text = readable(path)
        next unless text

        laws.each { |law| @findings.concat(law.check(path, text)) }
      end
      self
    end

    def by_file = findings.group_by(&:path)

    private

    def readable(path)
      full = File.join(@root, path)
      return skip(path, "law fixture, written to be caught") if path.start_with?(FIXTURE_DIR, "MASTER/#{FIXTURE_DIR}")
      return skip(path, "missing from disk") unless File.file?(full)
      return skip(path, "larger than #{MAX_BYTES} bytes") if File.size(full) > MAX_BYTES

      bytes = File.binread(full)
      return skip(path, "binary") if bytes.include?("\0")

      text = bytes.force_encoding(Encoding::UTF_8)
      text.valid_encoding? ? text : skip(path, "not valid UTF-8")
    end

    def skip(path, reason)
      @skipped[path] = reason
      nil
    end
  end
end
