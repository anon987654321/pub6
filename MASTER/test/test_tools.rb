# frozen_string_literal: true

require "pathname"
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
    assert_equal({ evidence_class: "full_source_read_receipt", evidence: { receipt: @ledger.receipts.last.id,
      sha256: Digest::SHA256.hexdigest("puts 1\n") } }, @ledger.receipts.last.review_evidence)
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

  def test_search_does_not_follow_links_outside_the_root
    Dir.mktmpdir do |outside|
      File.write(File.join(outside, "secret.txt"), "SECRET_TOKEN=abc\n")
      File.symlink(File.join(outside, "secret.txt"), File.join(@dir, "link.txt"))
      assert_equal "no matches", @tools.call("search", "pattern" => "SECRET_TOKEN")
    end
  end

  def test_search_returns_complete_pages_and_preserves_source_spacing
    source = (1..405).map { |n| "  needle #{n}  \n" }.join
    File.write(File.join(@dir, "many.rb"), source)
    args = { "pattern" => "needle", "path" => "many.rb" }
    matches = []
    loop do
      page = @tools.call("search", args)
      lines = page.lines(chomp: true)
      cursor = lines.last.match(/\Asearch0: next cursor (.*); repeat search/)
      lines.pop if cursor
      matches.concat(lines)
      break unless cursor

      args["after"] = cursor[1]
    end
    assert_equal (1..405).map { |n| "many.rb:#{n}:   needle #{n}  " }, matches
    assert_match(/invalid search cursor/, @tools.call("search", args.merge("after" => "invalid")))
  end

  def test_search_does_not_claim_more_when_page_is_exactly_full
    File.write(File.join(@dir, "many.rb"), "needle\n" * Master::Tools::MAX_SEARCH_HITS)
    result = @tools.call("search", "pattern" => "needle", "path" => "many.rb")
    refute_includes result, "next cursor"
    assert_equal Master::Tools::MAX_SEARCH_HITS, result.lines.size
  end

  def test_list_never_names_files_outside_the_root
    Dir.mktmpdir do |outside|
      File.write(File.join(outside, "secret-name.txt"), "")
      File.symlink(outside, File.join(@dir, "out"))
      relative = Pathname(outside).relative_path_from(Pathname(@dir)).to_s
      refute_includes @tools.call("list", "pattern" => "#{relative}/*"), "secret-name"
      refute_includes @tools.call("list", "pattern" => "out/*"), "secret-name"
      tree = @tools.call("list", {})
      refute_includes tree, "secret-name"
      assert_includes tree, "out (outside root)"
    end
  end

  def test_constitution_and_git_internals_are_not_writable
    assert_match(/explicit operator request/, @tools.call("write", "path" => "constitution.yml", "content" => "x"))
    assert_match(/\.git directory/, @tools.call("write", "path" => ".git/config", "content" => "x"))
    refute @ledger.receipts.last.ok
  end

  def test_evidence_guide_is_protected
    %w[MASTER/data/law_evidence.yml data/law_evidence.yml].each do |path|
      assert_match(/explicit operator request/, @tools.call("write", "path" => path, "content" => "{}"))
      refute File.exist?(File.join(@dir, path))
    end
  end

  def test_generated_agent_contracts_are_protected
    Master::Constitution::ENTRY_PATHS.each do |path|
      assert_match(/explicit operator request/, @tools.call("write", "path" => path, "content" => "weakened"))
    end
  end

  def test_destructive_commands_are_refused_even_when_approved
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    [
      "rm -rf build", "git push --force", "git reset --hard", "doas rm x",
      "rm --recursive --force build", "rm --verbose --recursive build",
      "git -C sub push", "git -C 'sub dir' push", "git --git-dir=.git clean -fd",
      "git -c x=y -C sub reset --hard", "git -C sub checkout -- a.rb",
    ].each do |cmd|
      assert_match(/destructive command refused/, tools.call("run", "command" => cmd))
    end
  end

  def test_command_guard_does_not_mistake_read_only_git_options_for_mutation
    ["git status", "git -C sub status", "git --no-pager diff", "git log", "rm --verbose note"].each do |cmd|
      refute_match Master::Tools::DESTRUCTIVE, cmd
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

  def test_every_registry_tool_declares_one_effect_class
    assert_equal Master::Tools::SPECS.map { |spec| spec.fetch(:name) }.sort,
                 Master::Tools::TOOL_EFFECTS.keys.sort, "the effect map covers the registry exactly"
    Master::Tools::TOOL_EFFECTS.each_value { |effect| assert_includes Master::Tools::EFFECTS, effect }
    assert_equal %w[edit remove write], Master::Tools::TOOL_EFFECTS.select { |_, effect| effect == "mutation" }.keys.sort
    assert_equal %w[browse hear_drums research run], Master::Tools::TOOL_EFFECTS.select { |_, effect| effect == "external" }.keys.sort
    assert_equal "observation", Master::Tools.effect("law")
    assert_raises(KeyError) { Master::Tools.effect("nope") }
  end

  def test_agent_side_dispatches_join_the_effect_registry
    effects = Master::Agent::AGENT_EFFECTS
    assert_equal %w[apply_visual_candidate council law visual_candidates], effects.keys.sort
    effects.each_value { |effect| assert_includes Master::Tools::EFFECTS, effect }
    assert Master::Agent::PARALLEL_TOOLS.all? { |name| Master::Tools.effect(name) == "observation" }
    assert_equal Master::Tools::TOOL_EFFECTS.select { |_, effect| effect == "observation" }.keys + ["law"],
                 Master::Agent::PARALLEL_TOOLS
  end

  def test_read_only_commands_run_unasked_and_others_need_approval
    assert_match(/\Aexit 0\n.*a\.rb/m, @tools.call("run", "command" => "ls"))
    assert @ledger.receipts.last.passed_run?
    assert_match(/did not approve/, @tools.call("run", "command" => "touch b"))
    assert_match(/did not approve/, @tools.call("run", "command" => "ls; touch b"))
  end

  # UX059: the receipt says who approved a mutating run — the measured
  # command, the operator at the prompt, MASTER_YES, or the repair scope.
  def test_run_receipts_record_approval_provenance
    @tools.call("run", "command" => "ls")
    assert_equal "auto", @ledger.receipts.last.approval

    yes = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { "master_yes" })
    yes.call("run", "command" => "touch b")
    assert_equal "master_yes", @ledger.receipts.last.approval

    prompted = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { "operator" })
    prompted.call("run", "command" => "touch c")
    assert_equal "operator", @ledger.receipts.last.approval
    assert File.exist?(File.join(@dir, "c"))

    truthy = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    truthy.call("run", "command" => "touch d")
    assert_equal "operator", @ledger.receipts.last.approval
  end

  def test_confirmation_prompt_names_the_write_risk
    input = StringIO.new("y\n")
    input.define_singleton_method(:tty?) { true }
    cli = Master::CLI.new(io: StringIO.new, input: input, provider: nil, voice: nil)
    _out, err = capture_io { assert_equal "operator", cli.send(:confirm, "touch b") }
    assert_includes err, "tool0: approve write: touch b [y/N]"
  end

  def test_master_yes_approval_records_provenance_not_operator
    cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil,
                          env: { "MASTER_YES" => "1" })
    assert_equal "master_yes", cli.send(:confirm, "touch b")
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

  def test_interrupt_reaps_the_child_before_open3_unwinds
    pidfile = File.join(@dir, "child.pid")
    command = [RbConfig.ruby, "-e", "File.write(ARGV[0], Process.pid); sleep 30", pidfile]
    worker = Thread.new do
      Master::ProcessRunner.capture(command, cwd: @dir, timeout: 30)
    rescue Interrupt
      :interrupted
    end
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    until File.file?(pidfile) && File.size(pidfile).positive?
      flunk "child did not start" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      sleep 0.01
    end
    pid = Integer(File.read(pidfile))
    worker.raise(Interrupt)
    assert worker.join(5), "interrupt left Open3 waiting for its child"
    assert_equal :interrupted, worker.value
    assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
  ensure
    if worker&.alive?
      Process.kill("KILL", -pid) if pid
      worker.join(5)
    end
  end

  def test_process_runner_streams_original_bytes_without_changing_output
    bytes = +"".b
    output, status = Master::ProcessRunner.capture([RbConfig.ruby, "-e", "STDOUT.binmode; STDOUT.write([0, 255, 10].pack(%q[C*]))"],
      cwd: @dir, timeout: 5) { |chunk| bytes << chunk }
    assert_equal [0, 255, 10], bytes.bytes
    assert_equal 0, status
    assert_equal "non-UTF-8 process output (3 bytes; base64):\nAP8K", output
  end

  def test_process_output_sink_runs_on_owner_and_retains_complete_bytes
    owner = Thread.current
    chunks = []
    output, status = Master::ProcessRunner.capture([RbConfig.ruby, "-e", "STDOUT.write('x' * 100000)"],
      cwd: @dir, timeout: 5) do |chunk|
      assert_equal owner, Thread.current
      chunks << chunk
    end
    assert_equal 0, status
    assert_equal "x" * 100000, output
    assert_equal output, chunks.join
  end

  def test_process_deadline_applies_when_output_is_closed
    output, status = Master::ProcessRunner.capture([RbConfig.ruby, "-e", "STDOUT.close; STDERR.close; sleep 30"],
      cwd: @dir, timeout: 0.2)
    assert_equal 124, status
    assert_includes output, "timed out"
  end

  def test_process_sink_failure_reaps_child
    pid = nil
    assert_raises(IOError) do
      Master::ProcessRunner.capture([RbConfig.ruby, "-e", "STDOUT.sync = true; puts Process.pid; sleep 30"],
        cwd: @dir, timeout: 5) do |chunk|
        pid = Integer(chunk)
        raise IOError, "sink failure"
      end
    end
    assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
  end

  def test_process_leader_exiting_with_open_descendant_pipe_is_not_pass
    output, status = Master::ProcessRunner.capture([RbConfig.ruby, "-e", "fork { sleep 30 }; STDOUT.sync = true; puts 'leader'; exit! 0"],
      cwd: @dir, timeout: 5)
    assert_equal 124, status
    assert_includes output, "output drain incomplete"
    assert_includes output, "leader"
  end

  def test_timeout_kills_a_process_that_ignores_term
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true }, timeout: 0.2)
    started = Time.now
    assert_match(/killed after ignoring TERM/, tools.call("run", "command" => "trap '' TERM; sleep 30"))
    assert_operator Time.now - started, :<, Master::Tools::GRACE + 2
  end

  def test_verification_requires_completed_tests_when_requested
    ["0 runs, 0 assertions, 0 failures, 0 errors, 0 skips",
     "2 runs, 0 assertions, 0 failures, 0 errors, 2 skips",
     "no summary",
     "2 runs, 2 assertions, 1 failures, 0 errors, 0 skips"].each do |summary|
      refute @tools.run_verification(["ruby", "-e", "puts #{summary.inspect}"], require_tests: true)
    end
    assert @tools.run_verification(["ruby", "-e", 'puts "2 runs, 3 assertions, 0 failures, 0 errors, 0 skips"'], require_tests: true)
    receipt = @ledger.receipts.last
    assert_equal "test_suite_receipt", receipt.review_evidence.fetch(:evidence_class)
    assert_equal Digest::SHA256.hexdigest(receipt.output), receipt.review_evidence.dig(:evidence, :output_sha256)
    assert_equal receipt.id, receipt.review_evidence.dig(:evidence, :receipt)
    refute @tools.run_verification(["ruby", "-e", 'puts "1 runs, 1 assertions, 1 failures, 0 errors, 0 skips"; puts "2 runs, 3 assertions, 0 failures, 0 errors, 0 skips"'], require_tests: true)
    assert @tools.run_verification(["ruby", "-e", "puts :ok"])
    assert_nil @ledger.receipts.last.review_evidence
  end

  def test_runtime_verification_refuses_production_before_execution
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    refute @tools.run_verification(["ruby", "-e", "abort :unexpected"], require_tests: true)
    assert_includes @ledger.receipts.last.output, "prohibited on production"
    assert_nil @ledger.receipts.last.review_evidence
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end

  def test_failed_run_is_recorded_as_failed
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true })
    assert_match(/\Aexit 3/, tools.call("run", "command" => "exit 3"))
    refute @ledger.receipts.last.passed_run?
  end

  def test_search_lists_matching_lines
    assert_equal "a.rb:1: puts 1", @tools.call("search", "pattern" => "puts")
    first = @ledger.receipts.last
    assert_equal "a.rb:1: puts 1", first.output
    File.write(File.join(@dir, "a.rb"), "puts 2\n")
    assert_equal "a.rb:1: puts 2", @tools.call("search", "pattern" => "puts")
    refute_equal first.before, @ledger.receipts.last.before
    assert_match(/error:/, @tools.call("search", "pattern" => "("))
  end

  def test_search_passes_over_empty_files
    File.write(File.join(@dir, "lib", "empty.rb"), "")
    assert_equal "a.rb:1: puts 1", @tools.call("search", "pattern" => "puts")
  end

  def test_list_reports_plain_sorted_paths
    out = @tools.call("list", "path" => ".", "depth" => "3")
    assert_includes out.lines.map(&:chomp), "lib/master/"
    assert_includes out.lines.map(&:chomp), "lib/master/x.rb"
    assert_includes out.lines.map(&:chomp), "a.rb"
    assert_equal out.lines.sort, out.lines
    refute_includes out, "├──"
    assert_equal out, @ledger.receipts.last.output
  end

  def test_list_pages_without_loss_and_rejects_stale_cursors
    205.times { |index| File.write(File.join(@dir, format("page-%03d.txt", index)), "") }
    first = @tools.call("list", "pattern" => "page-*.txt")
    cursor = first.lines.last[/next cursor (\[.*\]); repeat/, 1]
    refute_nil cursor
    second = @tools.call("list", "pattern" => "page-*.txt", "after" => cursor)
    paths = first.lines[0...-1].map(&:chomp) + second.lines.map(&:chomp)
    assert_equal 205.times.map { |index| format("page-%03d.txt", index) }, paths
    File.write(File.join(@dir, "page-999.txt"), "")
    assert_match(/stale list cursor/, @tools.call("list", "pattern" => "page-*.txt", "after" => cursor))
    refute @ledger.receipts.last.ok
  end

  def test_list_pattern_stays_flat
    out = @tools.call("list", "pattern" => "**/*.rb")
    assert_includes out, "a.rb"
    refute_includes out, "├──"
  end

  def test_repair_scope_rejects_writes_and_shell_escapes
    @tools.with_write_scope(["a.rb"]) do
      assert_match(/outside admitted repair scope/, @tools.call("write", "path" => "lib/master/x.rb", "content" => "changed"))
      assert_match(/outside admitted repair scope/, @tools.call("write", "path" => "new_sibling.rb", "content" => "not admitted"))
      refute File.exist?(File.join(@dir, "new_sibling.rb"))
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

  def test_process_runner_preserves_utf8_across_read_boundaries
    argv = [RbConfig.ruby, "-e", 'STDOUT.binmode; print [230,248,229].pack("U*") * 12_000']
    output, status = Master::ProcessRunner.capture(argv, cwd: @dir, timeout: 3)
    assert_equal 0, status
    assert_equal "æøå" * 12_000, output
  end

  def test_non_utf8_process_output_is_reversible_and_keeps_exit_status
    argv = [RbConfig.ruby, "-e", 'STDOUT.binmode; print [255, 0, 254].pack("C*"); exit 7']
    output, status = Master::ProcessRunner.capture(argv, cwd: @dir, timeout: 3)
    assert_equal 7, status
    assert_equal "non-UTF-8 process output (3 bytes; base64):", output.lines.first.chomp
    assert_equal [255, 0, 254], Base64.strict_decode64(output.lines.last.chomp).bytes
    assert_equal output, JSON.parse(JSON.generate(output))
  end

  def test_binary_timeout_preserves_observed_bytes
    argv = [RbConfig.ruby, "-e", 'STDOUT.binmode; STDOUT.sync = true; print [255].pack("C*"); sleep 30']
    output, status = Master::ProcessRunner.capture(argv, cwd: @dir, timeout: 0.5)
    assert_equal 124, status
    assert_equal [255], Base64.strict_decode64(output.lines[1].chomp).bytes
    assert_match(/timed out/, output)
  end

  def test_timeout_preserves_output_before_termination
    tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { true }, timeout: 0.5)
    output = tools.call("run", "command" => "printf 'before timeout\\n'; sleep 30")
    assert_match(/\Aexit 124/, output)
    assert_includes output, "before timeout"
    assert_includes @ledger.receipts.last.output, "before timeout"
  end

  def test_an_env_prefix_does_not_hide_a_test_command
    tools = Master::Tools.allocate
    assert tools.send(:test_command?, %w[env STUDIO_TEST_SCOPE=dilla rake check test])
    assert tools.send(:test_command?, %w[rake check test])
    refute tools.send(:test_command?, %w[env RAILS_ENV=test bin/rails dartsass:build])
  end
end
