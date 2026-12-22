# frozen_string_literal: true

require "stringio"
require_relative "helper"
require_relative "../lib/master/voice"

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
      acceptance = { criterion: "the owner suite passes with the change", check: "test_run" }
      model = ScriptedProvider.new(say(JSON.generate(decision: first, reason: "fixture: use value 3", proposals: %w[delete correct reuse], acceptance: acceptance)),
                                   say(revision_ballot), say(JSON.generate(decision: "KEEP", reason: "fixture: corrected", acceptance: acceptance)))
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

  def repair(provider, council, **options)
    agent = -> { Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: @log) }
    Master::Fix.new(root: @dir, tools: @tools, ledger: @ledger, agent: agent, council: council, log: @log, **options).run(["auth.rb"])
  end

  def test_rejected_patch_is_revised_verified_and_reviewed_again
    # Per-pass critique rejects the first diff at pass end; the next pass
    # revises, the accepted digest is recorded, and closing never re-polls
    # an identical patch.
    provider = ScriptedProvider.new(*edit_steps("1", "2"), *edit_steps("2", "3"), *review_steps)
    council = reviewers
    outcome = repair(provider, council)
    assert_equal "PASS", outcome.status, outcome.reason
    assert_equal "VALUE = 3\n", File.read(File.join(@dir, "auth.rb"))
    votes = @ledger.receipts.select { |receipt| receipt.tool == "council_patch" }
    assert_equal [false, true], votes.map(&:ok)
    refute_equal votes.first.before, votes.last.before
    assert_equal ["r2"], JSON.parse(votes.first.output).dig("alternative_review", "qualified")
    # One closing verification: the rejected intermediate patch is never
    # re-verified, only the accepted final bytes are.
    assert_equal 1, @ledger.receipts.count { |receipt| receipt.target == ".: rake test" && receipt.ok }
    assert provider.requests.any? { |request| request[:history].any? { |entry| entry[:text].to_s.include?("fixture: use value 3") && entry[:text].to_s.include?("critique_proposals") } }
  end

  def test_preexisting_consequential_change_cannot_bypass_council
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    outcome = repair(ScriptedProvider.new(*review_steps), nil)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "requires three"
    assert_empty @ledger.writes
  end

  # Answers as any persona or ballot seat, the way a relayed session does.
  def lead(*decisions)
    model = Object.new
    model.define_singleton_method(:label) { "relay:lead" }
    model.define_singleton_method(:chat) do |**request|
      ballot = request[:history].first[:text].include?("decision KEEP, REJECT")
      data = if ballot
               { decision: decisions.size > 1 ? decisions.shift : decisions.first, reason: "use value 3",
                 acceptance: { criterion: "the owner suite passes with the change", check: "test_run" } }
             else
               { observation: "Value drifts. Use value 3.", proposals: %w[delete correct reuse] }
             end
      { text: JSON.generate(data), calls: [] }
    end
    model
  end

  def test_single_model_debates_aloud_and_its_rejection_revises_the_patch
    output = StringIO.new
    provider = ScriptedProvider.new(*edit_steps("1", "2"), *edit_steps("2", "3"), *review_steps)
    outcome = repair(provider, nil, lead: lead("REJECT", "KEEP"), full_roster: true, council_io: output)
    assert_equal "VALUE = 3\n", File.read(File.join(@dir, "auth.rb"))
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "requires three separately configured"
    assert_match(/^council0: Architect: Value drifts\. Use value 3\.$/, output.string)
    assert_match(/^council0: Skeptic to .+: Value drifts/, output.string)
    receipts = @ledger.receipts.select { |receipt| receipt.tool == "council_patch" }
    assert_equal [false, false], receipts.map(&:ok)
    assert_equal 1, JSON.parse(receipts.last.output).fetch("distinct_models")
  end

  def test_terminal_run_speaks_the_whole_exchange
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    spoken = nil
    Master::Voice.stub(:play_council, ->(events, **) { spoken = events; nil }) do
      repair(ScriptedProvider.new(*review_steps), nil, lead: lead("KEEP"), full_roster: true, speak_council: {})
    end
    names = Master::Council.repair_personas("auth.rb")
    assert_equal names + names + Master::Agent::SPECIALISTS, spoken.map { |event| event.fetch(:specialist) }
    assert_equal "KEEP. use value 3", spoken.last.fetch(:content)
  end

  def test_small_change_says_why_the_council_stays_home
    FileUtils.mv(File.join(@dir, "auth.rb"), File.join(@dir, "value.rb"))
    commit_all(@dir)
    File.write(File.join(@dir, "value.rb"), "VALUE = 2\n")
    output = StringIO.new
    gap = Master::Council.review_patch(root: @dir, writes: [], paths: ["value.rb"], specialists: nil, ledger: @ledger, io: output)
    assert_nil gap
    assert_match(/council0: not convened: value\.rb/, output.string)
  end

  def test_relayed_seats_get_time_to_answer
    deadline = nil
    Master::Council.stub(:roster_proposals, ->(*args) { deadline = args.last - Process.clock_gettime(Process::CLOCK_MONOTONIC) }) do
      Master::Council.stub(:roster_critiques, nil) do
        Master::Council.roster_review(task: "x", specialists: { "a" => lead("KEEP") }, constitution: nil, ledger: @ledger)
      end
    end
    assert_operator deadline, :>, Master::Council::ROSTER_DEADLINE
  end

  def test_preexisting_patch_is_reviewed_and_rejection_is_not_polled
    File.write(File.join(@dir, "auth.rb"), "VALUE = 2\n")
    council = reviewers
    outcome = repair(ScriptedProvider.new(*review_steps, *review_steps), council)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "no revised patch"
    assert council.values.all? { |model| model.requests.size == 2 }
    assert council.values.all? { |model| model.requests.first[:history].first[:text].include?("+VALUE = 2") }
    assert_empty @ledger.writes
  end

  def test_settle_patch_receipt_records_correlated_findings
    output = StringIO.new
    votes = {
      "architect" => { "decision" => "REJECT", "reason" => "Value drifts. Use value 3." },
      "skeptic" => { "decision" => "REJECT", "reason" => "value drifts. use value 3." },
      "editor" => { "decision" => "KEEP", "reason" => "clean" }
    }
    evidence = { paths: ["auth.rb"], models: {}, votes: votes, chats: {}, distinct_models: 3 }
    reason = Master::Council.settle_patch(@ledger, output, "deadbeef", true, evidence)
    receipt = @ledger.receipts.find { |r| r.tool == "council_patch" }
    findings = JSON.parse(receipt.output).fetch("correlated_findings")
    assert_equal ["value drifts. use value 3."], findings.map { |finding| finding.fetch("finding") }
    assert_equal %w[architect skeptic], findings.first.fetch("signatories")
    assert findings.flat_map { |finding| finding.fetch("decisions") }.include?("REJECT")
    assert_includes output.string, "correlated_findings", "the council0 stream names the correlated finding"
    assert_includes reason, "council patch not accepted"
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
    assert council.values.all? { |model| model.requests.size == 2 }
  end
end
