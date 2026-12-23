# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/probe"

class TestProbe < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_every_host_resolves_to_this_machine
    options = nil
    launch = ->(**given) { options = given.fetch(:browser_options); raise IOError, "no browser in this test" }
    require "ferrum"
    Ferrum::Browser.stub(:new, launch) do
      %w[http://localhost:3000/ http://192.0.2.1/ http://markedsplass.brgen.no/].each do |url|
        assert_raises(IOError) { Master::Probe.new(root: @dir, url: url, selectors: [".x"]).run }
        assert_equal "MAP * 127.0.0.1", options.fetch("host-resolver-rules"), url
      end
    end
  end

  def test_source_hints_point_at_the_stylesheet_line_that_carries_the_selector
    css = File.join(@dir, "RAILS", "city", "app", "assets", "stylesheets")
    FileUtils.mkdir_p(css)
    File.write(File.join(css, "_rail.scss"), ".x {}\nbody.market  .deal-grid.rail {\n  grid-template-columns: none;\n}\n")
    assert_equal ["RAILS/city/app/assets/stylesheets/_rail.scss:2"],
                 Master::Probe.source_hints(@dir, "body.market .deal-grid.rail")
    assert_empty Master::Probe.source_hints(@dir, "*, ::before, ::after")
    assert_empty Master::Probe.source_hints(@dir, "p"), "a tag name is not a letter inside another word"
  end

  def test_a_probe_needs_a_url_a_selector_and_a_known_theme
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "", selectors: [".x"]) }
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "http://a.no/", selectors: []) }
    assert_raises(ArgumentError) { Master::Probe.new(root: @dir, url: "http://a.no/", selectors: [".x"], theme: "sepia") }
  end

  def test_the_commit_hook_allows_exactly_the_root_contract_projections
    hook = File.read(File.expand_path("../../.githooks/pre-commit", __dir__), encoding: "UTF-8")
    listed = hook[/CONTRACT_PROJECTIONS = %w\[(.*?)\]/m, 1].split
    root_entries = Master::Constitution::ENTRY_PATHS.reject { |path| path.start_with?("MASTER/") }
    assert_equal root_entries.sort, listed.sort
  end
end

# Exercise actual hooks against an isolated Git history, never the operator's index.
class TestGitHooks < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    @repo = File.join(@tmp, "repo")
    @hooks = File.join(@tmp, "hooks")
    FileUtils.mkdir_p([@repo, @hooks])
    source = File.expand_path("../../.githooks", __dir__)
    %w[pre-commit pre-push post-commit post-rewrite].each do |name|
      FileUtils.cp(File.join(source, name), @hooks)
    end
    git("init", "-q")
    git("config", "core.hooksPath", File.join(@tmp, "disabled"))
    git("config", "user.email", "fixture@example.invalid")
    git("config", "user.name", "Fixture")
    git("commit", "--allow-empty", "-qm", "base")
    @base = git("rev-parse", "HEAD").strip
  end

  def teardown = FileUtils.remove_entry(@tmp)

  def test_cross_tree_permission_is_explicit
    %w[MASTER RAILS].each do |tree|
      FileUtils.mkdir_p(File.join(@repo, tree))
      File.write(File.join(@repo, tree, "a.rb"), "x = 1\n")
    end
    git("add", ".")
    output, status = hook("pre-commit")
    refute status.success?
    assert_includes output, "MASTER_GIT_CROSS_TREE=1"
    output, status = hook("pre-commit", { "MASTER_GIT_CROSS_TREE" => "1" })
    assert status.success?, output
  end

  def test_session_ledger_survives_rewrite_and_rejects_foreign_push
    env = { "MASTER_GIT_SESSION" => "fixture" }
    commits = %w[one two].map do |subject|
      git("commit", "--allow-empty", "-qm", subject)
      output, status = hook("post-commit", env)
      assert status.success?, output
      git("rev-parse", "HEAD").strip
    end
    ledger = File.join(@repo, ".git", "master-session-commits")
    assert_equal commits.map { |sha| "fixture #{sha}" }, File.readlines(ledger, chomp: true)
    input = "refs/heads/main #{commits.last} refs/heads/main #{@base}\n"
    output, status = hook("pre-push", env, input)
    assert status.success?, output
    # One publication path for every route: a free-route session pushes to
    # main through the same gates as any other, because the constitution
    # grants free tiers direct publication and forbids pull-request branches.
    output, status = hook("pre-push", env.merge("MASTER_MODEL" => "relay:any"), input)
    assert status.success?, output
    refute_includes output, "PR branch"
    output, status = hook("pre-push", { "MASTER_GIT_SESSION" => "other" }, input)
    refute status.success?
    assert_includes output, "MASTER_GIT_PUSH_ALL=1"
    replacement = "a" * 40
    output, status = hook("post-rewrite", {}, "#{commits.first} #{replacement}\n")
    assert status.success?, output
    assert_includes File.readlines(ledger, chomp: true), "fixture #{replacement}"
  end

  def test_a_patch_recorded_twice_is_refused
    duplicate_patch_history
    output, status = hook("pre-push", {}, push_line)
    refute status.success?
    assert_includes output, "the same patch is recorded twice"
    output, status = hook("pre-push", { "MASTER_GIT_SKIP_DUP_GUARD" => "1" }, push_line)
    refute_includes output, "the same patch is recorded twice"
  end

  def test_the_trees_a_push_touches_must_pass_the_detectors
    commit_master_file
    write_master_stub(1)
    output, status = hook("pre-push", {}, push_line)
    refute status.success?
    assert_includes output, "check MASTER failed"
    write_master_stub(0)
    output, status = hook("pre-push", {}, push_line)
    assert status.success?, output
  end

  private

  def push_line
    "refs/heads/main #{git("rev-parse", "HEAD").strip} refs/heads/main #{@base}\n"
  end

  # add, revert, re-add: the first and third commits carry the same patch.
  def duplicate_patch_history
    File.write(File.join(@repo, "a.rb"), "x = 1\n")
    git("add", "a.rb")
    git("commit", "-qm", "add a")
    git("revert", "--no-edit", "HEAD")
    git("cherry-pick", "HEAD~1")
  end

  def commit_master_file
    FileUtils.mkdir_p(File.join(@repo, "MASTER", "bin"))
    File.write(File.join(@repo, "MASTER", "a.rb"), "x = 1\n")
    git("add", "MASTER")
    git("commit", "-qm", "touch MASTER")
  end

  def write_master_stub(code)
    path = File.join(@repo, "MASTER", "bin", "master")
    File.write(path, "#!/bin/sh\nexit #{code}\n")
    File.chmod(0o755, path)
  end

  def git(*args)
    output, status = Open3.capture2e("git", *args, chdir: @repo)
    assert status.success?, output
    output
  end

  def hook(name, env = {}, input = "")
    # The operator's own override flags and model route must not affect the fixture.
    clean = ENV.keys.grep(/\A(?:MASTER_GIT_|MASTER_(?:MODEL|FREE_MODEL|FIX_FREE_ONLY)\z|CLAUDE_CODE_SESSION_ID\z)/).to_h { |key| [key, nil] }
    Open3.capture2e(clean.merge(env), RbConfig.ruby, File.join(@hooks, name), chdir: @repo, stdin_data: input)
  end
end
