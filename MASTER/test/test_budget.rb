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
    paths = IO.popen(["git", "-C", root, "ls-files", "-z"], &:read).split("\0")
    roots = paths.map { |path| path.split("/").first }.uniq.sort
    projects = %w[BIZ MASTER OPENBSD RAILS STUDIO]
    # MAP.md routes a fresh session in one screen and is contract-enforced by
    # RAILS/test/map_contract_test.rb (c72d7d6a). mov.rb is a standalone
    # operator downloader at the root, with staging and magnet directories
    # relative to its own location (95f3b932); it belongs to no project tree
    # and no Rails contract speaks for it. Both are deliberate native root
    # entries, for their own reasons.
    native = %w[.claude .cursor .cursorlaws .editorconfig .gitattributes .githooks .github .gitignore
                AGENTS.md ARCHITECTURE.md CLAUDE.md GEMINI.md GLM.md MAP.md QWEN.md README.md mov.rb]
    assert_equal projects, roots & projects
    assert_empty roots - projects - native, "unexpected repository root entries"
  end

  def test_the_root_proposal_cannot_return
    root = File.expand_path("..", Master::ROOT)
    refute File.exist?(File.join(root, "SWEEP.md")),
           "the sweep disposition lives in MASTER/COUNCIL_LOGS/sweep_critique_02203f7.md, not at the root"
  end

  def test_runtime_has_no_gem_dependencies
    refute File.exist?(File.join(Master::ROOT, "Gemfile")), "the runtime uses only Ruby's standard library"
  end
end
