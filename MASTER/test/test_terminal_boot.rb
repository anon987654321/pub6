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
    @output = StringIO.new
    @output.define_singleton_method(:tty?) { true }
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

  def test_compact_boot_does_not_discover_before_input_and_discloses_public_lane
    @compute = Master::PublicCompute.new(env: {}, io: @output, inventory: ->(*) { flunk "premature discovery" })
    assert_equal 0, launch(env: { "MASTER_COMPACT" => "1" }, input: "/help\n/quit\n")
    assert_includes @output.string, "\npublic % "
    assert_includes @output.string, "route0: public text; discovery on first request"
    refute_includes @output.string, "pub6/MASTER main"
  end

  def test_default_boot_never_touches_local_models_and_says_how_to_get_a_route
    Master::Provider.stub(:ollama_models, ->(*) { flunk "local model inventory read without opt-in" }) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "local provisioning without opt-in" }) do
        assert_equal 0, launch(input: "Review local work\nno\n/quit\n")
      end
    end
    assert_includes @output.string, %("model route" at master0 not configured)
    assert_includes @output.string, "MASTER_AUTO_INSTALL_MODELS=1"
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
      Master::LocalRuntime.stub(:new, runtime) { assert_equal 0, launch(env: LOCAL) }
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
        assert_equal 0, launch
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
    assert_includes @output.string, " offline % "
  end

  def test_production_refuses_discovery_provision_and_inference
    Master::Provider.stub(:from_env, ->(*) { flunk "production discovery" }) do
      Master::LocalRuntime.stub(:new, ->(*) { flunk "production provisioning" }) do
        assert_equal 0, launch(env: { "MASTER_PRODUCTION" => "1" })
      end
    end
    assert_includes @output.string, "inference prohibited on production"
    assert_match(/^production0 at master0: /, @output.string)
    assert_match(/!\S* pub6\/MASTER offline refused % /, @output.string)
  end

  def test_prompt_marks_failure_and_slow_turns_and_colours_only_real_terminals
    cli = Master::CLI.new(root: @root, env: { "TERM" => "xterm" }, io: @output, provider: nil, voice: nil)
    cli.define_singleton_method(:run_command) { |_| 3 }
    cli.send(:repl_turn, "/anything")
    assert_includes cli.send(:shell_prompt), "\e[31mrefused\e[0m \e[31m%\e[0m "
    cli.define_singleton_method(:run_command) { |_| 0 }
    cli.send(:repl_turn, "/anything")
    refute_includes cli.send(:shell_prompt), "refused"
    cli.instance_variable_set(:@last_took, 3.42)
    assert_match(/ offline took 3\.4s % \z/, cli.send(:shell_prompt))
    plain = Master::CLI.new(root: @root, env: { "TERM" => "xterm", "NO_COLOR" => "1" }, io: @output, provider: nil, voice: nil)
    plain.instance_variable_set(:@discovery_pending, true)
    assert_match(/ public % \z/, plain.send(:shell_prompt))
  end

  def test_preparation_failure_reports_reason_and_keeps_shell_usable
    runtime = Object.new
    def runtime.prepare(**) = Master::Result.new(status: "INCONCLUSIVE", reason: "fixture disk shortage", reply: "")
    Master::Provider.stub(:from_env, nil) do
      Master::LocalRuntime.stub(:new, runtime) { assert_equal 0, launch(env: LOCAL, input: "/help\n/quit\n") }
    end
    assert_includes @output.string, "fixture disk shortage"
    assert_includes @output.string, "usage: master"
    assert_includes @output.string, " offline % "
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
