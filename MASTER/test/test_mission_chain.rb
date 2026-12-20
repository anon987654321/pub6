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
  end

  def test_a_complete_chain_has_no_gaps
    assert_empty Master::MissionChain.missing(complete)
    assert_nil Master::MissionChain.unsupported_claim(complete)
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
end
