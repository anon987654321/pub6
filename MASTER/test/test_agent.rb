# frozen_string_literal: true

require_relative "helper"

class TestAgent < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    File.write(File.join(@dir, "a.rb"), "x = 1\n")
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger)
  end

  def teardown = FileUtils.rm_r(@dir)

  def agent(provider) = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log)

  def test_system_prompt_is_the_constitution_verbatim
    provider = ScriptedProvider.new(say("status: REFUSED"))
    agent(provider).run("hi", scope: @dir)
    assert provider.requests.first[:system].start_with?(Master::Constitution.load.text)
  end

  def test_pass_without_observation_is_inconclusive
    result = agent(ScriptedProvider.new(say("All good.\n\nstatus: PASS"))).run("check", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
  end

  def test_pass_resting_on_a_failed_observation_is_inconclusive
    provider = ScriptedProvider.new(act(call("read", { "path" => "missing.rb" })), say("Read it.\n\nstatus: PASS"))
    assert_equal "INCONCLUSIVE", agent(provider).run("read", scope: @dir).status
  end

  def test_change_without_verification_is_inconclusive
    provider = ScriptedProvider.new(
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      say("Changed a.rb.\n\nstatus: PASS")
    )
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/no passing check/, result.reason)
  end

  def test_change_then_passing_check_is_pass
    provider = ScriptedProvider.new(
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("Changed a.rb; ruby -c reports Syntax OK.\n\nstatus: PASS")
    )
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "PASS", result.status, result.reason
  end

  def test_hypothetical_completion_claim_fails
    provider = ScriptedProvider.new(
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("This would fix the bug.\n\nstatus: PASS")
    )
    assert_equal "FAIL", agent(provider).run("fix", scope: @dir).status
  end

  def test_missing_status_line_is_inconclusive
    assert_equal "INCONCLUSIVE", agent(ScriptedProvider.new(say("Done!"))).run("x", scope: @dir).status
  end

  def test_tool_results_return_to_the_model
    provider = ScriptedProvider.new(act(call("read", { "path" => "a.rb" }, id: "r1")), say("status: REFUSED"))
    agent(provider).run("read", scope: @dir)
    tool_turn = provider.requests.last[:history].find { |m| m[:role] == :tool }
    assert_equal({ role: :tool, id: "r1", name: "read", result: "x = 1\n" }, tool_turn)
  end

  def test_previous_observations_cannot_validate_another_turn
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })), say("Observed.\n\nstatus: PASS"),
      say("No new observation.\n\nstatus: PASS")
    )
    session = agent(provider)
    assert_equal "PASS", session.run("read", scope: @dir).status
    assert_equal "INCONCLUSIVE", session.run("check again", scope: @dir).status
  end

  def test_council_uses_isolated_read_only_histories_and_two_rounds
    proposals = 3.times.map { |i| say(JSON.generate(4.times.map { |j| "role #{i} proposal #{j}" })) }
    critiques = 6.times.map { |i| say("Critique #{i}: tradeoffs and evidence.") }
    provider = ScriptedProvider.new(
      act(call("council", { "task" => "Improve the interface" })),
      *proposals, *critiques, say("Review only.\n\nstatus: INCONCLUSIVE")
    )
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log, full_prompt: true)
    assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    receipt = @ledger.receipts.find { |r| r.tool == "council" }
    assert receipt.ok
    result = JSON.parse(receipt.output)
    assert_equal 12, result.fetch("proposals").values.flatten.size
    assert_equal 2, result.fetch("critiques").size
    assert_equal 9, provider.requests[1, 9].count { |r| r[:tools].empty? && r[:history].size == 1 }
    assert_includes provider.requests[7][:history].first[:text], "Critique 0"
  end

end
