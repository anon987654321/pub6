# frozen_string_literal: true

require "open3"
require "digest"

module Master
  # Runs every applicable detector over a set of files. Nothing leaves the
  # population silently: binaries, oversized files and fixtures are reported.
  class Scan
    MAX_BYTES = 1_000_000
    FIXTURE_DIR = "test/fixtures/laws/"
    FIXTURE_REASON = "law fixture, written to be caught"

    def self.fixture?(path) = path.start_with?(FIXTURE_DIR, "MASTER/#{FIXTURE_DIR}")

    attr_reader :findings, :skipped, :files, :detector_laws

    # Files under the given paths: git's view (tracked plus unignored) when
    # inside a work tree, the filesystem otherwise.
    def self.files(root, paths = ["."])
      root = File.realpath(root)
      paths = paths.map do |path|
        full = File.expand_path(path, root)
        raise ArgumentError, "scope outside checkout: #{path}" unless full == root || full.start_with?("#{root}/")

        full == root ? "." : full.delete_prefix("#{root}/")
      end
      return [] if paths.empty?

      out, status = Open3.capture2("git", "--literal-pathspecs", "-C", root, "ls-files", "-co", "--exclude-standard", "-z", "--", *paths)
      list = if status.success?
               out.split("\0")
             else
               paths.flat_map do |path|
                 full = File.join(root, path)
                 File.directory?(full) ? Dir.glob("**/*", base: full, flags: File::FNM_DOTMATCH)
                   .select { |entry| File.file?(File.join(full, entry)) }
                   .map { |entry| path == "." ? entry : File.join(path, entry) } : [path]
               end
             end
      # Missing or empty requested scopes are evidence gaps, not successful scans.
      unmatched = paths.reject { |path| list.any? { |file| path == "." || file == path || file.start_with?("#{path}/") } }
      (list + unmatched).sort.uniq
    end

    def initialize(files, root:, removed: [])
      @root = root
      @files = files
      @removed = removed
      @findings = []
      @skipped = {}
      @detector_laws = {}
    end

    # Only path-and-content detectors may use a mission-local cache.
    # Readability and content identity are observed again on every scan.
    def run(laws = Law.all, cache: nil)
      @files.each do |path|
        full = File.join(@root, path)
        if @removed.include?(path) && !File.exist?(full) && !File.symlink?(full)
          cache&.delete(path)
          next # Receipt-backed absence, not an unscanned file.
        end
        text = readable(path)
        unless text
          cache&.delete(path)
          next
        end

        identity = [@root, Digest::SHA256.hexdigest(text), laws] if cache
        observation = cache&.fetch(path, nil)
        unless observation && observation.first == identity
          applicable = laws.select { |law| law.applies?(path, text) }
          observation = [identity, applicable.map(&:principle).uniq.sort,
                         applicable.flat_map { |law| law.check(path, text) }]
          cache[path] = observation if cache
        end
        @detector_laws[path] = observation[1].dup
        @findings.concat(observation[2].map(&:dup))
      end
      self
    end

    def by_file = findings.group_by(&:path)

    # Reobserve file identity even when reusing an existing detector result.
    # Equal diff statistics alone cannot establish unchanged source.
    def measure
      root = File.realpath(@root)
      bytes = 0
      identities = files.map do |path|
        full = File.join(root, path)
        resolved = File.file?(full) ? File.realpath(full) : nil
        # A skipped external target must not enter the convergence receipt.
        if resolved && resolved.start_with?("#{root}/")
          bytes += File.size(resolved)
          [path, Digest::SHA256.file(resolved).hexdigest]
        else
          [path, nil]
        end
      end
      { findings: findings.map(&:to_s).sort, identities: identities, bytes: bytes, architecture: self.class.architecture(identities) }
    end

    # One inventory, derived from observed identities. Exact equality is a
    # lead, not permission to delete distinct assets, tests or aliases.
    def self.architecture(identities)
      paths = identities.filter_map { |path, digest| path if digest }.uniq.sort
      children = Hash.new { |hash, key| hash[key] = [] }
      paths.each do |path|
        parts = path.split("/")
        parts.each_index do |index|
          parent = parts.take(index).join("/")
          children[parent] << parts[index]
        end
      end
      directories = children.keys.reject(&:empty?).sort
      duplicates = identities.select { |_, digest| digest }.group_by(&:last).values
                             .map { |entries| entries.map(&:first).uniq.sort }.select { |group| group.size > 1 }.sort
      {
        files: paths.size, directories: directories.size,
        depth: paths.map { |path| path.count("/") }.max || 0,
        single_child_directories: directories.select { |path| children.fetch(path).uniq.one? },
        identical_content: duplicates
      }
    end

    def self.architecture_counts(observation)
      counts = observation.transform_values { |value| value.is_a?(Array) ? value.size : value }
      counts.merge(duplicate_excess_paths: observation.fetch(:identical_content).sum { |group| group.size - 1 })
    end

    private

    def readable(path)
      full = File.join(@root, path)
      return skip(path, FIXTURE_REASON) if self.class.fixture?(path)
      return skip(path, "missing or not a regular file") unless File.file?(full)
      return skip(path, "outside checkout") unless File.realpath(full).start_with?("#{File.realpath(@root)}/")
      return skip(path, "larger than #{MAX_BYTES} bytes") if File.size(full) > MAX_BYTES

      bytes = File.binread(full)
      return skip(path, "binary") if bytes.include?("\0")

      text = bytes.force_encoding(Encoding::UTF_8)
      text.valid_encoding? ? text : skip(path, "not valid UTF-8")
    rescue SystemCallError => e
      skip(path, "#{e.class}: #{e.message}")
    end

    def skip(path, reason)
      @skipped[path] = reason
      nil
    end
  end
end
