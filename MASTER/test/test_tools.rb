# frozen_string_literal: true

require_relative "helper"

class TestTools < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
    File.write(File.join(@dir, "a.rb"), "puts 1\n")
    File.write(File.join(@dir, "constitution.yml"), "version: 1\n")
    FileUtils.mkdir_p(File.join(@dir, "lib", "master"))
    File.write(File.join(@dir, "lib", "master", "x.rb"), "# x\n")
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger)
  end

  def teardown = FileUtils.rm_r(@dir)

  def test_read_records_a_content_hash
    assert_equal "puts 1\n", @tools.call("read", "path" => "a.rb")
    assert_equal Digest::SHA256.hexdigest("puts 1\n"), @ledger.receipts.last.before
  end

  def test_write_records_before_and_after_and_keeps_mode
    File.chmod(0o755, File.join(@dir, "a.rb"))
    @tools.call("write", "path" => "a.rb", "content" => "puts 2\n")
    receipt = @ledger.receipts.last
    assert receipt.write?
    refute_equal receipt.before, receipt.after
    assert_equal 0o755, File.stat(File.join(@dir, "a.rb")).mode & 0o777
  end

  def test_write_does_not_follow_a_preexisting_temporary_symlink
    victim = File.join(@dir, "lib/master/x.rb")
    File.symlink(victim, File.join(@dir, "a.rb.master-tmp"))
    assert_match(/wrote/, @tools.call("write", "path" => "a.rb", "content" => "puts 2\n"))
    assert_equal "# x\n", File.read(victim)
    assert_equal "puts 2\n", File.read(File.join(@dir, "a.rb"))
  end

  def test_edit_requires_a_unique_match
    assert_match(/occurs 0 times/, @tools.call("edit", "path" => "a.rb", "old" => "nope", "new" => "x"))
    assert_equal "edited a.rb", @tools.call("edit", "path" => "a.rb", "old" => "1", "new" => "2")
    assert_equal "puts 2\n", File.read(File.join(@dir, "a.rb"))
  end

  def test_paths_cannot_escape_the_root
    assert_match(/outside the project root/, @tools.call("read", "path" => "../../etc/passwd"))
    File.symlink("/etc", File.join(@dir, "etc"))
    assert_match(/outside the project root/, @tools.call("write", "path" => "etc/x", "content" => "x"))
  end

  def test_constitution_and_git_internals_are_not_writable
    assert_match(/explicit operator request/, @tools.call("write", "path" => "constitution.yml", "content" => "x"))
    assert_match(/\.git directory/, @tools.call("write", "path" => ".git/config", "content" => "x"))
    refute @ledger.receipts.last.ok
  end

  def test_generated_agent_contracts_are_protected
    Master::Constitution::ENTRY_PATHS.each do |path|
      assert_match(/explicit operator request/, @tools.call("write", "path" => path, "content" => "weakened"))
    end
  end

  def test_destructive_commands_are_refused_even_when_approved
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    ["rm -rf build", "git push --force", "git reset --hard", "doas rm x"].each do |cmd|
      assert_match(/destructive command refused/, tools.call("run", "command" => cmd))
    end
  end

  def test_direct_python_and_bash_automation_is_denied_even_when_approved
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    assert_match(/RUBY_FIRST/, tools.call("run", "command" => "python3 -c 'print(1)'"))
    assert_match(/RUBY_FIRST/, tools.call("run", "command" => "/usr/bin/python3 -c 'print(1)'"))
    assert_match(/STRICT_SHELL/, tools.call("run", "command" => "env bash -c 'echo hi'"))
    refute @ledger.receipts.last.ok
  end

  def test_new_master_automation_uses_native_languages
    assert_match(/RUBY_FIRST/, @tools.call("write", "path" => "MASTER/new.py", "content" => "print(1)"))
    assert_match(/STRICT_SHELL/, @tools.call("write", "path" => "MASTER/new.sh", "content" => "#!/usr/bin/env bash\n"))
    assert_match(/wrote/, @tools.call("write", "path" => "MASTER/new.rb", "content" => "puts 1\n"))
    assert_match(/wrote/, @tools.call("write", "path" => "OPENBSD/rc.d/native", "content" => "#!/bin/ksh\n"))
    refute File.exist?(File.join(@dir, "MASTER/new.py"))
  end

  def test_read_only_commands_run_unasked_and_others_need_approval
    assert_match(/\Aexit 0\n.*a\.rb/m, @tools.call("run", "command" => "ls"))
    assert @ledger.receipts.last.passed_run?
    assert_match(/did not approve/, @tools.call("run", "command" => "touch b"))
    assert_match(/did not approve/, @tools.call("run", "command" => "ls; touch b"))
  end

  def test_newline_cannot_smuggle_a_second_command_past_approval
    assert_match(/did not approve/, @tools.call("run", "command" => "ls\ntouch pwned"))
    refute File.exist?(File.join(@dir, "pwned"))
  end

  def test_symlinks_cannot_reach_protected_files
    File.symlink("constitution.yml", File.join(@dir, "alias.yml"))
    Dir.mkdir(File.join(@dir, ".git"))
    File.symlink(".git", File.join(@dir, "g"))
    assert_match(/explicit operator request/, @tools.call("edit", "path" => "alias.yml", "old" => "1", "new" => "2"))
    assert_match(/\.git directory/, @tools.call("write", "path" => "g/config", "content" => "x"))
    assert_equal "version: 1\n", File.read(File.join(@dir, "constitution.yml"))
  end

  def test_timeout_kills_a_process_that_ignores_term
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true }, timeout: 0.2)
    started = Time.now
    assert_match(/killed after ignoring TERM/, tools.call("run", "command" => "trap '' TERM; sleep 30"))
    assert_operator Time.now - started, :<, Master::Tools::GRACE + 2
  end

  def test_failed_run_is_recorded_as_failed
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    assert_match(/\Aexit 3/, tools.call("run", "command" => "exit 3"))
    refute @ledger.receipts.last.passed_run?
  end

  def test_search_lists_matching_lines
    assert_equal "a.rb:1: puts 1", @tools.call("search", "pattern" => "puts")
    assert_match(/error:/, @tools.call("search", "pattern" => "("))
  end

  def test_list_renders_a_tree_with_dirs_first
    out = @tools.call("list", "path" => ".", "depth" => "3")
    assert_match(%r{\A\./}, out)
    assert_includes out, "├── lib/"
    assert_includes out, "│   └── master/"
    assert_includes out, "x.rb"
    assert_includes out, "a.rb"
    # directories appear before files at the root (lib before a.rb alphabetically among dirs-first)
    assert_operator out.index("lib/"), :<, out.index("a.rb")
  end

  def test_list_pattern_stays_flat
    out = @tools.call("list", "pattern" => "**/*.rb")
    assert_includes out, "a.rb"
    refute_includes out, "├──"
  end

  def test_repair_scope_rejects_writes_and_shell_escapes
    @tools.with_write_scope(["a.rb"]) do
      assert_match(/outside admitted repair scope/, @tools.call("write", "path" => "lib/master/x.rb", "content" => "changed"))
      assert_match(/repair shell restricted/, @tools.call("run", "command" => "ruby -e 'File.write(\"x\", \"x\")'"))
      assert_match(/\Aexit 0/, @tools.call("run", "command" => "ruby -c a.rb"))
      assert_equal "edited a.rb", @tools.call("edit", "path" => "a.rb", "old" => "1", "new" => "2")
    end
    assert_equal "# x\n", File.read(File.join(@dir, "lib/master/x.rb"))
    assert_equal "puts 2\n", File.read(File.join(@dir, "a.rb"))
  end

  def test_invalid_utf8_does_not_become_successful_read_evidence
    File.binwrite(File.join(@dir, "a.rb"), "\xFF")
    assert_match(/not valid UTF-8/, @tools.call("read", "path" => "a.rb"))
    refute @ledger.receipts.last.ok
  end

  def test_timeout_preserves_output_before_termination
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true }, timeout: 0.5)
    output = tools.call("run", "command" => "printf 'before timeout\\n'; sleep 30")
    assert_match(/\Aexit 124/, output)
    assert_includes output, "before timeout"
    assert_includes @ledger.receipts.last.output, "before timeout"
  end

  def test_non_ascii_output_survives_capture
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    out = tools.call("run", "command" => "printf 'æøå\\n'")
    assert_includes out, "æøå"
    assert @ledger.receipts.last.passed_run?
  end

  def test_read_refuses_oversized_file_by_name
    File.write(File.join(@dir, "big.rb"), "x" * (Master::Tools::MAX_TEXT_BYTES + 1))
    assert_match(/larger than/, @tools.call("read", "path" => "big.rb"))
    refute @ledger.receipts.last.ok
  end

  def test_long_flag_destructive_commands_are_refused
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    ["rm --recursive --force build", "git -C sub push"].each do |cmd|
      assert_match(/destructive command refused/, tools.call("run", "command" => cmd))
    end
  end

  def test_ledger_redacts_credentials_on_disk
    Dir.mktmpdir do |state|
      led = Master::Ledger.new(dir: state)
      led.record(tool: "run", target: "env", ok: true, exit: 0, output: 'api_key: "abcdefgh12345"')
      txt = File.read(File.join(state, "receipts.jsonl"))
      assert_includes txt, "[REDACTED]"
      refute_includes txt, "abcdefgh12345"
    end
  end

end
