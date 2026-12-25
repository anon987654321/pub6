# frozen_string_literal: true

require_relative "helper"

# The browser face is a read-only surface. The operator, who holds the token,
# also gets the CLI's read-only commands that need no model and change nothing,
# so the web terminal reads like bin/master. A visitor never does, and neither
# does anyone get a command that repairs, deploys, captures or follows.
class TestBrowserOperatorCommands < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def setup
    @out = StringIO.new
    @cli = Master::CLI.new(io: @out, input: StringIO.new, root: ROOT, provider: nil, voice: nil)
  end

  def turn(line, operator:) = @cli.browser_turn(line, allow_check: false, file_tools: operator)

  def test_the_operator_runs_the_read_only_commands
    Master::CLI::BROWSER_OPERATOR_COMMANDS.each do |name|
      refute_equal "REFUSED", turn("/#{name}", operator: true).status, "/#{name} was refused for the operator"
    end
  end

  def test_the_operator_set_is_the_six_read_only_commands
    assert_equal %w[council dmesg doctor provenance receipts todo], Master::CLI::BROWSER_OPERATOR_COMMANDS.sort
  end

  def test_doctor_output_reaches_the_transcript
    turn("/doctor", operator: true)

    assert_match(/ruby/i, @out.string)
  end

  def test_a_visitor_is_refused_every_one_of_them
    Master::CLI::BROWSER_OPERATOR_COMMANDS.each do |name|
      result = turn("/#{name}", operator: false)

      assert_equal "REFUSED", result.status, "/#{name} ran for a visitor"
      assert_equal "use the local CLI for this command", result.reason
    end
  end

  def test_the_operator_still_cannot_repair_deploy_or_capture
    %w[fix resume deploy redeploy capture check plan lint models probe research browse].each do |name|
      assert_equal "REFUSED", turn("/#{name}", operator: true).status, "/#{name} ran in the browser"
    end
  end

  def test_the_operator_cannot_follow_a_log_or_speak
    assert_equal "REFUSED", turn("/dmesg --follow", operator: true).status
    assert_equal "REFUSED", turn("/council --speak", operator: true).status
  end

  def test_help_names_the_operator_commands_only_to_the_operator
    visitor = turn("/help", operator: false).reply
    operator = turn("/help", operator: true).reply

    refute_includes visitor, "/todo"
    assert_includes operator, "/todo"
    assert_includes operator, "/doctor"
  end
end
