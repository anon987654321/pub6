# frozen_string_literal: true

require_relative "helper"

# Size is a review signal. Capabilities and clarity outrank arbitrary ceilings.
class TestBudget < Minitest::Test
  # The optional pub5 check/council support carries its own Gemfile. The
  # minimal kernel still uses only the standard library; check its requires.
  RUNTIME_GLOBS = ["lib/master.rb", "lib/master/**/*", "bin/**/*"].freeze

  def runtime_files
    RUNTIME_GLOBS.flat_map { |glob| Dir[File.join(Master::ROOT, glob)] }
                  .select { |f| File.file?(f) }
                  .uniq
  end

  def test_runtime_size_is_reported
    files = Dir[File.join(Master::ROOT, "{lib,bin}", "**", "*")].select { |f| File.file?(f) }
    refute_empty files
    lines = files.sum { |f| File.foreach(f).count }
    warn "craft0: runtime #{files.size} files, #{lines} lines (advisory)"
  end

  def test_repository_has_only_five_project_directories
    root = File.expand_path("..", Master::ROOT)
    paths = IO.popen(["git", "-C", root, "ls-files", "-z"], &:read).split("\0")
    directories = paths.grep(%r{/}).map { |path| path.split("/").first }.uniq.sort
    projects = directories - %w[.cursor .githooks .github]
    assert_equal %w[BIZ MASTER OPENBSD RAILS STUDIO], projects
  end

  def test_runtime_has_no_gem_dependencies
    gem_require = /^\s*require\s+["'](?:bundler|ruby_llm|chunky_png|sqlite3|sinatra|rack)/
    refute runtime_files.any? { |file| File.read(file).match?(gem_require) },
           "the runtime uses only Ruby's standard library"
  end
end
