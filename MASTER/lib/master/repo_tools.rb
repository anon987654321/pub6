# frozen_string_literal: true

require "open3"

module Master
  # Two shell chores this tree forbids doing with grep and friends, done in
  # Ruby: searching tracked files, and choosing which tests a change touches.
  module RepoTools
    module_function

    # Names every app has many of: they select every test, and so select nothing.
    GENERIC = %w[application routes schema index show create update destroy layout helper controller
                 header footer legal].freeze

    def tracked(root, paths = [])
      out, status = Open3.capture2("git", "-C", root, "ls-files", "-z", "--", *paths)
      raise ArgumentError, "git ls-files failed in #{root}" unless status.success?

      out.split("\0").reject { |path| path.match?(/\.(png|jpe?g|webp|gif|ico|woff2?|ttf|otf|pdf|zip|gz|sqlite3?|db)\z/i) }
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

          hits.size < limit ? hits << "#{path}:#{number}: #{line.chomp.strip[0, 240]}" : more += 1
        end
      rescue ArgumentError, Errno::ENOENT, Errno::EISDIR
        next
      end
      [hits, more]
    end

    def changed(root)
      diff, = Open3.capture2("git", "-C", root, "diff", "--name-only", "HEAD")
      untracked, = Open3.capture2("git", "-C", root, "ls-files", "--others", "--exclude-standard")
      (diff.lines + untracked.lines).map(&:strip).reject(&:empty?).uniq
    end

    # Test files that mention a changed file by its stem, per runner. A
    # selection to iterate quickly, never proof: the full suites still run
    # before a commit.
    def affected(root, changes = changed(root))
      changes = changes.reject { |path| path.match?(/\.(png|jpe?g|webp|gif)\z/i) }
      commands = {}
      commands["MASTER"] = %w[rake test] if changes.any? { |path| path.start_with?("MASTER/") }
      shared = changes.select { |path| path.start_with?("RAILS/__shared/") }
      apps = Dir[File.join(root, "RAILS", "*", "bin", "rails")].map { |rails| rails.split("/")[-3] }.sort
      apps.each do |app|
        # An app sees its own files and __shared; another app's change cannot touch it.
        pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/#{app}/") } + shared)
        next unless pattern

        tests = tracked(root, ["RAILS/#{app}/test", "RAILS/#{app}/engines"])
                .select { |path| path.end_with?("_test.rb") && !path.include?("/system/") }
                .select { |path| path.match?(pattern) || File.read(File.join(root, path)).match?(pattern) }
        commands["RAILS/#{app}"] = ["bin/rails", "test", *tests.map { |path| path.delete_prefix("RAILS/#{app}/") }] unless tests.empty?
      end
      pattern = stem_pattern(changes.select { |path| path.start_with?("RAILS/") })
      contracts = pattern ? tracked(root, ["RAILS/test"]).select { |path| path.end_with?("_test.rb") && File.read(File.join(root, path)).match?(pattern) } : []
      commands["RAILS"] = ["ruby", "-e", "ARGV.each { |file| load file }", *contracts.map { |path| path.delete_prefix("RAILS/") }] unless contracts.empty?
      commands
    end

    def stem_pattern(paths)
      stems = paths.map { |path| File.basename(path).sub(/\A_/, "").sub(/(\.[a-z]+)+\z/, "") }
                   .reject { |stem| stem.size < 6 || GENERIC.include?(stem) }.uniq
      /(?<![a-z0-9_])(?:#{Regexp.union(stems).source})(?![a-z0-9])/ unless stems.empty?
    end
  end
end
