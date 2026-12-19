# frozen_string_literal: true

require_relative "helper"

# Deterministic gates outside the model (12-factor: tools execute in code).
# These tests document and lock the tool boundary; expand when gates change.
class TestToolGates < Minitest::Test
  def test_complete_core_evidence_rejects_empty_and_skipped_runs
    complete = "10 runs, 42 assertions, 0 failures, 0 errors, 0 skips\n"
    partial = "10 runs, 42 assertions, 0 failures, 0 errors, 1 skips\n"
    assert Master::Tools.completed_tests?(complete, allow_skips: false)
    assert Master::Tools.completed_tests?(partial)
    refute Master::Tools.completed_tests?(partial, allow_skips: false)
    refute Master::Tools.completed_tests?("0 runs, 0 assertions, 0 failures, 0 errors, 0 skips\n", allow_skips: false)
    refute Master::Tools.completed_tests?("", allow_skips: false)
  end

  include TestHelpers

  def setup
    @dir = Dir.mktmpdir("master-gates-")
    File.write(File.join(@dir, "ok.txt"), "hello\n")
    File.write(File.join(@dir, "constitution.yml"), "version: test\n")
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger, confirm: ->(_) { false })
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir && File.directory?(@dir)
  end

  def test_locked_bundle_recovers_cached_gems_then_runs_actual_test
    File.write(File.join(@dir, "Gemfile"), "source 'https://rubygems.org'\n")
    File.write(File.join(@dir, "Gemfile.lock"), "fixture lock\n")
    journal = Struct.new(:lease).new(Object.new)
    tools = Master::Tools.new(root: @dir, ledger: @ledger, journal: journal, env: {})
    commands = []
    answers = [["The following gems are missing", 1], ["Bundle complete", 0],
               ["The Gemfile's dependencies are satisfied", 0], ["1 runs, 2 assertions, 0 failures, 0 errors, 0 skips", 0]]
    capture = lambda do |argv, cwd:, timeout:, lease:, &block|
      assert_same journal.lease, lease
      assert_equal File.realpath(@dir), cwd
      assert_equal "true", argv.first.fetch("BUNDLE_FROZEN")
      assert_equal "false", argv.first.fetch("BUNDLE_AUTO_INSTALL")
      commands << argv.drop(1)
      answers.shift || flunk("unexpected command")
    end
    Process.stub(:euid, 1000) do
      Master::ProcessRunner.stub(:guarded_capture, capture) do
        assert tools.run_verification(%w[rake test])
      end
    end
    assert_equal [%w[bundle check], %w[bundle install --local], %w[bundle check], %w[rake test]], commands
    assert_equal "fixture lock\n", File.read(File.join(@dir, "Gemfile.lock"))
    assert_equal "test_suite", @ledger.verification.verification
    assert_equal 3, @ledger.receipts.count { |row| row.run? && row.verification == "dependency_setup" }
  end

  def test_missing_lock_and_failed_cached_install_never_run_tests
    File.write(File.join(@dir, "Gemfile"), "fixture\n")
    journal = Struct.new(:lease).new(Object.new)
    tools = Master::Tools.new(root: @dir, ledger: @ledger, journal: journal, env: {})
    Master::ProcessRunner.stub(:guarded_capture, ->(*) { flunk "unlocked verification" }) do
      refute tools.run_verification(%w[rake test])
    end
    File.write(File.join(@dir, "Gemfile.lock"), "fixture lock\n")
    commands = []
    capture = lambda do |argv, **_|
      commands << argv.drop(1)
      ["The following gems are missing", 1]
    end
    Process.stub(:euid, 1000) do
      Master::ProcessRunner.stub(:guarded_capture, capture) do
        refute tools.run_verification(%w[rake test])
        refute tools.run_verification(%w[rake test])
      end
    end
    assert_equal [%w[bundle check], %w[bundle install --local], %w[bundle check]], commands
    assert_nil @ledger.verification
    refute @ledger.receipts.any? { |row| row.run? && row.verification == "test_suite" }
  end

  def test_verification_receipt_is_complete_and_admitted_only
    output = "failure\n" * 1000
    event = @ledger.record(tool: "run", target: ".: rake test", ok: false, exit: 1,
                           verification: "test_suite", output: output)
    assert_match(/outside current repair task/, @tools.call("verification_receipt", "id" => event.id))
    @tools.with_write_scope(["ok.txt"], diagnostic_receipts: [event.id]) do
      assert_equal JSON.parse(JSON.generate(event.to_h)), JSON.parse(@tools.call("verification_receipt", "id" => event.id))
      assert_equal Digest::SHA256.hexdigest(output), @ledger.receipts.last.before
      assert_match(/outside current repair task/, @tools.call("verification_receipt", "id" => "r999"))
    end
    assert_match(/outside current repair task/, @tools.call("verification_receipt", "id" => event.id))
  end

  def test_repair_discovery_defaults_to_owner_and_restores_afterward
    FileUtils.mkdir_p(File.join(@dir, "RAILS/brgen"))
    FileUtils.mkdir_p(File.join(@dir, "STUDIO"))
    File.write(File.join(@dir, "RAILS/brgen/a.rb"), "needle\n")
    File.write(File.join(@dir, "STUDIO/b.rb"), "needle\n")
    @tools.with_write_scope(["RAILS/brgen/a.rb"], discovery_root: "RAILS/brgen") do
      listing = @tools.call("list", {})
      assert_includes listing, "RAILS/brgen/a.rb"
      refute_includes listing, "STUDIO"
      matches = @tools.call("search", "pattern" => "needle")
      assert_includes matches, "RAILS/brgen/a.rb"
      refute_includes matches, "STUDIO"
      assert_includes @tools.call("read", "path" => "STUDIO/b.rb"), "needle"
      assert_match(/outside admitted repair scope/, @tools.call("write", "path" => "STUDIO/b.rb", "content" => "changed\n"))
    end
    assert_includes @tools.call("list", {}), "STUDIO/b.rb"
  end

  def test_public_research_is_scoped_cached_and_receipt_authorized
    seen = []
    request = public_research_request_stub(seen)
    Master::Outbound::SsrfGuard.stub(:request, request) do
      @tools.prime_research("RAILS")
      @tools.prime_research("RAILS")
      assert_equal %w[api.github.com export.arxiv.org codepen.io], seen.map(&:host)
      assert_includes @tools.observed_public_urls, "https://ar5iv.org/html/2601.00001"
      @tools.with_write_scope(["ok.txt"], discovery_root: "RAILS") do
        assert_includes @tools.call("research", "source" => "github", "topic" => "ruby on rails accessibility"), "Recorded public metadata"
        assert_match(/choose a public research topic/, @tools.call("research", "source" => "github", "topic" => "private source"))
        assert_match(/exact observed public URL/, @tools.call("browse", "url" => "https://example.com/secret"))
      end
      assert_equal 3, seen.size
      assert_empty @ledger.writes
    end
  end

  def public_research_request_stub(seen)
    lambda do |uri, _outgoing, **_options|
      seen << uri
      response = Net::HTTPOK.new("1.1", "200", "fixture")
      body = if uri.host == "api.github.com"
               JSON.generate(incomplete_results: false, items: [{ html_url: "https://github.com/example/repo" }])
             elsif uri.host == "export.arxiv.org"
               '<feed><entry><id>https://arxiv.org/abs/2601.00001</id></entry></feed>'
             else
               '<rss><channel><item><link>https://codepen.io/example/pen/abc</link></item></channel></rss>'
             end
      response.define_singleton_method(:body) { body }
      response
    end
  end

  def test_public_research_refuses_production_and_disabled_policy
    [{"MASTER_PRODUCTION" => "1"}, {"MASTER_PUBLIC_RESEARCH" => "0"}].each do |env|
      tools = Master::Tools.new(root: @dir, ledger: @ledger, env: env)
      Master::Outbound::SsrfGuard.stub(:request, ->(*) { flunk "unexpected outbound request" }) do
        tools.prime_research("RAILS")
        assert_match(/error:/, tools.call("research", "source" => "github", "topic" => "ruby on rails accessibility"))
        assert_match(/error:/, tools.call("browse", "url" => "https://example.com"))
      end
    end
  end

  def test_hear_drums_is_local_bounded_and_byte_bound
    analyzer = File.join(@dir, "STUDIO/dilla/lib/reference_analyzer.rb")
    FileUtils.mkdir_p(File.dirname(analyzer))
    File.write(analyzer, "# fixture analyzer\n")
    File.binwrite(File.join(@dir, "mix.wav"), "fixture audio")
    calls = []
    run = lambda do |argv, cwd:, timeout:|
      calls << argv
      assert_equal ["env", "-i"], argv.first(2)
      assert_equal 60, timeout
      assert_equal "fixture audio", File.binread(File.join(cwd, "input.wav"))
      File.write(File.join(cwd, "features.json"), JSON.generate(duration_s: 1, signal: { rms_dbfs: -12 }))
      ["", 0]
    end
    Master::ProcessRunner.stub(:capture, run) do
      first = @tools.call("hear_drums", "path" => "mix.wav")
      evidence = JSON.parse(first)
      assert_equal "INCONCLUSIVE", evidence.fetch("status")
      assert_equal Digest::SHA256.hexdigest("fixture audio"), evidence.fetch("source_sha256")
      assert_equal first, @tools.call("hear_drums", "path" => "mix.wav")
      assert_equal "audio_reuse", @ledger.receipts.last.tool
      File.write(analyzer, "# changed analyzer\n")
      refute_equal first, @tools.call("hear_drums", "path" => "mix.wav")
      assert_equal 2, calls.size
      assert_empty @ledger.writes
    end
  end

  def test_hear_drums_refuses_production_and_non_wav
    production = Master::Tools.new(root: @dir, ledger: @ledger, env: { "MASTER_PRODUCTION" => "1" })
    Master::ProcessRunner.stub(:capture, ->(*) { flunk "unexpected audio process" }) do
      assert_match(/prohibited on production/, production.call("hear_drums", "path" => "mix.wav"))
      assert_match(/local WAV/, @tools.call("hear_drums", "path" => "ok.txt"))
    end
  end

  def test_unknown_tool_is_denied
    out = @tools.call("explode", {})
    assert_match(/error: unknown tool/, out)
  end

  def test_path_escape_outside_root_is_denied
    out = @tools.call("read", { "path" => "../outside" })
    assert_match(/error:.*outside the project root/i, out)
  end

  def test_protected_constitution_write_is_denied
    out = @tools.call("write", { "path" => "constitution.yml", "content" => "x\n" })
    assert_match(/error:.*explicit operator request/i, out)
    assert_equal "version: test\n", File.read(File.join(@dir, "constitution.yml"))
  end

  def test_destructive_rm_rf_is_denied
    out = @tools.call("run", { "command" => "rm -rf /tmp/nope" })
    assert_match(/error:.*destructive/i, out)
  end

  def test_python_automation_is_denied
    out = @tools.call("run", { "command" => "python3 -c 'print(1)'" })
    assert_match(/error:.*RUBY_FIRST|use Ruby/i, out)
  end

  def test_bash_automation_is_denied
    out = @tools.call("run", { "command" => "bash -c 'echo 1'" })
    assert_match(/error:.*STRICT_SHELL|use zsh/i, out)
  end

  def test_unapproved_shell_is_denied_without_confirm
    out = @tools.call("run", { "command" => "touch unapproved" })
    assert_match(/error:.*operator did not approve/i, out)
    refute File.exist?(File.join(@dir, "unapproved"))
  end

  def test_read_only_command_inside_root_runs_without_confirm
    out = @tools.call("run", { "command" => "cat ok.txt" })
    assert_equal "exit 0\nhello\n", out
  end

  def test_auto_approval_never_reaches_outside_root_or_executes_code
    ["cat ../outside", "cat /etc/hosts", "head ~/.ssh/id_ed25519", "grep -r token ~",
     "rg --pre=./x.sh hello", "rg --hostname-bin=./x.sh hello", "git diff --output=../x", "git log --output=x",
     "rake test", "rubocop -a", "rspec"].each do |command|
      out = @tools.call("run", { "command" => command })
      assert_match(/error:.*operator did not approve/i, out, command)
    end
  end

  def test_cosmetic_scope_cannot_create_or_remove_files
    @tools.with_write_scope(%w[ok.txt absent.txt], cosmetic: true) do
      assert_match(/creation belongs to ordinary repair/, @tools.call("write", "path" => "absent.txt", "content" => "no\n"))
      assert_match(/removal belongs to ordinary repair/, @tools.call("remove", "path" => "ok.txt", "reason" => "fixture"))
      assert_match(/edited ok.txt/, @tools.call("edit", "path" => "ok.txt", "old" => "hello", "new" => "Hello"))
    end
    refute File.exist?(File.join(@dir, "absent.txt"))
    assert_equal "Hello\n", File.read(File.join(@dir, "ok.txt"))
    @tools.with_write_scope(["absent.txt"]) do
      assert_match(/wrote absent.txt/, @tools.call("write", "path" => "absent.txt", "content" => "yes\n"))
    end
  end

  def test_repair_scope_blocks_write_outside_admitted_files
    @tools.with_write_scope(["ok.txt"]) do
      out = @tools.call("write", { "path" => "other.txt", "content" => "no\n" })
      assert_match(/error:.*admitted repair scope/i, out)
      refute File.exist?(File.join(@dir, "other.txt"))
    end
  end

  def test_repair_shell_only_allows_ruby_c_on_admitted_file
    @tools.with_write_scope(["ok.txt"]) do
      out = @tools.call("run", { "command" => "ls" })
      assert_match(/error:.*repair shell restricted/i, out)
    end
  end

  def test_manual_uses_versioned_official_endpoint_without_shell
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response.define_singleton_method(:body) { "<html>PF manual</html>" }
    requested = []
    fetch = ->(uri, request, **options) do
      requested << [uri.to_s, request.method, options]
      response
    end
    @tools.with_write_scope(["ok.txt"]) do
      Master::Outbound::SsrfGuard.stub(:request, fetch) do
        out = @tools.call("manual", { "page" => "pf.conf", "section" => "5", "release" => "7.9" })
        assert_includes out, "PF manual"
        assert_equal [["https://man.openbsd.org/OpenBSD-7.9/man5/pf.conf.5", "GET", { timeout: 15, max_bytes: 1_000_000 }]], requested
        assert @ledger.receipts.any? { |r| r.tool == "manual" && r.ok }
      end
    end
  end

  def test_manual_denies_paths_and_missing_release
    Master::Outbound::SsrfGuard.stub(:request, ->(*) { raise "unexpected request" }) do
      %w[../etc/passwd -C pf.conf?secret=x].each do |page|
        assert_match(/error:.*public page name/, @tools.call("manual", { "page" => page, "section" => "5", "release" => "7.9" }))
      end
      assert_match(/error:.*target OpenBSD release/, @tools.call("manual", { "page" => "pf.conf", "section" => "5" }))
    end
  end

  def test_read_records_receipt
    text = @tools.call("read", { "path" => "ok.txt" })
    assert_equal "hello\n", text
    assert @ledger.receipts.any? { |r| r.tool == "read" && r.ok }
  end
end
