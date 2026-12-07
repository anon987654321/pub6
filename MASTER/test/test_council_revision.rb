# frozen_string_literal: true

require_relative "helper"

class TestCouncilRevision < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    git_repo(@dir)
    File.write(File.join(@dir, "auth.rb"), "VALUE = 1\n")
    File.write(File.join(@dir, "Rakefile"), "task(:test) { puts 'fixture check' }\n")
    commit_all(@dir)
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger)
    @log = quiet_log
  end

  def teardown = FileUtils.rm_r(@dir)

  def reviewers
    Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      first = i == 1 ? "REJECT" : "KEEP"
      model = ScriptedProvider.new(say(JSON.generate(decision: first, reason: "fixture: use value 3")),
                                   say(JSON.generate(decision: "KEEP", reason: "fixture: corrected")))
      model.define_singleton_method(:label) { "local:#{role}" }
      [role, model]
    end
  end

  def edit_steps(old, new_value)
    [
      act(call("read", { "path" => "auth.rb" })),
      act(call("edit", { "path" => "auth.rb", "old" => old, "new" => new_value })),
      act(call("read", { "path" => "auth.rb" })),
      act(call("run", { "command" => "ruby -c auth.rb" })),
      say("integration: auth.rb owns the value; no extra layer.\n\nReviewed.\n\nstatus: PASS")
    ]
  end

  def review_steps
    [act(call("read", { "path" => "auth.rb" })), say("Reviewed.\n\nstatus: PASS")]
  end

  def repair(provider, council)
    agent = -> { Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: @log) }
    Master::Fix.new(root: @dir, tools: @tools, ledger: @ledger, agent: agent, council: council, log: @log).run(["auth.rb"])
  end

  def test_rejected_patch_is_revised_verified_and_reviewed_again
    provider = ScriptedProvider.new(*edit_steps("1", "2"), *review_steps, *edit_steps("2", "3"), *review_steps)
    council = reviewers
    outcome = repair(provider, council)
    assert_equal "PASS", outcome.status, outcome.reason
    assert_equal "VALUE = 3\n", File.read(File.join(@dir, "auth.rb"))
    votes = @ledger.receipts.select { |receipt| receipt.tool == "council_patch" }
    assert_equal [false, true], votes.map(&:ok)
    refute_equal votes.first.before, votes.last.before
    assert_equal 2, @ledger.receipts.count { |receipt| receipt.target == ".: rake test" && receipt.ok }
    assert provider.requests.any? { |request| request[:history].any? { |entry| entry[:text].to_s.include?("fixture: use value 3") } }
  end

  def test_preexisting_consequential_change_cannot_bypass_council
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    outcome = repair(ScriptedProvider.new(*review_steps), nil)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "requires three"
    assert_empty @ledger.writes
  end

  def test_preexisting_patch_is_reviewed_and_rejection_is_not_polled
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    council = reviewers
    outcome = repair(ScriptedProvider.new(*review_steps, *review_steps), council)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "no revised patch"
    assert council.values.all? { |model| model.requests.size == 1 }
    assert council.values.all? { |model| model.requests.first[:history].first[:text].include?("+VALUE = 2") }
    assert_empty @ledger.writes
  end

  def test_reverted_change_has_no_final_patch_to_review
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    outcome = repair(ScriptedProvider.new(*edit_steps("2", "1"), *review_steps), nil)
    assert_equal "PASS", outcome.status, outcome.reason
    assert_equal "VALUE = 1\n", File.read(File.join(@dir, "auth.rb"))
    refute_empty @ledger.writes
    refute @ledger.receipts.any? { |receipt| receipt.tool == "council_patch" }
  end

  def test_unchanged_rejected_patch_is_not_reviewed_again
    provider = ScriptedProvider.new(*edit_steps("1", "2"), *review_steps, *review_steps)
    council = reviewers
    outcome = repair(provider, council)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_match(/no revised patch/, outcome.reason)
    assert_equal "VALUE = 2\n", File.read(File.join(@dir, "auth.rb"))
    assert council.values.all? { |model| model.requests.size == 1 }
  end
end
