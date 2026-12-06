# frozen_string_literal: true

require_relative "helper"

# Size is a review signal. Capabilities and clarity outrank arbitrary ceilings.
class TestBudget < Minitest::Test
  def test_runtime_size_is_reported
    files = Dir[File.join(Master::ROOT, "{lib,bin}", "**", "*")].select { |f| File.file?(f) }
    refute_empty files
    lines = files.sum { |f| File.foreach(f).count }
    warn "craft0: runtime #{files.size} files, #{lines} lines (advisory)"
  end

  def test_repository_has_only_five_project_directories
    root = File.expand_path("..", Master::ROOT)
    projects = Dir.children(root).reject { |name| name.start_with?(".") }
                  .select { |name| File.directory?(File.join(root, name)) }.sort
    assert_equal %w[BIZ MASTER OPENBSD RAILS STUDIO], projects
  end

  def test_runtime_has_no_gem_dependencies
    refute File.exist?(File.join(Master::ROOT, "Gemfile")), "the runtime uses only Ruby's standard library"
  end
end
