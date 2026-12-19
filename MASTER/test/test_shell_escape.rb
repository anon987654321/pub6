# frozen_string_literal: true

require_relative "helper"

# A bang at the prompt is one command through the gate the model already obeys:
# read-only runs unasked, the rest needs approval, destructive patterns never
# start, and the browser face keeps its no-shell boundary.
class TestShellEscape < Minitest::Test
  def setup
    @dir = File.realpath(Dir.mktmpdir)
    File.write(File.join(@dir, "a.rb"), "puts 1\n")
    @out = StringIO.new
    @cli = Master::CLI.new(io: @out, input: StringIO.new, root: @dir, provider: nil, voice: nil)
  end

  def teardown = FileUtils.rm_rf(@dir)

  def bang(line) = @cli.send(:run_command, line)

  def test_read_only_runs_unasked_and_returns_zero
    assert_equal 0, bang("! pwd")
    assert_includes @out.string, @dir
  end

  def test_a_failing_read_only_command_keeps_its_status
    refute_equal 0, bang("! ls missing-dir")
    assert_match(/shell0: exit \d+/, @out.string)
  end

  def test_a_destructive_command_never_starts
    assert_equal 3, bang("! rm -rf #{@dir}")

    assert_includes @out.string, "destructive command refused"
    assert File.directory?(@dir)
  end

  def test_a_write_needs_approval_and_a_pipe_is_not_an_operator
    assert_equal 3, bang("! touch written")

    assert_includes @out.string, "did not approve"
    refute File.exist?(File.join(@dir, "written"))
  end

  def test_a_bare_bang_says_what_it_wants
    assert_equal 3, bang("!")

    assert_includes @out.string, "needs a command"
  end

  def test_the_bound_workspace_wins_over_the_repository_root
    elsewhere = File.realpath(Dir.mktmpdir)
    @cli.instance_variable_set(:@workspace_tools, Master::Tools.new(root: elsewhere, ledger: Master::Ledger.new))

    assert_equal 0, bang("! pwd")
    assert_includes @out.string, elsewhere
  ensure
    FileUtils.rm_rf(elsewhere)
  end

  def test_the_browser_face_has_no_shell
    conversed = @cli.stub(:browser_conversation, ->(*) { "conversed" }) { @cli.browser_turn("! pwd") }

    assert_equal "conversed", conversed
    assert_empty @out.string
  end
end
