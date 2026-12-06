# frozen_string_literal: true

require_relative "helper"

class TestFix < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    git_repo(@dir)
    File.write(File.join(@dir, "a.rb"), "def load\n  parse\nrescue StandardError\nend\n")
    File.write(File.join(@dir, "b.rb"), "x = 1\n")
    commit_all(@dir)
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger)
    @log = quiet_log
  end

  def teardown = FileUtils.rm_r(@dir)

  def fix(provider = nil)
    agent = provider && -> { Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: @log) }
    Master::Fix.new(root: @dir, tools: @tools, ledger: @ledger, agent: agent, log: @log)
  end

  def test_refuses_outside_git
    Dir.mktmpdir { |dir| assert_equal "REFUSED", Master::Fix.new(root: dir, tools: @tools, ledger: @ledger, log: @log).run.status }
  end

  def test_offline_lists_findings_and_changes_nothing
    result = fix.run(%w[a.rb b.rb])
    assert_equal "INCONCLUSIVE", result.status
    assert(@log.lines.any? { |l| l.include?("a.rb:3: ruby_silent_rescue") })
  end

  def test_clean_tree_without_core_paths_refuses_whole_repo_default
    result = fix.run
    assert_equal "REFUSED", result.status
  end

  def test_scope_prefers_uncommitted_changes
    File.write(File.join(@dir, "b.rb"), "x = 2\n")
    fix.run
    assert_includes @log.lines, "fix0: scope 1 files from uncommitted changes"
  end

  def test_clean_tree_with_core_layout_prefers_constitutional_core
    FileUtils.mkdir_p(File.join(@dir, "lib"))
    File.write(File.join(@dir, "lib", "core.rb"), "x = 1\n")
    File.write(File.join(@dir, "cargo.rb"), "y = 1\n")
    commit_all(@dir)
    fix.run
    assert_includes @log.lines, "fix0: scope 1 files from constitutional core"
  end

  def test_untracked_files_are_refused_by_name
    File.write(File.join(@dir, "new.rb"), "y = 1\n")
    fix.run(["new.rb"])
    assert_includes @log.lines, "fix0: REFUSED 1 untracked files; commit them first"
  end

  def test_deleted_files_are_named_and_left_alone
    File.delete(File.join(@dir, "a.rb"))
    File.write(File.join(@dir, "b.rb"), "x = 2\n")
    assert_equal "INCONCLUSIVE", fix.run.status
    assert_includes @log.lines, "fix0: left alone 1 deleted files: a.rb"
    refute File.exist?(File.join(@dir, "a.rb"))
  end

  def test_inconclusive_review_is_not_reported_as_pass
    File.write(File.join(@dir, "a.rb"), "x = 3\n")
    commit_all(@dir)
    result = fix(ScriptedProvider.new(say("Nothing observed.\n\nstatus: INCONCLUSIVE"))).run(%w[a.rb])
    assert_equal "INCONCLUSIVE", result.status
  end

  def test_unread_file_cannot_pass_a_repair_review
    File.write(File.join(@dir, "Rakefile"), "task(:test) { puts 'ok' }\n")
    commit_all(@dir)
    provider = ScriptedProvider.new(act(call("read", { "path" => "a.rb" })), say("Reviewed.\n\nstatus: PASS"))
    result = fix(provider).run(["b.rb"])
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/final content not read: b.rb/, result.reason)
  end

  def test_perceptual_scope_requires_rendered_evidence
    File.write(File.join(@dir, "Rakefile"), "task(:test) { puts 'ok' }\n")
    File.write(File.join(@dir, "page.html"), "<!doctype html>\n<p>Text</p>\n")
    commit_all(@dir)
    provider = ScriptedProvider.new(act(call("read", { "path" => "page.html" })), say("Read.\n\nstatus: PASS"))
    result = fix(provider).run(["page.html"])
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/rendered or listening evidence unavailable/, result.reason)
  end

  def test_repair_then_rescan_reaches_pass
    good = "def load\n  parse\nrescue JSON::ParserError => e\n  warn(e.message)\nend\n"
    provider = ScriptedProvider.new(
      act(call("write", { "path" => "a.rb", "content" => good })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("Rescue now names its error and reports it; ruby -c passes.\n\nstatus: PASS")
    )
    result = fix(provider).run(%w[a.rb])
    assert_equal "INCONCLUSIVE", result.status, "no Rakefile, so the change is unverified by tests"
    assert(@log.lines.any? { |l| l.include?("changed a.rb") })
    assert_empty Master::Scan.new(%w[a.rb b.rb], root: @dir).run.findings
  end

  def test_verify_walks_up_to_the_nearest_owner
    app = File.join(@dir, "amber")
    FileUtils.mkdir_p(File.join(app, "lib"))
    File.write(File.join(app, "Rakefile"), "task :default\n")
    File.write(File.join(app, "lib", "x.rb"), "x = 1\n")
    commit_all(@dir)
    File.write(File.join(app, "lib", "x.rb"), "x = 2\n")
    result = fix(ScriptedProvider.new(say("Nothing to change.\n\nstatus: INCONCLUSIVE"))).run(%w[amber/lib/x.rb])
    assert_equal "INCONCLUSIVE", result.status, "amber's suite owns the change, not the repository root"
    assert(@log.lines.any? { |l| l.start_with?("fix0: verify amber: rake test:") })
  end

  def test_verify_prefers_the_operator_hook_and_runs_it
    app = File.join(@dir, "amber")
    FileUtils.mkdir_p(File.join(app, ".master"))
    File.write(File.join(app, "Rakefile"), "task :default\n")
    hook = File.join(app, ".master", "verify")
    File.write(hook, "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, hook)
    File.write(File.join(app, "x.rb"), "x = 1\n")
    commit_all(@dir)
    File.write(File.join(app, "x.rb"), "x = 2\n")
    fix(ScriptedProvider.new(say("status: INCONCLUSIVE"))).run(%w[amber/x.rb])
    assert(@log.lines.any? { |l| l.start_with?("fix0: verify amber: ./.master/verify: PASS") })
  end

  def test_verify_without_any_marker_reports_no_test_command
    File.write(File.join(@dir, "b.rb"), "x = 2\n")
    fix(ScriptedProvider.new(say("status: INCONCLUSIVE"))).run(%w[b.rb])
    assert(@log.lines.any? { |l| l.include?("no test command found") })
  end

  def test_verify_covers_each_changed_owner
    FileUtils.mkdir_p([File.join(@dir, "amber"), File.join(@dir, "brgen")])
    %w[amber brgen].each do |app|
      File.write(File.join(@dir, app, "Rakefile"), "task :default\n")
      File.write(File.join(@dir, app, "x.rb"), "x = 1\n")
    end
    commit_all(@dir)
    File.write(File.join(@dir, "amber", "x.rb"), "x = 2\n")
    File.write(File.join(@dir, "brgen", "x.rb"), "x = 2\n")
    fix(ScriptedProvider.new(say("status: INCONCLUSIVE"))).run(%w[amber/x.rb brgen/x.rb])
    %w[amber brgen].each do |app|
      assert(@log.lines.any? { |l| l.include?("verify #{app}: rake test:") })
    end
  end

  def test_verify_runs_every_owner_even_when_one_fails
    FileUtils.mkdir_p([File.join(@dir, "amber"), File.join(@dir, "brgen")])
    File.write(File.join(@dir, "amber", "Rakefile"), "task :default\n") # rake test: no such task, fails
    File.write(File.join(@dir, "brgen", "Rakefile"), "task :test\n")    # no-op task, exits 0
    %w[amber brgen].each { |app| File.write(File.join(@dir, app, "x.rb"), "x = 1\n") }
    commit_all(@dir)
    File.write(File.join(@dir, "amber", "x.rb"), "x = 2\n")
    File.write(File.join(@dir, "brgen", "x.rb"), "x = 2\n")
    fix(ScriptedProvider.new(say("status: INCONCLUSIVE"))).run(%w[amber/x.rb brgen/x.rb])
    assert(@log.lines.any? { |l| l.include?("verify amber: rake test: FAIL") })
    assert(@log.lines.any? { |l| l.include?("verify brgen: rake test: PASS") }, "a failed owner must not stop the others")
  end
end
