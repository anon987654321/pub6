# frozen_string_literal: true

require "open3"
require "pathname"
require "set"
require_relative "copyable"

module Master
  # Two shell chores this tree forbids doing with grep and friends, done in
  # Ruby: searching tracked files, and choosing which tests a change touches.
  module RepoTools
    module_function

    # Names every app has many of: they select every test, and so select nothing.
    GENERIC = %w[application routes schema index show create update destroy layout helper controller
                 header footer legal].freeze

    def tracked(root, paths = [])
      root = File.realpath(root)
      out, status = Open3.capture2("git", "-C", root, "ls-files", "-z", "--", *paths)
      raise ArgumentError, "git ls-files failed in #{root}" unless status.success?

      out.split("\0").select { |path| working_text?(root, path) }
    end

    # Git lists index entries, not necessarily current regular files. Both
    # commands inspect worktree bytes; a removed file is not a test target.
    def working_text?(root, path)
      return false if path.match?(/\.(png|jpe?g|webp|gif|ico|woff2?|ttf|otf|pdf|zip|gz|sqlite3?|db)\z/i)

      full = File.join(root, path)
      File.lstat(full).file? && File.realpath(full).start_with?("#{root}/")
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    # Paths as an operator types them, relative to where they stand, or else
    # to the root. A path found in neither raises rather than matching
    # nothing, so a mistyped path never reads as a clean search.
    def pathspecs(root, paths, cwd: Dir.pwd, globs: true)
      top = File.realpath(root)
      paths.map do |path|
        next path if globs && path.match?(/[*?\[]/)

        here = File.expand_path(path, cwd)
        if File.exist?(here)
          relative = Pathname(File.realpath(here)).relative_path_from(Pathname(top)).to_s
          raise ArgumentError, "#{path} lies outside #{root}" if relative == ".." || relative.start_with?("../")

          relative
        elsif File.exist?(File.join(top, path))
          relative = Pathname(File.realpath(File.join(top, path))).relative_path_from(Pathname(top)).to_s
          raise ArgumentError, "#{path} lies outside #{root}" if relative == ".." || relative.start_with?("../")

          relative
        else
          raise ArgumentError, "no such path: #{path}"
        end
      end
    end

    # Explicit read, not a context tool. Do not print partial or terminal-control
    # bytes. The caller gets either the original text or a refusal.
    def read_file(root, path)
      relative = pathspecs(root, [path], globs: false).fetch(0)
      raise ArgumentError, "not a tracked text file: #{relative}" unless tracked(root, [":(literal)#{relative}"]).include?(relative)

      full = File.join(root, relative)
      File.open(full, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        raise ArgumentError, "not a regular file: #{relative}" unless file.stat.file?

        text = (file.read(Scan::MAX_BYTES + 1) || "").force_encoding(Encoding::UTF_8)
        raise ArgumentError, "larger than #{Scan::MAX_BYTES} bytes: #{relative}" if text.bytesize > Scan::MAX_BYTES
        if !text.valid_encoding? || text.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\u009f]|\r(?!\n)/)
          raise ArgumentError, "not safe UTF-8 text: #{relative}"
        end

        text
      end
    end

    # Matching lines as "path:line: text", at most limit of them; the count of
    # the rest is returned too, so a bounded view says what it left out.
    def grep(root, pattern, paths = [], limit: 200)
      regex = Regexp.new(pattern)
      hits = []
      more = 0
      tracked(root, paths).each do |path|
        File.foreach(File.join(root, path)).with_index(1) do |line, number|
          next unless line.valid_encoding? && line.match?(regex)

          hits.size < limit ? hits << "#{Copyable.path(path, line: number)}: #{line.chomp}" : more += 1
        end
      rescue ArgumentError, Errno::ENOENT, Errno::EISDIR
        next
      end
      [hits, more]
    end

    def changed(root, base: nil)
      targets = ["HEAD"]
      if base
        revision, _error, status = Open3.capture3("git", "-C", root, "rev-parse", "--verify", "--end-of-options", "#{base}^{commit}")
        raise ArgumentError, "unknown change base: #{base}" unless status.success?

        targets.unshift("#{revision.strip}...HEAD")
      end
      diffs = targets.map { |target| Open3.capture2("git", "-C", root, "diff", "--name-only", "-z", target) }
      untracked, untracked_status = Open3.capture2("git", "-C", root, "ls-files", "-z", "--others", "--exclude-standard")
      unless diffs.all? { |_, status| status.success? } && untracked_status.success?
        raise ArgumentError, "git change inventory failed in #{root}"
      end

      (diffs.flat_map { |diff, _| diff.split("\0") } + untracked.split("\0")).uniq
    end

    # Test files that mention a changed file by its stem, per runner. A
    # selection to iterate quickly, never proof: the full suites still run
    # before a commit.
    def affected(root, changes = changed(root))
      changes = changes.reject { |path| path.match?(/\.(png|jpe?g|webp|gif)\z/i) }
      commands = {}
      commands["MASTER"] = %w[rake test] if changes.any? { |path| path.start_with?("MASTER/") }
      shared = changes.select { |path| path.start_with?("RAILS/__shared/") }
      shared_test = shared.select { |path| path.start_with?("RAILS/__shared/test/") }
      apps = Dir[File.join(root, "RAILS", "*", "bin", "rails")].map { |rails| rails.split("/")[-3] }.sort
      apps.each do |app|
        # An app sees its own files and __shared; another app's change cannot touch it.
        pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/#{app}/") } + shared)
        next unless pattern || shared_test.any?

        tests = tracked(root, ["RAILS/#{app}/test", "RAILS/#{app}/engines"])
                .select { |path| path.end_with?("_test.rb") }
                .select do |path|
                  (pattern && (path.match?(pattern) || matches_source?(root, path, pattern))) ||
                    loads_test_support?(root, path, shared_test)
                end
        commands["RAILS/#{app}"] = ["bin/rails", "test", *tests.map { |path| path.delete_prefix("RAILS/#{app}/") }] unless tests.empty?
      end
      pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/") })
      contracts = pattern ? tracked(root, ["RAILS/test"]).select { |path| path.end_with?("_test.rb") && matches_source?(root, path, pattern) } : []
      commands["RAILS"] = ["ruby", "-e", "ARGV.each { |file| load file }", *contracts.map { |path| path.delete_prefix("RAILS/") }] unless contracts.empty?
      commands
    end

    def loads_test_support?(root, path, support_paths, seen = Set.new)
      return false if support_paths.empty? || !seen.add?(path)

      required_test_files(root, path).any? do |dependency|
        support_paths.include?(dependency) || loads_test_support?(root, dependency, support_paths, seen)
      end
    end

    def required_test_files(root, path)
      source = File.read(File.join(root, path))
      source.scan(/^\s*require(_relative)?\s*\(?\s*["']([^"']+)["']/).filter_map do |relative, name|
        candidates = if relative
                       [File.expand_path("#{name}.rb", File.dirname(File.join(root, path)))]
                     elsif %w[test_helper application_system_test_case].include?(name)
                       [File.join(root, File.dirname(path), "#{name}.rb"),
                        File.join(root, "RAILS", path.split("/")[1], "test", "#{name}.rb")]
                     else
                       []
                     end
        candidates.filter_map do |candidate|
          next unless File.file?(candidate)

          dependency = Pathname(candidate).relative_path_from(Pathname(root)).to_s
          dependency if test_support_path?(dependency)
        end
      end.flatten.uniq
    rescue Errno::ENOENT, Errno::ENOTDIR
      []
    end

    def test_support_path?(path)
      path.start_with?("RAILS/__shared/test/") || path.match?(%r{\ARAILS/[^/]+/(?:test|engines/.+/test)/})
    end

    def matches_source?(root, path, pattern)
      File.read(File.join(root, path)).match?(pattern)
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    def stem_pattern(paths)
      stems = paths.map { |path| File.basename(path).sub(/\A_/, "").sub(/(\.[a-z]+)+\z/, "") }
                   .reject { |stem| stem.size < 6 || GENERIC.include?(stem) }.uniq
      /(?<![a-z0-9_])(?:#{Regexp.union(stems).source})(?![a-z0-9])/ unless stems.empty?
    end
  end
end
