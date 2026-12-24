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
    # RAILS/test/map_contract_test.rb (c72d7d6a); ARCHITECTURE.md carries the
    # per-tree file counts that pass 2 of the fix ledger corrected. Both were
    # deleted with f4ba488c, which also dropped them from this list without
    # touching the map contract; restoring the files and the entries is what
    # keeps both tests honest.
    native = %w[.claude .editorconfig .gitattributes .githooks .github .gitignore
                AGENTS.md ARCHITECTURE.md CLAUDE.md GEMINI.md GLM.md MAP.md QWEN.md README.md
                TODO.md]
    # TODO.archive.md holds the finished sections of TODO.md. It is the one
    # ledger's history, written only by `master todo --archive`, and it takes
    # no new work: ROOT-TODO-01 still has one queue.
    native << "TODO.archive.md" 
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
