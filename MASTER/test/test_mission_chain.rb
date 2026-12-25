# frozen_string_literal: true

require_relative "helper"

class TestMissionChain < Minitest::Test
  include TestHelpers

  def history(*phases)
    rows = phases.each_cons(2).map { |from, to| { "from" => from, "to" => to } }
    [{ "from" => nil, "to" => phases.first }, *rows]
  end

  def state(*phases, status: nil)
    { "phase" => phases.last, "status" => status, "phase_history" => history(*phases) }
  end

  def complete
    state("started", "scope", "admitted", "baseline", "repair", "rescan", "verification", "finished", status: "PASS")
      .merge("files" => ["a.rb"], "passes_started" => 1, "result_receipt" => "r1")
  end

  def test_a_finished_mission_without_a_proof_receipt_names_the_edge
    assert_equal ["proof"], Master::MissionChain.missing_edges(complete.merge("result_receipt" => nil))
  end

  def test_a_repair_phase_without_a_started_pass_names_the_edge
    repaired = complete.merge("passes_started" => 0)

    assert_equal ["pass"], Master::MissionChain.missing_edges(repaired)
  end

  def test_an_admitted_mission_with_an_empty_scope_names_the_link_edge
    assert_equal ["link"], Master::MissionChain.missing_edges(complete.merge("files" => []))
  end

  def test_an_edge_is_not_blamed_before_it_is_owed
    assert_empty Master::MissionChain.missing_edges(state("started", "scope", "admitted"))
    assert_empty Master::MissionChain.missing_edges(complete)
  end

  def test_a_complete_chain_has_no_gaps
    assert_empty Master::MissionChain.missing(complete)
    assert_nil Master::MissionChain.unsupported_claim(complete)
  end

  def test_a_research_mission_owes_its_own_chain
    jumped = state("started", "admitted", "finished", status: "PASS")
              .merge("mission_type" => "research", "result_receipt" => "r1")
    assert_equal ["admitted→retrieved"], Master::MissionChain.missing(jumped)
    assert_equal "admitted→retrieved", Master::MissionChain.unsupported_claim(jumped)

    whole = state("started", "admitted", "retrieved", "finished", status: "PASS")
             .merge("mission_type" => "research", "result_receipt" => "r1")
    assert_empty Master::MissionChain.missing(whole)
    assert_nil Master::MissionChain.unsupported_claim(whole)
  end

  def test_a_research_mission_owes_no_checkout_edges
    whole = state("started", "admitted", "retrieved", "finished", status: "PASS")
             .merge("mission_type" => "research", "result_receipt" => "r1")
    assert_empty Master::MissionChain.missing_edges(whole)
    assert_equal ["proof"], Master::MissionChain.missing_edges(whole.merge("result_receipt" => nil))
  end

  def test_a_jump_over_verification_is_named_as_an_edge
    jumped = state("started", "scope", "admitted", "baseline", "finished", status: "PASS")

    assert_equal ["baseline→verification"], Master::MissionChain.missing(jumped)
    assert_equal "baseline→verification", Master::MissionChain.unsupported_claim(jumped)
  end

  def test_a_mission_that_never_admitted_files_is_named
    gaps = Master::MissionChain.missing(state("started", "scope", "baseline", "verification", "finished"))

    assert_equal ["started→admitted"], gaps
  end

  def test_an_inconclusive_finish_claims_nothing_and_is_not_a_gap_report
    stopped = state("started", "scope", "admitted", "baseline", "finished", status: "INCONCLUSIVE")

    refute_empty Master::MissionChain.missing(stopped)
    assert_nil Master::MissionChain.unsupported_claim(stopped)
  end

  def test_an_unfinished_mission_owes_the_next_link
    gaps = Master::MissionChain.missing(state("started", "scope", "admitted"))

    assert_equal ["admitted→baseline"], gaps
  end

  def test_a_missing_or_unordered_history_is_not_read_as_progress
    assert_equal ["started→admitted"], Master::MissionChain.missing({ "phase" => "finished" })

    reordered = { "phase_history" => [{ "to" => "baseline" }, { "to" => "scope" }, { "to" => "started" }] }
    assert_includes Master::MissionChain.missing(reordered), "started→admitted"
  end

  def test_a_resume_point_needs_a_move_past_the_interruption
    interrupted_only = { "phase" => "interrupted", "interruption_reason" => "operator_interrupt",
                         "phase_history" => [{ "to" => "started" }, { "to" => "admitted" },
                                             { "from" => "admitted", "to" => "interrupted" }] }
    assert_nil Master::MissionChain.resume_point(interrupted_only)

    resumed = interrupted_only.merge(
      "phase_history" => interrupted_only["phase_history"] + [{ "from" => "interrupted", "to" => "resuming" }]
    )
    assert_equal({ from: "admitted", action: "operator_interrupt" }, Master::MissionChain.resume_point(resumed))
  end

  def test_the_last_interruption_names_the_resume_point
    state = { "interruption_reason" => "transition_missing",
              "phase_history" => [{ "to" => "admitted" }, { "from" => "admitted", "to" => "interrupted" },
                                  { "from" => "interrupted", "to" => "resuming" },
                                  { "from" => "resuming", "to" => "repair" },
                                  { "from" => "repair", "to" => "interrupted" },
                                  { "from" => "interrupted", "to" => "resuming" }] }

    assert_equal({ from: "repair", action: "transition_missing" }, Master::MissionChain.resume_point(state))
  end

  def test_status_says_where_a_resumed_mission_picked_up
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checkout")
      Dir.mkdir(root)
      git_repo(root)
      File.write(File.join(root, "a.rb"), "x = 1\n")
      commit_all(root)
      state = File.join(dir, "state")
      journal = Master::RepairJournal.new(root: root, base: state)
      capture_io do
        assert_raises(Interrupt) do
          journal.run(["a.rb"]) do |mission, _ledger|
            mission.admit(["a.rb"], [])
            raise Interrupt
          end
        end
        journal.run([], resume_only: true) do |mission, _ledger|
          mission.checkpoint("baseline")
          Master::Result.new(status: "INCONCLUSIVE", reason: "fixture", reply: "")
        end
      end

      out = StringIO.new
      Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root, state_dir: state).status

      assert_includes out.string, "resumed from admitted after operator_interrupt"
    end
  end

  def test_status_names_a_pass_claim_whose_chain_is_incomplete
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checkout")
      Dir.mkdir(root)
      git_repo(root)
      File.write(File.join(root, "a.rb"), "x = 1\n")
      commit_all(root)
      state = File.join(dir, "state")
      Master::RepairJournal.new(root: root, base: state).run(["a.rb"]) do |mission, _ledger|
        mission.admit(["a.rb"], [])
        mission.checkpoint("baseline")
        Master::Result.new(status: "PASS", reason: "fixture", reply: "")
      end

      out = StringIO.new
      Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root, state_dir: state).status

      assert_includes out.string, "transition_missing baseline→verification; PASS claim unsupported"
    end
  end

  def test_a_link_is_ordered_only_when_both_ends_were_visited_in_order
    visited = %w[admit link repair pass finish]

    assert Master::MissionChain.before?(visited, "admit", "repair"), "an earlier link precedes a later one"
    refute Master::MissionChain.before?(visited, "repair", "admit"), "a later link does not precede an earlier one"
    refute Master::MissionChain.before?(visited, "admit", "publish"), "an unvisited link has no order"
    refute Master::MissionChain.before?(visited, "admit", "admit"), "a link does not precede itself"
  end

  # One lifecycle walked end to end with a fault at each stage, one test per
  # stage: the process dies mid-repair, the resumed verification fails, and a
  # follow-up mission converges to a proven PASS.
  def checkout(dir)
    root = File.join(dir, "checkout")
    Dir.mkdir(root)
    git_repo(root)
    path = File.join(root, "a.rb")
    File.write(path, "x = 1\n")
    commit_all(root)
    [root, path]
  end

  def test_an_interrupted_mid_repair_mission_records_its_gap
    Dir.mktmpdir do |dir|
      root, path = checkout(dir)
      base = File.join(dir, "state")
      assert_raises(Interrupt) do
        Master::RepairJournal.new(root: root, base: base).run(["a.rb"]) do |mission, _ledger|
          mission.admit(["a.rb"], [])
          mission.checkpoint("baseline", pass_limit: 2, passes_started: 0)
          mission.start_pass(1)
          mission.prepare("edit", "a.rb", "x = 1\n", "x = 2\n", File.stat(path).mode & 0o777)
          File.write(path, "x = 2\n")
          raise Interrupt
        end
      end
      crashed = Master::RepairJournal.current(base: base)
      assert_equal "interrupted", crashed.fetch("phase")
      assert_equal "repair", crashed.fetch("interrupted_phase")
      assert_equal ["baseline→verification"], Master::MissionChain.missing(crashed)
    end
  end

  def test_a_failed_verification_finishes_inconclusive_and_claims_nothing
    Dir.mktmpdir do |dir|
      root, path = checkout(dir)
      base = File.join(dir, "state")
      assert_raises(Interrupt) do
        Master::RepairJournal.new(root: root, base: base).run(["a.rb"]) do |mission, _ledger|
          mission.admit(["a.rb"], [])
          mission.prepare("edit", "a.rb", "x = 1\n", "x = 2\n", File.stat(path).mode & 0o777)
          raise Interrupt
        end
      end
      capture_io do
        Master::RepairJournal.new(root: root, base: base).run([], resume_only: true) do |mission, _ledger|
          mission.checkpoint("verification")
          Master::Result.new(status: "INCONCLUSIVE", reason: "no passing test run", reply: "")
        end
      end
      stopped = Master::RepairJournal.current(base: base)
      assert_equal "finished", stopped.fetch("phase")
      assert_equal "INCONCLUSIVE", stopped.fetch("status")
      assert_nil Master::MissionChain.unsupported_claim(stopped)
      assert_equal({ from: "admitted", action: "operator_interrupt" }, Master::MissionChain.resume_point(stopped))
    end
  end

  def test_a_follow_up_mission_completes_the_chain_to_a_proven_pass
    Dir.mktmpdir do |dir|
      root, path = checkout(dir)
      File.write(path, "x = 3\n")
      final_base = File.join(dir, "state")
      capture_io do
        Master::RepairJournal.new(root: root, base: final_base).run(["a.rb"]) do |mission, ledger|
          mission.admit(["a.rb"], [])
          mission.checkpoint("baseline", pass_limit: 1, passes_started: 0)
          mission.start_pass(1)
          mission.prepare("edit", "a.rb", "x = 3\n", "x = 4\n", File.stat(path).mode & 0o777)
          File.write(path, "x = 4\n")
          ledger.record(tool: "run", target: "rake test", ok: true, exit: 0)
          mission.checkpoint("verification")
          Master::Result.new(status: "PASS", reason: "fixture converged", reply: "")
        end
      end
      final = Master::RepairJournal.current(base: final_base)
      assert_equal "finished", final.fetch("phase")
      assert_equal "PASS", final.fetch("status")
      assert_empty Master::MissionChain.missing(final)
      assert_nil Master::MissionChain.unsupported_claim(final)
      refute_empty final.fetch("result_receipt").to_s
    end
  end
end
