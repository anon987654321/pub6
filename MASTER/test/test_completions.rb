# frozen_string_literal: true

require_relative "helper"
require "pty"
require "timeout"

class TestCompletions < Minitest::Test
  def test_zsh_completion_tracks_native_dispatch
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(%w[completion zsh])
    assert_match(/\A#compdef master\n/, io.string)
    names = io.string[/1:command:\(([^)]+)\)/, 1].split
    assert_equal (Master::CLI::FINISHED_COMMANDS.keys + Master::CLI::DIRECT_COMMANDS.keys + %w[status help web]).uniq.sort, names
    refute_includes names, "listen"
  end

  def test_unsupported_shell_is_rejected
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    assert_equal 2, cli.dispatch(%w[completion bash])
    assert_equal "usage: master completion zsh\n", io.string
  end

  def test_native_exit_codes_are_documented_and_stable
    assert_equal({ "PASS" => 0, "FAIL" => 1, "INCONCLUSIVE" => 2, "REFUSED" => 3 }, Master::EXIT_CODES)
    assert_includes Master::CLI::HELP, "exit: 0 PASS; 1 FAIL; 2 INCONCLUSIVE or usage; 3 REFUSED"
  end

  def test_unknown_command_suggests_only_the_current_surface_and_never_executes
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    cli.define_singleton_method(:check) { |*| flunk "a typo must not execute" }
    assert_equal 1, cli.dispatch(["chekc"])
    assert_includes io.string, "FAIL: unknown command; did you mean master check?"
    io.truncate(0)
    io.rewind
    assert_equal Master::EXIT_CODES.fetch("REFUSED"), cli.send(:run_command, "/chekc MASTER")
    assert_includes io.string, "REFUSED: unknown command; did you mean /check?"
    refute_includes io.string, "MASTER"
    io.truncate(0)
    io.rewind
    assert_equal 1, cli.dispatch(["\e[2Jprivate_token"])
    assert_equal "master0: FAIL: unknown command; see master help\n", io.string
  end

  # UX047: one canonical spelling per command; underscore and case variants
  # name the canonical instead of failing silently.
  def test_command_registry_uses_canonical_spellings
    (Master::CLI::FINISHED_COMMANDS.keys + Master::CLI::DIRECT_COMMANDS.keys).each do |command|
      assert_match(/\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z/, command)
      refute_includes command, "_"
    end
  end

  def test_underscore_spelling_suggests_the_canonical_command
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    assert_equal 1, cli.dispatch(%w[event_replay])
    assert_includes io.string, "did you mean master event-replay?"
  end

  # UX047: help and dispatch cannot drift apart. The registries pin one
  # canonical spelling per command and the help must advertise each one;
  # reverse-parsing free-form prose lines would be brittle, so the contract
  # runs in the complete direction.
  def test_help_advertises_every_registered_command
    text = Master::CLI::HELP + Master::CLI::OPERATOR_HELP
    Master::CLI::NATIVE_COMPLETIONS.each do |command|
      assert_includes text, command, "help never names registered command #{command}"
    end
  end

  def test_general_help_rows_derive_from_the_command_registry
    Master::CLI::HELP_LAYOUT.each do |_heading, entries|
      entries.grep(Symbol).each do |entry|
        name = entry.to_s
        argspec, description = Master::CLI::COMMAND_REGISTRY.fetch(name)
        row = "  #{[name, argspec].join(' ').rstrip} #{description}"
        assert_includes Master::CLI::HELP, row, "help row drifted from the registry: #{name}"
      end
    end
  end

  # UX051: flags normalize before routing, and a flag no parse consumes is
  # refused with usage instead of silently becoming a path.
  def test_flags_normalize_to_their_canonical_spelling
    cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil)
    _out, err = capture_io { assert_equal Master::EXIT_CODES.fetch("REFUSED"), cli.dispatch(%w[check --BOGUS]) }
    assert_includes err, "unknown flag: --bogus; usage: master check [PATH]"
  end

  def test_plan_refuses_a_flag_it_does_not_parse
    cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil)
    _out, err = capture_io { assert_equal Master::EXIT_CODES.fetch("REFUSED"), cli.dispatch(%w[plan --json]) }
    assert_includes err, "unknown flag: --json; usage: master plan [TREE|PATH]"
  end

  def test_native_terminal_editor
    skip "reline unavailable; the native editor completes through it" unless reline_available?
    Dir.mktmpdir("master-pty-") do |home|
      root = File.expand_path("../..", __dir__)
      PTY.spawn(terminal_environment(home), RbConfig.ruby, "-EUTF-8", File.join(root, "MASTER/bin/master"), chdir: root, unsetenv_others: true) do |reader, writer, pid|
        terminal = TerminalProbe.new(reader, writer)
        begin
          verify_editor(terminal)
          terminal.send_keys("\x04")
          terminal.pump(0.5)
          Timeout.timeout(6) { Process.wait(pid) }
          pid = nil
          assert_predicate $?, :success?, "Ctrl-D should leave with status zero"
        ensure
          begin
            if pid && Process.waitpid(pid, Process::WNOHANG).nil?
              Process.kill("TERM", pid)
              Process.wait(pid)
            end
          rescue Errno::ESRCH, Errno::ECHILD => error
            warn "terminal probe cleanup: #{error.class}"
          end
        end
      end
    end
  end

  def reline_available?
    require "reline"
    true
  rescue LoadError
    false
  end

  def terminal_environment(home)
    { "HOME" => home, "XDG_STATE_HOME" => home, "TERM" => "xterm-256color", "NO_COLOR" => "1",
      "PATH" => ENV.fetch("PATH"), "LD_LIBRARY_PATH" => ENV["LD_LIBRARY_PATH"], "LANG" => "C.UTF-8",
      "MASTER_TTS" => "0", "MASTER_PUBLIC_COMPUTE" => "0", "MASTER_START_GATEWAYS" => "0",
      "MASTER_AUTO_INSTALL_MODELS" => "0", "MASTER_COMPACT" => "1" }
  end

  def verify_editor(terminal)
    help = "These commands cover the rest:"
    typo = "REFUSED: unknown command; did you mean /check?"
    terminal.wait_for("offline % ")
    terminal.send_keys("/he\t")
    terminal.send_keys("\r")
    terminal.wait_for(help)
    terminal.send_keys("\e[A\r")
    terminal.wait_for(help, 2)
    terminal.send_keys("/chekc\r")
    terminal.wait_for(typo)
    terminal.send_keys("\x12chekc\r")
    terminal.send_keys("\r") if terminal.count(typo) == 1
    terminal.wait_for(typo, 2)
    terminal.send_keys("/heæ\x7flp\r")
    terminal.wait_for(help, 3)
    terminal.send_keys("\r")
    assert_equal 3, terminal.count(help)
    terminal.send_keys("\e[200~/help\n/quit\e[201~")
    terminal.send_keys("\r")
    terminal.wait_for("REFUSED: unknown command; did you mean /help?; see /help all")
    terminal.send_keys("/help\r")
    terminal.wait_for(help, 4)
    terminal.send_keys("/help all\r")
    terminal.wait_for("usage: master [command] [paths]")
  end

  # Answer the cursor-position query a real terminal normally handles. Keep
  # the original bytes, including Reline's redraws, rather than mocking input.
  class TerminalProbe
    def initialize(reader, writer)
      @reader, @writer = reader, writer
      @reader.winsize = [24, 100]
      @transcript = +"".b
    end

    def pump(seconds)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
        next unless IO.select([@reader], nil, nil, 0.05)

        data = @reader.read_nonblock(16_384, exception: false)
        if data.nil?
          @closed = true
          break
        end
        next if data == :wait_readable

        @transcript << data.b
        @writer.write("\e[1;1R") if data.include?("\e[6n")
      end
    rescue Errno::EIO
      # PTY master reports EIO after the child closes its slave.
      @closed = true
    end

    def send_keys(keys)
      @writer.write(keys)
      pump(0.35)
    end

    def count(text) = @transcript.scan(text).length

    def wait_for(text, count = 1)
      Timeout.timeout(6) do
        until self.count(text) >= count
          raise "terminal closed before producing #{text.inspect}" if @closed

          pump(0.1)
        end
      end
    rescue Timeout::Error
      tail = @transcript.byteslice(-2_000, 2_000) || @transcript
      raise "terminal did not produce #{text.inspect} #{count} times; transcript tail=#{tail.inspect}"
    end
  end
end
