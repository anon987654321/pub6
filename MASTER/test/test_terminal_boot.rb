# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/local_runtime"
require_relative "../lib/master/public_compute"

class TestTerminalBoot < Minitest::Test
  include TestHelpers

  LOCAL = { "MASTER_AUTO_INSTALL_MODELS" => "1" }.freeze

  def setup
    @tmp = File.realpath(Dir.mktmpdir)
    @root = File.join(@tmp, "pub6")
    @cwd = File.join(@root, "MASTER")
    FileUtils.mkdir_p(@cwd)
    git_repo(@root)
    File.write(File.join(@cwd, "a.rb"), "x = 1\n")
    commit_all(@root)
    system("git", "-C", @root, "branch", "-M", "main", exception: true)
    system("git", "-C", @root, "remote", "add", "origin", "git@github.com:fixture-owner/pub6.git", exception: true)
    @output = StringIO.new
    @output.define_singleton_method(:tty?) { true }
  end

  def test_blank_line_keeps_the_previous_verdict
    input = StringIO.new("/statuz\n   \n/status\n/quit\n")
    cli = Master::CLI.new(root: @root, env: {}, io: @output, input: input, provider: nil, voice: nil)
    assert_equal 0, cli.send(:repl_loop, boot: false)
    assert_includes @output.string, "last turn: refused"
  end

  def test_read_completion_is_scoped_to_tracked_text
    cli = Master::CLI.new(root: @root, env: {}, io: @output, provider: nil, voice: nil)
    File.write(File.join(@cwd, "absent.rb"), "private")
    assert_equal ["MASTER/a.rb"], cli.send(:terminal_completions, "MASTER/a", "/read ")
    assert_empty cli.send(:terminal_completions, "MASTER/a", "/ask ")
    assert_empty cli.send(:terminal_completions, "../", "/read ")
    assert_includes cli.send(:terminal_completions, "/sta", ""), "/status"
    production = Master::CLI.new(root: @root, env: {"MASTER_PRODUCTION" => "1"}, io: @output, provider: nil, voice: nil)
    assert_empty production.send(:terminal_completions, "MASTER/a", "/read ")
  end

  def teardown = FileUtils.remove_entry(@tmp)

  def launch(env: {}, input: "hello\n/quit\n", tty: true, provider: :env)
    terminal = StringIO.new(input)
    terminal.define_singleton_method(:tty?) { tty }
    Dir.chdir(@cwd) do
      cli = Master::CLI.new(root: @root, env: env, input: terminal, io: @output,
                            provider: provider, voice: nil, state_dir: File.join(@tmp, "state"))
      compute = Master::PublicCompute.new(env: env, io: @output, inventory: ->(*) { [] })
      cli.stub(:public_compute, @compute || compute) { cli.dispatch([]) }
    end
  end

  def test_full_help_groups_commands_by_purpose_without_changing_quick_help
    assert_equal 0, launch(input: "/help all\n/quit\n")
    headings = ["conversation:", "repair:", "voice and media:", "research and browser:", "repository and evidence:"]
    positions = headings.map { |heading| @output.string.index(heading) }
    assert positions.all?, "missing help groups: #{headings.inspect}"
    assert_equal positions.sort, positions
    assert_includes @output.string, "fix [TREE|PATH|all]"
    assert_includes @output.string, "dmesg [--follow]"
    refute_includes Master::CLI::QUICK_HELP, "conversation:"
  end

  def test_mobile_widget_is_explicit_private_and_never_overwrites
    run, shortcut, = mobile_widget_fixture
    assert_equal "PASS", run.call([]).status
    refute File.exist?(shortcut)
    assert_equal "REFUSED", run.call(["--install-widget"], "MASTER_PRODUCTION" => "1").status
    assert_equal "PASS", run.call(["--install-widget"]).status
    assert_equal 0o700, File.stat(shortcut).mode & 0o777
    original = File.read(shortcut)
    assert_includes original, "MASTER_COMPACT"
    assert_equal "REFUSED", run.call(["--install-widget"]).status
    assert_equal original, File.read(shortcut)
  end

  def test_mobile_widget_refuses_foreign_and_symlinked_shortcuts
    run, shortcut, home = mobile_widget_fixture
    assert_equal "PASS", run.call(["--install-widget"]).status
    original = File.read(shortcut)
    File.write(shortcut, "foreign launcher")
    assert_equal "REFUSED", run.call(["--remove-widget"]).status
    assert_equal "foreign launcher", File.read(shortcut)
    File.unlink(shortcut)
    other = File.join(home, "other")
    File.write(other, original)
    File.symlink(other, shortcut)
    assert_equal "REFUSED", run.call(["--remove-widget"]).status
    assert_equal original, File.read(other)
    File.unlink(shortcut)
    assert_equal "PASS", run.call(["--install-widget"]).status
    assert_equal "PASS", run.call(["--remove-widget"]).status
    refute File.exist?(shortcut)
  end

  def test_mobile_inspect_reports_the_parser_state_and_the_device_installer
    run, = mobile_widget_fixture
    assert_equal "PASS", run.call([]).status
    assert_match(/parser (ready|broken|absent[^"]*)/, @output.string)
    if @output.string.include?("parser absent")
      assert_includes @output.string, "tools/device/termux_install.sh"
    end
  end

  def mobile_widget_fixture
    require_relative "../lib/master/mobile"
    home = File.join(@tmp, "home")
    FileUtils.mkdir_p(home)
    bin = File.join(@cwd, "bin")
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, "master"), "# fixture\n")
    env = { "HOME" => home, "TERMUX_VERSION" => "fixture", "PATH" => "" }
    run = ->(args, overrides = {}) { Master::Mobile.run(args, root: @root, env: env.merge(overrides), io: @output) }
    [run, File.join(home, ".shortcuts", "MASTER"), home]
  end

  def test_interrupt_drops_incomplete_project_agent_and_keeps_prompt_usable
    cli = Master::CLI.new(root: @root, env: {}, io: @output, provider: ScriptedProvider.new, voice: nil)
    interrupted = Object.new
    interrupted.define_singleton_method(:run) { |*args, **kwargs| raise Interrupt }
    fresh = Object.new
    fresh.define_singleton_method(:run) { |*args, **kwargs| Master::Result.new(status: "INCONCLUSIVE", reason: "fixture", reply: "Fresh answer.") }
    agents = [interrupted, fresh]
    cli.define_singleton_method(:new_agent) { agents.shift }
    assert_equal :continue, cli.send(:repl_turn, "first")
    assert_nil cli.instance_variable_get(:@conversation)
    assert_includes @output.string, "earlier writes and receipts retained"
    assert_includes @output.string, "provider-side cancellation"
    assert_equal :continue, cli.send(:repl_turn, "next")
    assert_same fresh, cli.instance_variable_get(:@conversation)
    assert_includes @output.string, "Fresh answer."
  end

  def test_terminal_and_cli_share_command_dispatch
    cli = Master::CLI.new(root: @root, env: {}, io: @output, provider: nil, voice: nil)
    calls = []
    cli.define_singleton_method(:research) do |args|
      calls << args
      Master::Result.new(status: "PASS", reason: "fixture", reply: "")
    end
    assert_equal 0, cli.dispatch(%w[research github ruby])
    assert_equal 0, cli.send(:run_command, "/research github ruby")
    assert_equal [%w[github ruby], %w[github ruby]], calls
    cli.send(:run_command, "/research-invalid github ruby")
    assert_equal 2, calls.size
    assert_includes @output.string, "unknown command"
  end

  def test_default_boot_is_brief_and_does_not_discover_before_input
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { flunk "premature discovery" })
    assert_equal 0, launch(input: "/help\n/quit\n")
    assert_match(/\Amaster0: \d+\.\d+\.\d+ \(\h+\); \/help\n/, @output.string)
    assert_includes @output.string, "\npublic % "
    assert_includes @output.string, "/help all. Releases and host tools: /help operator"
    refute_includes @output.string, "agent-contracts"
    refute_includes @output.string, "route0"
    refute_includes @output.string, "pub6/MASTER main"
  end

  def test_default_boot_never_touches_local_models_and_says_how_to_get_a_route
    Master::Provider.stub(:ollama_models, ->(*) { flunk "local model inventory read without opt-in" }) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "local provisioning without opt-in" }) do
        assert_equal 0, launch(input: "Review local work\nno\n/status\n/quit\n")
      end
    end
    assert_includes @output.string, "text: offline"
    assert_includes @output.string, "MASTER_AUTO_INSTALL_MODELS=1"
  end

  def test_github_and_dilla_use_native_dispatch_before_model_routing
    cli = Master::CLI.new(root: @root, env: {}, io: @output, voice: nil)
    calls = []
    cli.define_singleton_method(:dispatch) { |args| calls << args; 0 }
    cli.define_singleton_method(:public_compute) { raise "public model requested" }
    cli.define_singleton_method(:prepare_private_turn) { |_| raise "local model requested" }
    cli.send(:repl_turn, "read pub6 on GitHub")
    cli.send(:repl_turn, "Could you browse other/repo on GitHub?")
    cli.send(:repl_turn, "read unknown on GitHub")
    cli.send(:repl_turn, "can you play a live STUDIO/dilla/dilla.rb beat on repeat locally on my mac soundcard?")
    cli.send(:repl_turn, "/dilla")
    assert_equal [
      %w[browse https://github.com/fixture-owner/pub6 --select main],
      %w[browse https://github.com/other/repo --select main],
      %w[browse], %w[dilla], %w[dilla]
    ], calls
  end

  def test_mixed_requests_do_not_enter_native_or_public_routes
    cli = Master::CLI.new(root: @root, env: {}, io: @output, voice: nil)
    [
      "Can you read pub6 on GitHub and upload my local file?",
      "Can you play the local beat named secret.wav?",
      "Could you read pub6 on GitHub?\nChange my checkout too."
    ].each do |request|
      assert_nil cli.send(:native_request, request)
      assert cli.send(:private_request?, request)
    end
  end

  def test_dilla_refuses_on_production_and_in_piped_input
    [[{"MASTER_PRODUCTION" => "1"}, "off-host"], [{}, "interactive"]].each do |env, reason|
      cli = Master::CLI.new(root: @root, env: env, input: StringIO.new, io: @output, provider: nil, voice: nil)
      outcome = cli.send(:dilla, [])
      assert_equal "REFUSED", outcome.status
      assert_includes outcome.reason, reason
    end
  end

  def test_dilla_renders_once_repeats_and_cleans_up_after_interrupt
    require_relative "../lib/master/dilla_loop"
    player = File.join(@tmp, "afplay")
    File.write(player, "", mode: "w", perm: 0o700)
    ledger = Master::Ledger.new
    calls = []
    runner = dilla_runner(calls)
    dilla = Master::DillaLoop.new(env: {"PATH" => @tmp}, io: @output, ledger:, runner:)
    outcome = dilla.run
    assert_equal "PASS", outcome.status
    assert_includes outcome.reason, "audible playback unverified"
    render, first, second = calls
    assert_equal Master::DillaLoop::ENGINE, render[1]
    assert_equal ["--sample-loop", ""], render[render.index("--sample-loop"), 2]
    assert_equal [player, render.last], first
    assert_equal first, second
    refute File.exist?(render.last)
    assert_equal %w[render stop], ledger.receipts.map(&:target)
    assert_equal "render evidence", ledger.receipts.first.output
  end

  def dilla_runner(calls)
    Object.new.tap do |runner|
      runner.define_singleton_method(:capture) do |args, **|
        calls << args
        case calls.size
        when 1
          File.binwrite(args.last, "RIFF\0\0\0\0WAVE" + "\0" * 52)
          ["render evidence", 0]
        when 2 then ["", 0]
        else raise Interrupt
        end
      end
    end
  end

  def test_default_boot_answers_ordinary_messages_through_free_routes_as_public_text
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { ["basic"] })
    sent = []
    @compute.define_singleton_method(:reply) { |message| sent << message and "Free answer." }
    Master::Provider.stub(:ollama_models, ->(*) { flunk "local model inventory read without opt-in" }) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "local provisioning without opt-in" }) do
        assert_equal 0, launch(input: "hello\nWhat is a monad?\n/quit\n")
      end
    end
    assert_equal ["hello", "What is a monad?"], sent
    assert_includes @output.string, "Free answer."
  end

  def test_public_route_failure_keeps_attempts_off_the_prompt_and_in_status
    cli = Master::CLI.new(root: @root, env: {}, io: @output, provider: nil, voice: nil)
    compute = cli.send(:public_compute)
    compute.instance_variable_set(:@discovered_at, Master::ProcessRunner.clock)
    route = ScriptedProvider.new
    route.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "fixture" }
    compute.routes << route

    assert_equal :continue, cli.send(:repl_turn, "/ask hello")
    assert_includes @output.string, "no public route answered; see /status"
    refute_includes @output.string, "scripted:test"
    assert_equal "offline % ", cli.send(:shell_prompt)
    cli.send(:run_command, "/status")
    assert_includes @output.string, "scripted:test: unavailable (Master::Provider::Error)"
    assert_includes @output.string, "last turn: inconclusive"
  end

  def test_local_execution_request_never_reaches_public_compute
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { ["basic"] })
    sent = []
    @compute.define_singleton_method(:reply) { |message| sent << message; "Public answer." }
    assert_equal 0, launch(input: "hello\ngo to /Users/mac/Downloads and run ruby mov.rb\nno\ngo on\nno\n/new\nhello\n/quit\n")
    assert_equal ["hello", "hello"], sent
    assert_includes @output.string, "local task not sent to public compute"
  end

  def test_on_demand_local_preparation_keeps_followups_on_the_same_lead
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { ["basic"] })
    @compute.define_singleton_method(:reply) { |message| raise "unexpected public message: #{message}" }
    model = ScriptedProvider.new(say("First.\n\nstatus: INCONCLUSIVE"), say("Second.\n\nstatus: INCONCLUSIVE"))
    model.define_singleton_method(:local_repair?) { |_| true }
    runtime = Object.new
    preparations = []
    runtime.define_singleton_method(:prepare) do |**options, &block|
      preparations << options
      block.call({"MASTER_MODEL" => "ollama:fixture", "MASTER_YES" => "1"},
                 Master::Result.new(status: "PASS", reason: "fixture", reply: ""))
    end
    discover = ->(env, local_only:) { model if env["MASTER_MODEL"] == "ollama:fixture" }
    Master::Provider.stub(:from_env, discover) do
      Master::LocalRuntime.stub(:new, runtime) do
        assert_equal 0, launch(env: {"MASTER_YES" => "1"}, input: "Inspect local project\ngo on\n/quit\n")
      end
    end
    assert_equal 1, preparations.size
    assert_equal 2, model.requests.size
    assert_includes @output.string, "Second."
  end

  def test_malformed_workspace_does_not_fall_back_to_repository
    model = ScriptedProvider.new
    cli = Master::CLI.new(root: @root, env: {}, io: @output, provider: model, voice: nil)
    assert_equal 3, cli.send(:converse, "/work Downloads")
    assert_empty model.requests
  end

  def test_explicit_workspace_uses_a_separate_local_tool_root
    directory = File.join(@tmp, "downloads")
    FileUtils.mkdir_p(directory)
    File.write(File.join(directory, "fixture.rb"), "puts :fixture\n")
    model = ScriptedProvider.new(say("Done.\n\nstatus: INCONCLUSIVE"))
    model.define_singleton_method(:local_repair?) { |_| true }
    cli = Master::CLI.new(root: @root, env: {"MASTER_YES" => "1"}, io: @output,
                          provider: model, voice: nil, state_dir: File.join(@tmp, "state"))
    agent, build, seen = workspace_agent_fixture(cli, directory)
    Master::Agent.stub(:new, build) do
      cli.send(:converse, "go to #{directory} and inspect fixture.rb")
      cli.send(:converse, "go on")
    end
    assert_equal [["Work in the selected directory. inspect fixture.rb", directory], ["go on", directory]], seen
    assert_includes cli.send(:shell_prompt), directory
    assert_equal 3, cli.send(:converse, "/work #{File.join(@tmp, "missing")} inspect fixture.rb")
    assert_equal 3, cli.send(:converse, "go on")
    assert_equal 2, seen.size
    assert_includes cli.send(:shell_prompt), "workspace-unavailable"
    cli.send(:run_command, "/new")
    assert_nil cli.instance_variable_get(:@workspace_agent)
  end

  def workspace_agent_fixture(cli, directory)
    seen = []
    agent = Object.new
    agent.define_singleton_method(:run) do |task, scope:|
      seen << [task, scope]
      Master::Result.new(status: "INCONCLUSIVE", reason: "fixture", reply: "")
    end
    build = ->(**args) do
      refute_same cli.instance_variable_get(:@ledger), args.fetch(:ledger)
      assert_equal "puts :fixture\n", args.fetch(:tools).call("read", {"path" => "fixture.rb"})
      assert_match(/outside the project root/, args.fetch(:tools).call("read", {"path" => @root}))
      agent
    end
    [agent, build, seen]
  end

  def test_opted_in_keyless_boot_prepares_one_lead_and_answers_first_turn
    model = ScriptedProvider.new(say("Hello.\n\nstatus: INCONCLUSIVE"))
    model.define_singleton_method(:local_repair?) { |_| true }
    selected = { "MASTER_MODEL" => "ollama:fixture" }
    runtime = Object.new
    test = self
    runtime.define_singleton_method(:prepare) do |auto:, lead_only:, propagate_consumer_errors:, &block|
      test.assert auto
      test.assert lead_only
      test.assert propagate_consumer_errors
      block.call(selected, Master::Result.new(status: "PASS", reason: "fixture", reply: ""))
    end
    discover = ->(env, local_only:) { env["MASTER_MODEL"] == selected["MASTER_MODEL"] ? model : nil }
    Master::Provider.stub(:from_env, discover) do
      Master::LocalRuntime.stub(:new, runtime) { assert_equal 0, launch(env: LOCAL.merge("MASTER_COMPACT" => "0")) }
    end
    assert_equal 1, model.requests.size
    assert_attachment_boot
    assert_includes @output.string, "Hello."
    assert_operator @output.string.index("root on pub6"), :<, @output.string.index("pub6/MASTER main")
    refute_includes @output.string, "model0 at"
  end

  def test_opted_in_public_gateway_defers_local_setup_until_private_message
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { ["basic"] })
    @compute.define_singleton_method(:reply) { |message| message == "hello" ? "Gateway hello." : raise("private text sent") }
    model = ScriptedProvider.new(say("Local answer.\n\nstatus: INCONCLUSIVE"))
    model.define_singleton_method(:local_repair?) { |_| true }
    selected = { "MASTER_MODEL" => "ollama:fixture" }
    runtime = Object.new
    runtime.define_singleton_method(:prepare) do |**options, &block|
      block.call(selected, Master::Result.new(status: "PASS", reason: "fixture", reply: ""))
    end
    discover = ->(env, local_only:) { env["MASTER_MODEL"] == selected["MASTER_MODEL"] ? model : nil }
    Master::Provider.stub(:from_env, discover) do
      Master::LocalRuntime.stub(:new, runtime) do
        assert_equal 0, launch(env: LOCAL, input: "hello\nReview local work\n/quit\n")
      end
    end
    assert_includes @output.string, "Gateway hello."
    assert_includes @output.string, "Local answer."
    assert_equal 1, model.requests.size
  end

  def test_remote_project_conversation_is_refused_before_inference
    model = Master::Provider.new(name: "openai", model: "fixture", key: "fixture",
                                 base: "https://example.invalid/v1", format: :openai,
                                 http: ->(*) { flunk "repository prompt disclosed" })
    assert_equal 0, launch(provider: model, input: "Review local work\n/quit\n")
    assert_includes @output.string, "project conversation requires local inference"
  end

  def test_existing_provider_is_reused_and_dirty_branch_is_visible
    File.write(File.join(@cwd, "a.rb"), "x = 2\n")
    model = ScriptedProvider.new(say("Hello.\n\nstatus: INCONCLUSIVE"))
    Master::Provider.stub(:from_env, model) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "installed model must be reused" }) do
        assert_equal 0, launch(env: { "MASTER_COMPACT" => "0" })
      end
    end
    assert_includes @output.string, "pub6/MASTER main* remote % "
    assert_equal 1, model.requests.size
  end

  def test_piped_input_and_explicit_model_never_provision
    Master::Provider.stub(:from_env, nil) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "unexpected provisioning" }) do
        assert_equal 0, launch(tty: false)
        assert_equal 0, launch(env: { "MASTER_MODEL" => "invalid:explicit" })
      end
    end
    assert_includes @output.string, "offline % "
  end

  def test_production_refuses_discovery_provision_and_inference
    Master::Provider.stub(:from_env, ->(*) { flunk "production discovery" }) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "production provisioning" }) do
        assert_equal 0, launch(env: { "MASTER_PRODUCTION" => "1" })
      end
    end
    assert_includes @output.string, "inference prohibited on production"
    assert_match(/^production0: /, @output.string)
    assert_match(/! offline % /, @output.string)
  end

  def test_operator_command_text_stays_out_of_public_compute
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { ["basic"] })
    sent = []
    @compute.define_singleton_method(:reply) { |message| sent << message; "Public answer." }
    assert_equal 0, launch(input: "ssh user@example.invalid && mutt && summarize new mails\nno\n/new\nredeploy MASTER on vm23\nno\n/new\nenv TERM=xterm ssh alice@example.invalid\nno\n/new\nsummarize inbox && sudo mutt\nno\n/new\n/ask How does ssh work?\n/quit\n")
    assert_equal ["How does ssh work?"], sent
    assert_equal 4, @output.string.scan("local task not sent to public compute").length
  end

  def test_ask_refuses_disabled_public_compute
    env = { "MASTER_PUBLIC_COMPUTE" => "0" }
    @compute = Master::PublicCompute.new(env: env, io: @output, inventory: ->(*) { flunk "disabled discovery" })
    @compute.define_singleton_method(:reply) { |_| flunk "disabled public reply" }
    assert_equal 0, launch(env: env, input: "/ask hello\n/quit\n")
    assert_includes @output.string, "REFUSED: public compute disabled by MASTER_PUBLIC_COMPUTE=0"
  end

  def test_ask_refuses_inference_on_production
    @compute = Object.new
    @compute.define_singleton_method(:reply) { |_| flunk "production public inference" }
    Master::Provider.stub(:from_env, ->(*) { flunk "production discovery" }) do
      assert_equal 0, launch(env: { "MASTER_PRODUCTION" => "1" }, input: "/ask hello\n/quit\n")
    end
    assert_includes @output.string, "REFUSED: inference prohibited on production"
  end

  def test_status_lists_the_model_routes_the_banner_shows_once
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { flunk "premature discovery" })
    assert_equal 0, launch(env: { "MASTER_COMPACT" => "1" }, input: "/status\n/quit\n")
    assert_equal 1, @output.string.scan("public text; discovery on first request").length
    refute_includes @output.string, "route0:"
  end

  def test_prompt_marks_failure_and_slow_turns_without_colour
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "MASTER_COMPACT" => "0" }, io: @output, provider: nil, voice: nil)
    cli.define_singleton_method(:run_command) { |_| 3 }
    cli.send(:repl_turn, "/anything")
    prompt = cli.send(:shell_prompt)
    assert_includes prompt, "refused % "
    refute_includes prompt, "\e["
    cli.define_singleton_method(:run_command) { |_| 0 }
    cli.send(:repl_turn, "/anything")
    refute_includes cli.send(:shell_prompt), "refused"
    cli.instance_variable_set(:@last_took, 3.42)
    assert_match(/ offline took 3\.4s % \z/, cli.send(:shell_prompt))
    plain = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "NO_COLOR" => "1" }, io: @output, provider: nil, voice: nil)
    plain.instance_variable_set(:@discovery_pending, true)
    plain.instance_variable_set(:@last_outcome, "refused")
    plain.instance_variable_set(:@last_took, 3.42)
    assert_equal "public % ", plain.send(:shell_prompt)
    plain.send(:terminal_status)
    assert_includes @output.string, "last turn: refused; 3.4s"
  end

  def test_status_text_stays_bounded_whatever_upstream_said
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "NO_COLOR" => "1" }, io: @output, provider: nil, voice: nil)
    cli.instance_variable_set(:@discovery_pending, true)
    cli.instance_variable_set(:@last_outcome, "inconclusive #{'x' * 500}")
    cli.instance_variable_set(:@last_took, 1.2)
    cli.instance_variable_set(:@public_attempts, ["model exploded: #{'y' * 500}\nsecond line must never appear"])
    cli.send(:terminal_status)
    lines = @output.string.lines.map(&:chomp).grep_v(/\A\z/)
    assert_operator lines.length, :<=, 12
    lines.each { |line| assert_operator line.length, :<=, 200, line }
    refute_includes @output.string, "x" * 200
    refute_includes @output.string, "second line must never appear"
    assert_includes @output.string, "last turn: inconclusive #{'x' * 120}"
  end

  def test_finish_keeps_the_verdict_as_the_final_transcript_line
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm" }, io: @output, provider: nil, voice: nil)
    @output.puts("master0: scan details buffered ahead of the verdict")
    code = cli.send(:finish, Master::Result.new(status: "INCONCLUSIVE", reason: "gates unresolved", reply: ""),
                    io: @output)
    assert_equal Master::EXIT_CODES.fetch("INCONCLUSIVE"), code
    lines = @output.string.lines.map(&:chomp)
    assert_match(/\Amaster0: INCONCLUSIVE gates unresolved\z/, lines.last)
    scan = lines.index { |line| line.include?("scan details") }
    assert_equal 0, scan
    assert_operator lines.length - 1, :>, scan, "verdict closes the combined transcript"
  end

  def test_command_exception_keeps_the_prompt_usable
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "NO_COLOR" => "1", "MASTER_COMPACT" => "0" }, io: @output, provider: nil, voice: nil)
    cli.define_singleton_method(:run_command) { |_| raise RuntimeError, "fixture boom" }
    assert_equal :continue, cli.send(:repl_turn, "/anything")
    assert_includes @output.string, "command raised RuntimeError: fixture boom"
    assert_includes cli.send(:shell_prompt), "inconclusive % "
    cli.define_singleton_method(:run_command) { |_| 0 }
    assert_equal :continue, cli.send(:repl_turn, "/anything")
    refute_includes cli.send(:shell_prompt), "inconclusive"
  end

  def test_turn_diagnostics_name_the_ledger_cursor_they_reached
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "NO_COLOR" => "1", "MASTER_COMPACT" => "0" }, io: @output, provider: nil, voice: nil)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC) - 1.1
    cli.send(:note_turn, 2, started)
    cli.send(:terminal_status)
    refute_includes @output.string, "receipts to", "an empty session carries no receipt cursor"

    cli.instance_variable_get(:@ledger).record(tool: "read", target: "missing.rb", ok: false, output: "missing")
    cli.send(:note_turn, 2, started)
    cli.send(:terminal_status)
    assert_match(/last turn: inconclusive; 1\.\ds; receipts to r1/, @output.string)
  end

  def test_preparation_failure_reports_reason_and_keeps_shell_usable
    runtime = Object.new
    def runtime.prepare(**) = Master::Result.new(status: "INCONCLUSIVE", reason: "fixture disk shortage", reply: "")
    Master::Provider.stub(:from_env, nil) do
      Master::LocalRuntime.stub(:new, runtime) do
        assert_equal 0, launch(env: LOCAL, input: "Review local work\n/help all\n/quit\n")
      end
    end
    assert_includes @output.string, "fixture disk shortage"
    assert_includes @output.string, "usage: master"
    assert_includes @output.string, "offline % "
  end

  # The boot reads as a dmesg attachment tree, then the prompt names the lane.
  def assert_attachment_boot
    assert_match(/\AMASTER \d+\.\d+\.\d+ #\h+: /, @output.string)
    assert_includes @output.string, "master0 at root:"
    assert_includes @output.string, "law0 at soul0:"
    assert_includes @output.string, "route0 at master0: scripted:test, local text"
    assert_includes @output.string, "root on pub6 ("
    assert_includes @output.string, %("voice" at master0 not configured)
    assert_includes @output.string, %("microphone" at master0 not configured)
    assert_includes @output.string, "pub6/MASTER main local % "
  end
end
