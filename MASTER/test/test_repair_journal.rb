# frozen_string_literal: true

require_relative "helper"

class TestRepairJournal < Minitest::Test
  include TestHelpers

  def setup
    @tmp = File.realpath(Dir.mktmpdir)
    @root = File.join(@tmp, "checkout")
    Dir.mkdir(@root)
    git_repo(@root)
    @path = File.join(@root, "a.rb")
    File.write(@path, "x = 1\n")
    File.chmod(0o755, @path)
    commit_all(@root)
    File.write(@path, "x = 2\n") # Existing operator edit, not the HEAD version.
  end

  def teardown = FileUtils.rm_r(@tmp)

  def journal
    Master::RepairJournal.new(root: @root, base: File.join(@tmp, "state"))
  end

  def done = Master::Result.new(status: "INCONCLUSIVE", reason: "fixture finished", reply: "")

  def interrupt_before_receipt(apply:)
    session = journal
    assert_raises(Interrupt) do
      session.run(["a.rb"]) do |j, ledger|
        j.admit(["a.rb"], [])
        tools = Master::Tools.new(root: @root, ledger: ledger)
        tools.call("read", "path" => "a.rb")
        j.prepare("edit", "a.rb", File.binread(@path), "x = 3\n", 0o755)
        File.write(@path, "x = 3\n") if apply
        raise Interrupt
      end
    end
    state = Master::RepairJournal.current(base: File.join(@tmp, "state"))
    assert_equal "interrupted", state.fetch("phase")
    assert_equal "admitted", state.fetch("interrupted_phase")
    assert_equal "INCONCLUSIVE", state.fetch("status")
    session.dir
  end

  def test_repair_state_refuses_checkout_alias_before_creating_directories
    alias_path = File.join(@tmp, "checkout-alias")
    File.symlink(@root, alias_path)
    error = assert_raises(Master::RepairJournal::Error) do
      Master::RepairJournal.new(root: @root, base: File.join(alias_path, "new-state"))
    end
    assert_match(/outside checkout/, error.message)
    refute File.exist?(File.join(@root, "new-state"))
  end

  def test_repair_state_cannot_equal_checkout
    root = File.join(@tmp, "repair")
    Dir.mkdir(root, 0o700)
    error = assert_raises(Master::RepairJournal::Error) do
      Master::RepairJournal.new(root: root, base: @tmp)
    end
    assert_match(/outside checkout/, error.message)
  end

  def test_required_removed_dependency_is_restored_with_original_mode_and_evidence
    File.write(@path, "x = 1\n")
    caller = File.join(@root, "caller.rb")
    File.write(caller, "require_relative 'a'\n")
    commit_all(@root)

    journal.run(%w[a.rb caller.rb]) do |j, ledger|
      j.admit(%w[a.rb caller.rb], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      expected = { "a.rb" => Digest::SHA256.file(@path).hexdigest,
                   "caller.rb" => Digest::SHA256.file(caller).hexdigest }
      remove_fixture_dependency_within_scope(tools, expected)
      refute File.exist?(@path)
      assert_nil expected.fetch("a.rb")
      removal = ledger.latest_writes.last
      measure_and_recover_removed_dependency(j, ledger, tools, expected)
      assert_dependency_restored_with_evidence(ledger, removal, expected)
      assert_repeat_removal_refused(tools, expected)
      done
    end
  end

  def remove_fixture_dependency_within_scope(tools, expected)
    tools.with_write_scope(%w[a.rb caller.rb], expected_digests: expected) do
      tools.call("read", "path" => "a.rb")
      assert_match(/removed a.rb/, tools.call("remove", "path" => "a.rb", "reason" => "fixture redundancy"))
    end
  end

  def measure_and_recover_removed_dependency(j, ledger, tools, expected)
    runner = Master::Fix.new(root: @root, tools: tools, ledger: ledger, journal: j, log: quiet_log)
    runner.instance_variable_set(:@expected_digests, expected)
    runner.instance_variable_set(:@foreign_paths, Set.new)
    measured = Master::Scan.new(%w[a.rb caller.rb], root: @root, removed: ledger.removed_paths).run.measure
    assert_equal [["caller.rb", "a.rb"]], measured.fetch(:architecture).fetch(:missing_local_dependencies)
    assert runner.send(:recover_removed_dependencies, measured)
  end

  def assert_dependency_restored_with_evidence(ledger, removal, expected)
    assert_equal "x = 1\n", File.read(@path)
    assert_equal 0o755, File.stat(@path).mode & 0o777
    assert_equal Digest::SHA256.file(@path).hexdigest, expected.fetch("a.rb")
    assert_empty ledger.removed_paths
    event = ledger.receipts.last
    assert_equal "blocker_recovery", event.tool
    assert_equal removal.id, event.subject
  end

  def assert_repeat_removal_refused(tools, expected)
    tools.with_write_scope(["a.rb"], expected_digests: expected) do
      assert_match(/already reversed/, tools.call("remove", "path" => "a.rb", "reason" => "repeat removal"))
    end
  end

  def test_dependency_restore_retries_after_interrupted_unapplied_intent
    File.write(@path, "x = 1\n")
    assert_raises(Interrupt) do
      journal.run(["a.rb"]) do |j, ledger|
        j.admit(["a.rb"], [])
        tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
        expected = { "a.rb" => Digest::SHA256.file(@path).hexdigest }
        tools.with_write_scope(["a.rb"], expected_digests: expected) do
          tools.call("read", "path" => "a.rb")
          assert_match(/removed a.rb/, tools.call("remove", "path" => "a.rb", "reason" => "fixture"))
        end
        j.prepare("write", "a.rb", nil, "x = 1\n", 0o755)
        raise Interrupt
      end
    end
    refute File.exist?(@path)
    journal.run([], resume_only: true) do |j, ledger|
      assert ledger.receipts.any? { |row| row.tool == "write_aborted" }
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      tools.restore_removed_dependency("a.rb", caller: "caller.rb", expected_digests: { "a.rb" => nil })
      assert_equal "x = 1\n", File.read(@path)
      assert_equal 0o755, File.stat(@path).mode & 0o777
      done
    end
  end

  def test_dependency_restore_preserves_a_reappeared_file
    File.write(@path, "x = 1\n")
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      expected = { "a.rb" => Digest::SHA256.file(@path).hexdigest }
      tools.with_write_scope(["a.rb"], expected_digests: expected) do
        tools.call("read", "path" => "a.rb")
        assert_match(/removed a.rb/, tools.call("remove", "path" => "a.rb", "reason" => "fixture redundancy"))
      end
      File.write(@path, "operator work\n")
      assert_raises(Master::Tools::Denied) do
        tools.restore_removed_dependency("a.rb", caller: "caller.rb", expected_digests: expected)
      end
      assert_equal "operator work\n", File.read(@path)
      # Reconciliation refuses foreign changes; restore fixture absence only.
      File.unlink(@path)
      done
    end
  end

  def test_new_ruby_syntax_blocker_is_rejected_without_mutation
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      digest = Digest::SHA256.file(@path).hexdigest
      tools.with_write_scope(["a.rb"], expected_digests: { "a.rb" => digest }) do
        assert_match(/syntax would regress/, tools.call("write", "path" => "a.rb", "content" => "def broken(\n"))
        assert_equal "x = 2\n", File.read(@path)
        assert_empty ledger.writes
        assert ledger.receipts.any? { |r| r.tool == "blocker_recovery" }
        assert_match(/wrote a.rb/, tools.call("write", "path" => "a.rb", "content" => "x = 3\n"))
      end
      assert_equal "x = 3\n", File.read(@path)
      done
    end
  end

  def test_unfinished_names_an_interrupted_checkpoint_and_no_finished_one
    base = File.join(@tmp, "state")
    assert_nil Master::RepairJournal.unfinished(base: base), "no checkpoint, nothing unfinished"

    interrupt_before_receipt(apply: false)
    state = Master::RepairJournal.unfinished(base: base)
    assert_equal "interrupted", state.fetch("phase")
    assert_equal ["a.rb"], state.fetch("files")
    assert_equal "interrupted", Master::RepairJournal.current(base: base).fetch("phase")

    finished = File.join(@tmp, "finished")
    Dir.mkdir(finished)
    git_repo(finished)
    File.write(File.join(finished, "a.rb"), "x = 1\n")
    commit_all(finished)
    other = File.join(@tmp, "finished-state")
    Master::RepairJournal.new(root: finished, base: other).run(["a.rb"]) do |mission, _ledger|
      mission.admit(["a.rb"], [])
      done
    end
    assert_equal "finished", Master::RepairJournal.current(base: other).fetch("phase")
    assert_nil Master::RepairJournal.unfinished(base: other), "a finished mission is not unfinished"
  end

  def test_status_reads_the_current_checkpoint_and_never_a_pid
    session = journal
    session.run(["a.rb"]) do |mission, _ledger|
      mission.admit(["a.rb"], [])
      done
    end
    base = File.join(@tmp, "state")
    mission_path = File.join(session.dir, "mission.json")
    record = JSON.parse(File.read(mission_path))
    record["updated"] = (Time.now - 1200).iso8601
    File.write(mission_path, JSON.generate(record))
    File.chmod(0o600, mission_path)
    File.write(File.join(base, "repair", "pid"), Process.pid.to_s)
    File.write(File.join(base, "repair", "repair.log"), "phase repair at 2020-01-01T00:00:00Z\n")

    out = StringIO.new
    with_held_lease(base) do
      Master::CLI.new(io: out, input: StringIO.new, env: {}, root: @root, state_dir: base).status
    end

    assert_match(/checkout lease held, no checkpoint for 120[01]s/, out.string)
    refute_match(/\bpid\b/i, out.string)
    refute_includes out.string, "repair.log"
  end

  # Hold the real lock the way a live writer does, so status sees exclusion
  # without a PID claim to trust.
  def with_held_lease(base)
    path = File.join(base, "repair", "lock")
    lock = File.open(path, File::RDWR | File::CREAT, 0o600)
    File.chmod(0o600, path)
    lock.flock(File::LOCK_EX)
    yield
  ensure
    lock&.close
  end

  def test_status_names_a_finished_mission_with_no_proof_receipt
    session = journal
    session.run(["a.rb"]) do |mission, _ledger|
      mission.admit(["a.rb"], [])
      done
    end
    path = File.join(session.dir, "mission.json")
    record = JSON.parse(File.read(path))
    record.delete("result_receipt")
    File.write(path, JSON.generate(record))
    File.chmod(0o600, path)

    out = StringIO.new
    Master::CLI.new(io: out, input: StringIO.new, env: {}, root: @root, state_dir: File.join(@tmp, "state")).status

    assert_includes out.string, "transition_missing proof; durable handoff missing"
  end

  def test_a_process_that_dies_mid_mission_is_named_at_resume
    base = File.join(@tmp, "state")
    pid = fork do
      Master::RepairJournal.new(root: @root, base: base).run(["a.rb"]) do |mission, _ledger|
        mission.admit(["a.rb"], [])
        exit! 9
      end
    end
    Process.wait(pid)

    crashed = Master::RepairJournal.current(base: base)
    assert_equal "admitted", crashed.fetch("phase")
    refute Master::RepairJournal.lease_held?(base: base), "a dead writer must not keep the lease"
    assert_equal ["admitted→baseline"], Master::MissionChain.missing(crashed)

    _out, err = capture_io do
      journal.run([], resume_only: true) do |mission, _ledger|
        assert_equal "transition_missing", mission.state.fetch("interruption_reason")
        done
      end
    end
    assert_match(/resuming from admitted after transition_missing/, err)

    resumed = Master::RepairJournal.current(base: base)
    assert_equal "finished", resumed.fetch("phase")
    assert_equal({ from: "admitted", action: "transition_missing" }, Master::MissionChain.resume_point(resumed))
    assert(resumed.fetch("phase_history").any? { |row| row["from"] == "admitted" && row["to"] == "interrupted" },
           "the missing transition must be recorded before reconciliation")
  end

  def test_clean_advanced_head_starts_a_new_mission_without_reusing_old_evidence
    old_dir = interrupt_before_receipt(apply: true)
    old_checkpoint = File.binread(File.join(old_dir, "mission.json"))
    old_preimage = File.binread(File.join(old_dir, "00000001.before"))
    commit_all(@root)

    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
    fresh = journal
    fresh.run(["a.rb"]) do |j, ledger|
      refute_equal old_dir, j.dir
      assert_equal File.basename(old_dir), j.state.fetch("superseded_mission")
      assert_empty ledger.receipts
      assert_equal "x = 3\n", File.read(@path)
      done
    end
    assert_equal old_checkpoint, File.binread(File.join(old_dir, "mission.json"))
    assert_equal old_preimage, File.binread(File.join(old_dir, "00000001.before"))
    assert_equal "x = 3\n", File.read(@path)
  end

  def test_advanced_head_with_local_edits_starts_fresh_and_keeps_them
    old_dir = interrupt_before_receipt(apply: true)
    commit_all(@root)
    File.write(@path, "operator edit\n")
    capture_io { journal.run(["a.rb"]) { done } }
    assert_equal "operator edit\n", File.read(@path)
    id, state = Master::RepairJournal.current_record(base: File.join(@tmp, "state"))
    refute_equal File.basename(old_dir), id
    assert_equal File.basename(old_dir), state.fetch("superseded_mission")
    assert File.directory?(old_dir), "the old evidence was removed"
  end

  def test_advanced_head_restarts_only_explicit_scope_not_old_pending_sequence
    first = journal
    first.run_sequence([["MASTER"], ["RAILS"]]) do |j, _|
      j.pause("fixture interrupted")
      done
    end
    commit_all(@root)
    journal.run(["a.rb"]) do |j, ledger|
      assert_equal ["a.rb"], j.args
      assert_empty j.state.fetch("remaining_groups", [])
      assert_empty j.state.fetch("prior_missions", [])
      assert_empty ledger.receipts
      done
    end
    assert_equal [["RAILS"]], first.state.fetch("remaining_groups")
  end

  def test_explicit_resume_never_creates_or_repeats_a_finished_mission
    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
    first = journal
    first.run(["a.rb"]) { |j, _| j.pause("provider offline"); done }
    journal.run([], resume_only: true) do |j, _|
      assert_equal first.dir, j.dir
      assert_equal ["a.rb"], j.args
      done
    end
    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
  end

  def test_free_sequence_retains_policy_across_resume_and_next_owner
    first = journal
    first.run_sequence([["MASTER"], ["RAILS"]], free_only: true) do |j, _|
      assert_equal true, j.state.fetch("free_only")
      j.pause("model offline")
      done
    end
    resumed = journal
    visited = []
    resumed.run_sequence([[]], resume_only: true) do |j, _|
      assert_equal true, j.state.fetch("free_only")
      visited << j.args
      done
    end
    assert_equal [["MASTER"], ["RAILS"]], visited
    journal.run(["OPENBSD"]) do |j, _|
      refute j.state.key?("free_only")
      done
    end
  end

  def test_sequence_resume_retains_completed_members_and_pending_owners
    groups = [%w[MASTER], %w[RAILS], %w[OPENBSD]]
    first = journal
    visited = []
    first.run_sequence(groups) do |j, _|
      visited << j.args
      j.pause("provider unavailable") if j.args == ["RAILS"]
      done
    end
    assert_equal groups.first(2), visited
    assert_equal [["OPENBSD"]], first.state.fetch("remaining_groups")
    assert_equal [["MASTER"]], first.state.fetch("prior_missions").map { |row| row.fetch("args") }

    # A new request joins the queue behind the unfinished work.
    resumed = journal
    visited.clear
    resumed.run_sequence([["STUDIO"], ["OPENBSD"]]) do |j, _|
      visited << j.args
      done
    end
    assert_equal groups.drop(1) + [["STUDIO"]], visited
    assert_equal groups + [["STUDIO"]], resumed.sequence_report.map { |row| row.fetch("args") }
    assert_equal 4, resumed.sequence_report.map { |row| row.fetch("id") }.uniq.size
    assert_empty resumed.state.fetch("remaining_groups", [])
    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
  end

  def test_sequence_resumes_at_next_owner_after_intermission_crash
    first = journal
    open = first.method(:open_mission)
    first.define_singleton_method(:open_mission) do |args, **options|
      raise Interrupt if args == ["RAILS"]

      open.call(args, **options)
    end
    assert_raises(Interrupt) do
      first.run_sequence([["MASTER"], ["RAILS"]]) { done }
    end
    assert_equal "finished", first.state.fetch("phase")
    assert_equal [["RAILS"]], first.state.fetch("remaining_groups")
    resumed = journal
    resumed.run_sequence([[]], resume_only: true) do |j, _|
      assert_equal ["RAILS"], j.args
      done
    end
    assert_equal [%w[MASTER], %w[RAILS]], resumed.sequence_report.map { |row| row.fetch("args") }
    assert_equal ["INCONCLUSIVE", "INCONCLUSIVE"], resumed.sequence_report.map { |row| row.fetch("status") }
  end

  def test_resume_cannot_adopt_a_different_constitution
    digest = "a" * 64
    journal.run(["a.rb"]) do |j, _|
      j.bind_constitution(digest)
      j.pause("fixture interrupted")
      done
    end
    journal.run([], resume_only: true) do |j, _|
      j.bind_constitution(digest)
      assert_raises(Master::RepairJournal::Error) { j.bind_constitution("b" * 64) }
      assert_equal digest, j.state.fetch("constitution_digest")
      done
    end
  end

  def test_pass_budget_survives_interruption_and_changed_configuration
    journal.run(["a.rb"]) do |j, _|
      assert_equal [0, 2], j.pass_budget(2)
      j.start_pass(1)
      j.pause("provider unavailable")
      done
    end
    journal.run([], resume_only: true) do |j, _|
      assert_equal [1, 2], j.pass_budget(100)
      j.start_pass(2)
      assert_raises(Master::RepairJournal::Error) { j.start_pass(3) }
      done
    end
  end

  def test_resume_keeps_original_preconditions_for_untouched_files
    original = Digest::SHA256.file(@path).hexdigest
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      assert_equal({ "a.rb" => original }, j.expected_identities([["a.rb", original]], ledger))
      j.pause("provider unavailable")
      done
    end
    File.write(@path, "foreign work\n")
    foreign = Digest::SHA256.file(@path).hexdigest
    journal.run([], resume_only: true) do |j, ledger|
      assert_equal({ "a.rb" => original }, j.expected_identities([["a.rb", foreign]], ledger))
      done
    end
    assert_equal "foreign work\n", File.read(@path)
  end

  def test_task_blocker_pause_retains_mission_and_pending_owner
    first = journal
    first.run(["a.rb"]) do |j, _ledger|
      j.admit(["a.rb"], [])
      j.checkpoint("repair", pass: 1, pending_chunk: ["a.rb"])
      j.pause("context does not fit", cause: :task_blocked)
      done
    end
    state = Master::RepairJournal.current(base: File.join(@tmp, "state"))
    assert_equal "interrupted", state.fetch("phase")
    assert_equal "task_blocked", state.fetch("interruption_reason")
    assert_equal ["a.rb"], state.fetch("pending_chunk")
    journal.run([]) do |j, _ledger|
      assert_equal first.dir, j.dir
      assert_equal ["a.rb"], j.state.fetch("pending_chunk")
      assert_equal ["a.rb"], j.scope
      done
    end
  end

  def test_deferred_owner_is_ledgered_and_revisited_on_resume
    first = journal
    first.run(["a.rb"]) do |j, _ledger|
      j.admit(["a.rb"], [])
      j.checkpoint("repair", pass: 1, pending_chunk: ["a.rb"])
      j.defer("a.rb", "model refuses this scope")
      j.pause("context does not fit", cause: :task_blocked)
      done
    end
    state = Master::RepairJournal.current(base: File.join(@tmp, "state"))
    deferred = state.fetch("deferrals")
    assert_equal 1, deferred.size
    assert_equal({ "owner" => "a.rb", "reason" => "model refuses this scope" }, deferred.first.except("deferred_at"))
    assert_match(/\A\d{4}-\d{2}-\d{2}T/, deferred.first.fetch("deferred_at"))
    journal.run([]) do |j, _ledger|
      entry = j.state.fetch("deferrals").first
      assert_equal({ "owner" => "a.rb", "reason" => "model refuses this scope" }, entry.except("deferred_at", "revisited_at"))
      assert_match(/\A\d{4}-\d{2}-\d{2}T/, entry.fetch("revisited_at"))
      done
    end
  end

  def test_transient_provider_pause_retries_same_mission_under_the_lease
    base = File.join(@tmp, "state")
    attempts = 0
    session = journal
    result = session.run(["a.rb"]) do |j, _ledger|
      attempts += 1
      assert_equal true, Master::RepairJournal.lease_held?(base:)
      if attempts < 3
        j.checkpoint("repair", pass: attempts, pending_chunk: ["a.rb"])
        j.pause("provider offline", cause: :provider_unavailable)
        Master::Result.new(status: "INCONCLUSIVE", reason: "provider offline", reply: "")
      else
        done
      end
    end
    assert_equal 3, attempts
    assert_equal "finished", session.state.fetch("phase")
    assert_equal "fixture finished", result.reason
    phases = session.state.fetch("phase_history").map { |entry| entry.fetch("to") }
    assert_equal 2, phases.count("interrupted")
    assert_equal 2, phases.count("resuming")
    assert_equal false, Master::RepairJournal.lease_held?(base:)
  end

  def test_task_blocker_pause_is_not_retried
    attempts = 0
    session = journal
    result = session.run(["a.rb"]) do |j, _ledger|
      attempts += 1
      j.pause("model stalled", cause: :task_blocked)
      Master::Result.new(status: "INCONCLUSIVE", reason: "model stalled", reply: "")
    end
    assert_equal 1, attempts
    assert_equal "interrupted", session.state.fetch("phase")
    assert_equal "task_blocked", session.state.fetch("interruption_reason")
    assert_equal "INCONCLUSIVE", result.status
  end

  def test_safety_stop_pause_is_not_retried
    attempts = 0
    session = journal
    result = session.run(["a.rb"]) do |j, _ledger|
      attempts += 1
      j.pause("constitution changed", cause: :safety_stop)
      Master::Result.new(status: "INCONCLUSIVE", reason: "constitution changed", reply: "")
    end
    assert_equal 1, attempts
    assert_equal "interrupted", session.state.fetch("phase")
    assert_equal "safety_stop", session.state.fetch("interruption_reason")
    assert_equal "INCONCLUSIVE", result.status
  end

  def test_transient_provider_retry_budget_is_bounded_and_leaves_mission_interrupted
    base = File.join(@tmp, "state")
    attempts = 0
    session = journal
    result = session.run(["a.rb"]) do |j, _ledger|
      attempts += 1
      j.pause("provider offline", cause: :provider_unavailable)
      Master::Result.new(status: "INCONCLUSIVE", reason: "provider offline", reply: "")
    end
    assert_equal Master::RepairJournal::MAX_PROVIDER_RETRIES + 1, attempts
    assert_equal "interrupted", session.state.fetch("phase")
    assert_equal "provider_unavailable", session.state.fetch("interruption_reason")
    assert_equal "INCONCLUSIVE", result.status
    assert_equal false, Master::RepairJournal.lease_held?(base:)
  end

  def test_transient_pause_without_pass_budget_is_not_retried
    attempts = 0
    session = journal
    session.run(["a.rb"]) do |j, _ledger|
      attempts += 1
      j.checkpoint("baseline", pass_limit: 1, passes_started: 1)
      j.pause("provider offline", cause: :provider_unavailable)
      done
    end
    assert_equal 1, attempts
    assert_equal "interrupted", session.state.fetch("phase")
    assert_equal "provider_unavailable", session.state.fetch("interruption_reason")
  end

  def test_exhausted_provider_retries_do_not_advance_the_sequence
    attempts = 0
    session = journal
    session.run_sequence([["MASTER"], ["RAILS"]]) do |j, _ledger|
      attempts += 1
      j.pause("provider offline", cause: :provider_unavailable)
      done
    end
    assert_equal Master::RepairJournal::MAX_PROVIDER_RETRIES + 1, attempts
    assert_equal "interrupted", session.state.fetch("phase")
    assert_equal [["RAILS"]], session.state.fetch("remaining_groups")
    assert_empty session.state.fetch("prior_missions", [])
  end

  def test_resume_recovers_rename_without_receipt_and_preserves_operator_preimage
    dir = interrupt_before_receipt(apply: true)
    assert_equal "x = 2\n", File.binread(File.join(dir, "00000001.before"))
    journal.run([]) do |j, ledger|
      assert_equal dir, j.dir
      assert_equal ["a.rb"], j.scope
      assert_equal "r2", ledger.receipts.last.id
      assert ledger.receipts.last.write?
      assert_equal Digest::SHA256.hexdigest("x = 3\n"), ledger.receipts.last.after
      assert_match(/recovered/, ledger.receipts.last.output)
      assert_equal ["a.rb"], ledger.unread_changes
      done
    end
  end

  def test_resume_aborts_unapplied_intent_and_can_write_again
    interrupt_before_receipt(apply: false)
    journal.run(["a.rb"]) do |j, ledger|
      assert_equal "write_aborted", ledger.receipts.last.tool
      assert_empty ledger.writes
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      assert_equal "edited a.rb", tools.call("edit", "path" => "a.rb", "old" => "2", "new" => "4")
      assert_equal 0o755, File.stat(@path).mode & 0o777
      assert_equal "00000002", ledger.receipts.last.intent
      done
    end
    assert_equal "x = 4\n", File.read(@path)
  end

  def test_receipted_removal_retains_preimage_and_requires_observed_absence
    File.write(@path, "x = 1\n")
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      digests = { "a.rb" => Digest::SHA256.file(@path).hexdigest }
      args = { "path" => "a.rb", "reason" => "same behavior owned by b.rb" }
      assert_match(/error:/, tools.call("remove", args))
      tools.with_write_scope(["a.rb"], expected_digests: digests) do
        assert_match(/read the admitted preimage/, tools.call("remove", args))
        tools.call("read", "path" => "a.rb")
        assert_match(/removed a.rb/, tools.call("remove", args))
        refute File.exist?(@path)
        assert_nil digests["a.rb"]
        assert_equal ["a.rb"], ledger.removed_paths
        assert_equal "x = 1\n", File.binread(File.join(j.dir, "00000001.before"))
        assert_equal ["a.rb"], ledger.unread_changes
        assert_match(/absent: a.rb/, tools.call("read", "path" => "a.rb"))
        assert_empty ledger.unread_changes
        ledger.record_integration_review(ledger.latest_writes, "integration: behavior lives in b.rb")
        assert_nil ledger.integration_gap
        assert_empty Master::Scan.new(["a.rb"], root: @root, removed: ledger.removed_paths).run.skipped
        assert_match(/deleted file mode/, Master::Council.current_patch(@root, ledger.latest_writes))
      end
      done
    end
  end

  def test_removal_refuses_operator_preimage
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      tools.call("read", "path" => "a.rb")
      tools.with_write_scope(["a.rb"], expected_digests: { "a.rb" => Digest::SHA256.file(@path).hexdigest }) do
        assert_match(/preserve uncommitted source/, tools.call("remove", "path" => "a.rb", "reason" => "redundant"))
      end
      assert_equal "x = 2\n", File.read(@path)
      assert_empty ledger.writes
      done
    end
  end

  def test_removal_preserves_staged_changes_even_when_worktree_matches_head
    File.write(@path, "staged\n")
    assert system("git", "-C", @root, "add", "a.rb")
    File.write(@path, "x = 1\n")
    journal.run(["a.rb"]) do |j, ledger|
      j.admit(["a.rb"], [])
      tools = Master::Tools.new(root: @root, ledger: ledger, journal: j)
      tools.call("read", "path" => "a.rb")
      tools.with_write_scope(["a.rb"], expected_digests: { "a.rb" => Digest::SHA256.file(@path).hexdigest }) do
        assert_match(/preserve staged operator changes/, tools.call("remove", "path" => "a.rb", "reason" => "duplicate"))
      end
      assert_equal "x = 1\n", File.read(@path)
      assert_empty ledger.writes
      done
    end
  end

  def test_interrupted_removal_reconciles_absence_without_inventing_review
    File.write(@path, "x = 1\n")
    assert_raises(Interrupt) do
      journal.run(["a.rb"]) do |j, ledger|
        j.admit(["a.rb"], [])
        Master::Tools.new(root: @root, ledger: ledger).call("read", "path" => "a.rb")
        j.prepare("remove", "a.rb", File.binread(@path), nil, 0o755)
        File.unlink(@path)
        raise Interrupt
      end
    end
    journal.run([]) do |_j, ledger|
      assert_equal ["a.rb"], ledger.removed_paths
      assert_equal ["a.rb"], ledger.unread_changes
      refute File.exist?(@path)
      done
    end
  end

  def test_external_edit_never_overwritten_during_resume
    dir = interrupt_before_receipt(apply: true)
    File.write(@path, "operator changed\n")
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk "unsafe resume" } }
    assert_includes error.message, dir
    assert_equal "operator changed\n", File.read(@path)
  end

  def test_resume_refuses_missing_corrupt_or_redirected_preimage
    dir = interrupt_before_receipt(apply: true)
    path = File.join(dir, "00000001.before")
    File.rename(path, "#{path}.saved")
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    assert_includes error.message, "unreadable journal file"
    File.symlink("#{path}.saved", path)
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    assert_includes error.message, "unsafe journal file"
    File.unlink(path)
    File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write("corrupted") }
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    assert_includes error.message, "preimage digest mismatch"
    assert_equal "corrupted", File.binread(path)
    assert_equal "x = 3\n", File.binread(@path)
    File.rename("#{path}.saved", path)
    journal.run([]) do |_j, ledger|
      assert ledger.receipts.last.write?
      done
    end
  end

  def test_resume_refuses_mismatched_intent_identity
    dir = interrupt_before_receipt(apply: true)
    path = File.join(dir, "00000001.json")
    original = File.binread(path)
    File.write(path, JSON.generate(JSON.parse(original).merge("id" => "00000002")))
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    assert_includes error.message, "write intent identity mismatch"
    assert_equal "x = 3\n", File.binread(@path)
    File.binwrite(path, original)
    journal.run([]) { done }
  end

  def test_resume_refuses_external_mode_change_even_when_bytes_match
    dir = interrupt_before_receipt(apply: true)
    File.chmod(0o644, @path)
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk "unsafe mode change" } }
    assert_includes error.message, "source mode changed"
    assert_includes error.message, dir
    assert_equal 0o644, File.stat(@path).mode & 0o777
    assert_equal "x = 3\n", File.read(@path)
    assert_equal "x = 2\n", File.binread(File.join(dir, "00000001.before"))
    File.chmod(0o755, @path)
    journal.run([]) do |_j, ledger|
      assert ledger.receipts.last.write?
      done
    end
  end

  def test_status_observes_current_phase_without_claiming_a_live_process
    base = File.join(@tmp, "state")
    assert_nil Master::RepairJournal.current(base: base)
    journal.run(["a.rb"]) do |j, _ledger|
      j.checkpoint("verification")
      state = Master::RepairJournal.current(base: base)
      assert_equal "verification", state.fetch("phase")
      assert_equal state, JSON.parse(File.read(File.join(j.dir, "mission.json")))
      done
    end
    assert_equal "finished", Master::RepairJournal.current(base: base).fetch("phase")
  end

  def test_status_trusts_symlinked_ancestors_but_not_checkpoint_links
    File.symlink(@tmp, File.join(@tmp, "alias"))
    linked = File.join(@tmp, "alias", "state")
    journal.run(["a.rb"]) { done }
    assert_equal "finished", Master::RepairJournal.current(base: linked).fetch("phase")

    repair = File.join(@tmp, "state", "repair")
    id = File.read(File.join(repair, "current")).strip
    File.rename(File.join(repair, id), File.join(@tmp, "moved"))
    File.symlink(File.join(@tmp, "moved"), File.join(repair, id))
    error = assert_raises(Master::RepairJournal::Error) { Master::RepairJournal.current(base: linked) }
    assert_equal "unsafe repair checkpoint path", error.message
  end

  def test_resume_and_status_reject_unsafe_current_pointer
    base = File.join(@tmp, "state")
    journal.run(["a.rb"]) { done }
    pointer = File.join(base, "repair", "current")
    id = File.read(pointer)
    File.rename(pointer, "#{pointer}.saved")
    File.symlink("#{pointer}.saved", pointer)
    [-> { Master::RepairJournal.current(base: base) }, -> { journal.run([]) { flunk "unsafe new mission" } }].each do |read|
      error = assert_raises(Master::RepairJournal::Error, &read)
      assert_equal "unsafe repair checkpoint pointer", error.message
    end
    assert_equal id, File.read("#{pointer}.saved")
    assert File.symlink?(pointer)

    File.unlink(pointer)
    File.symlink("#{pointer}.missing", pointer)
    assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk "dangling pointer" } }
    assert File.symlink?(pointer)
  end

  def test_resume_refuses_redirected_mission_state
    base = File.join(@tmp, "state")
    session = journal
    assert_raises(Interrupt) { session.run(["a.rb"]) { raise Interrupt } }
    state = File.join(session.dir, "mission.json")
    File.rename(state, "#{state}.saved")
    File.symlink("#{state}.saved", state)
    before = File.binread("#{state}.saved")
    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk "unsafe resume" } }
    assert_equal before, File.binread("#{state}.saved")
    assert File.symlink?(state)
    assert_equal "x = 2\n", File.read(@path)
  end

  def test_exception_terminalizes_the_current_phase_and_releases_the_lease
    base = File.join(@tmp, "state")
    assert_raises(IOError) do
      journal.run(["a.rb"]) do |j, _ledger|
        j.checkpoint("baseline")
        raise IOError, "private diagnostic"
      end
    end
    state = Master::RepairJournal.current(base: base)
    assert_equal "interrupted", state.fetch("phase")
    assert_equal "baseline", state.fetch("interrupted_phase")
    assert_equal "phase_error", state.fetch("interruption_reason")
    assert_equal "IOError", state.fetch("failure_class")
    assert_equal "INCONCLUSIVE", state.fetch("status")
    refute_includes JSON.generate(state), "private diagnostic"
    journal.run([]) { |_j, _ledger| done }
  end

  def test_lease_observation_is_read_only_and_rejects_redirects
    base = File.join(@tmp, "state")
    assert_nil Master::RepairJournal.lease_held?(base: base)
    session = journal
    session.run(["a.rb"]) do |j, _|
      before = File.binread(File.join(j.dir, "mission.json"))
      assert_equal true, Master::RepairJournal.lease_held?(base: base)
      assert_equal before, File.binread(File.join(j.dir, "mission.json"))
      done
    end
    assert_equal false, Master::RepairJournal.lease_held?(base: base)
    lock = File.join(base, "repair", "lock")
    File.rename(lock, "#{lock}.saved")
    File.symlink("#{lock}.saved", lock)
    assert_raises(Master::RepairJournal::Error) { Master::RepairJournal.lease_held?(base: base) }
  end

  def test_stalled_preflight_keeps_lease_until_owner_dies_and_explicit_resume_recovers
    reader, writer = IO.pipe
    pid = fork_stalled_preflight(reader, writer)
    writer.close
    assert IO.select([reader], nil, nil, 5), "preflight checkpoint was never reached"
    directory = reader.readline.chomp
    assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
    Process.kill("KILL", pid)
    _, status = Process.wait2(pid)
    pid = nil
    assert_equal Signal.list.fetch("KILL"), status.termsig
    resume_stalled_preflight(directory)
  ensure
    if pid
      Process.kill("KILL", pid)
      Process.wait(pid)
    end
    reader&.close
    writer&.close
  end

  def fork_stalled_preflight(reader, writer)
    fork do
      reader.close
      journal.run(["a.rb"]) do |j, _|
        j.checkpoint("model preflight")
        writer.puts(j.dir)
        writer.close
        sleep
      end
    end
  end

  def resume_stalled_preflight(directory)
    journal.run([], resume_only: true) do |j, _|
      assert_equal directory, j.dir
      assert_equal ["a.rb"], j.args
      assert_equal "model preflight", j.state.fetch("interrupted_phase")
      assert_equal "transition_missing", j.state.fetch("interruption_reason")
      done
    end
  end

  def test_abrupt_exit_records_missing_transition_on_resume
    base = File.join(@tmp, "state")
    pid = fork do
      journal.run(["a.rb"]) do |j, _ledger|
        j.checkpoint("verification")
        exit! 17
      end
    end
    _, status = Process.wait2(pid)
    assert_equal 17, status.exitstatus
    assert_equal "verification", Master::RepairJournal.current(base: base).fetch("phase")
    journal.run([]) do |j, _ledger|
      assert_equal "resuming", j.state.fetch("phase")
      assert_equal "verification", j.state.fetch("interrupted_phase")
      assert_equal "transition_missing", j.state.fetch("interruption_reason")
      assert_nil j.state.fetch("status")
      done
    end
    assert_equal "finished", Master::RepairJournal.current(base: base).fetch("phase")
  end

  def test_missing_transition_does_not_inherit_an_earlier_exception_class
    assert_raises(IOError) { journal.run(["a.rb"]) { raise IOError } }
    pid = fork do
      journal.run([]) do |j, _ledger|
        j.checkpoint("verification")
        exit! 17
      end
    end
    _, status = Process.wait2(pid)
    assert_equal 17, status.exitstatus
    journal.run([]) do |j, _ledger|
      assert_equal "transition_missing", j.state.fetch("interruption_reason")
      assert_nil j.state.fetch("failure_class")
      done
    end
  end

  def test_phase_history_preserves_interruption_and_resume_without_claiming_completion
    assert_raises(Interrupt) do
      journal.run(["a.rb"]) do |j, _ledger|
        j.checkpoint("baseline")
        raise Interrupt
      end
    end
    journal.run([]) do |j, _ledger|
      history = j.state.fetch("phase_history")
      assert_equal %w[started baseline interrupted resuming], history.map { |entry| entry.fetch("to") }
      assert_equal "INCONCLUSIVE", history[2].fetch("status")
      assert_equal "operator_interrupt", history[2].fetch("interruption_reason")
      refute history[1].key?("status")
      done
    end
    state = Master::RepairJournal.current(base: File.join(@tmp, "state"))
    assert_equal "finished", state.fetch("phase_history").last.fetch("to")
    assert_equal "INCONCLUSIVE", state.fetch("phase_history").last.fetch("status")
  end

  def test_interrupted_new_file_intent_can_resume_without_inventing_a_write
    assert_raises(Interrupt) do
      journal.run(["a.rb"]) do |j, _ledger|
        j.prepare("write", "new.rb", nil, "new\n", 0o644)
        raise Interrupt
      end
    end
    journal.run([]) do |_j, ledger|
      assert_equal "write_aborted", ledger.receipts.last.tool
      assert_nil ledger.receipts.last.before
      assert_empty ledger.writes
      refute File.exist?(File.join(@root, "new.rb"))
      done
    end
  end

  def test_missing_command_exit_preserves_streamed_bytes_and_terminalizes_once
    assert_raises(Interrupt) do
      journal.run(["a.rb"]) do |j, ledger|
        j.checkpoint("verification")
        start = ledger.record(tool: "run_started", target: "owner tests", ok: false, verification: "test_suite")
        ledger.record(tool: "run_output", target: start.target, ok: false, intent: start.id, output: "YWJj")
        raise Interrupt
      end
    end
    journal.run([]) do |_j, ledger|
      assert_equal %w[run_started run_output run_interrupted], ledger.receipts.map(&:tool)
      assert_equal "r1", ledger.receipts.last.intent
      assert_includes ledger.receipts.last.output, "transition_missing"
      refute ledger.receipts.last.ok
      assert_nil ledger.verification
      raise Interrupt
    end
  rescue Interrupt
    journal.run([]) do |_j, ledger|
      assert_equal 1, ledger.receipts.count { |receipt| receipt.tool == "run_interrupted" }
      done
    end
  end

  def test_lock_refuses_shared_inode_public_mode_and_fifo
    session = journal
    lock = File.join(@tmp, "state", "repair", "lock")
    File.write(lock, "")
    File.chmod(0o600, lock)
    File.link(lock, "#{lock}.alias")
    error = assert_raises(Master::RepairJournal::Error) { session.run(["a.rb"]) { flunk } }
    assert_equal "unsafe repair lock", error.message
    File.unlink("#{lock}.alias")
    File.chmod(0o644, lock)
    assert_raises(Master::RepairJournal::Error) { session.run(["a.rb"]) { flunk } }
    File.unlink(lock)
    File.mkfifo(lock, 0o600)
    assert_raises(Master::RepairJournal::Error) { session.run(["a.rb"]) { flunk } }
    File.unlink(lock)
    session.run(["a.rb"]) { done }
  end

  def test_status_and_resume_refuse_shared_checkpoint_inodes
    base = File.join(@tmp, "state")
    session = journal
    assert_raises(Interrupt) { session.run(["a.rb"]) { raise Interrupt } }
    [File.join(base, "repair", "current"), File.join(session.dir, "mission.json")].each do |path|
      File.link(path, "#{path}.alias")
      assert_raises(Master::RepairJournal::Error) { Master::RepairJournal.current(base: base) }
      assert_raises(Master::RepairJournal::Error) { journal.run([], resume_only: true) { flunk } }
      File.unlink("#{path}.alias")
      File.chmod(0o644, path)
      assert_raises(Master::RepairJournal::Error) { Master::RepairJournal.current(base: base) }
      File.chmod(0o600, path)
    end
    journal.run([], resume_only: true) { done }
  end

  def test_resume_refuses_shared_or_public_preimage
    dir = interrupt_before_receipt(apply: true)
    path = File.join(dir, "00000001.before")
    File.link(path, "#{path}.alias")
    error = assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    assert_includes error.message, "unsafe journal file"
    File.unlink("#{path}.alias")
    File.chmod(0o644, path)
    assert_raises(Master::RepairJournal::Error) { journal.run([]) { flunk } }
    File.chmod(0o600, path)
    journal.run([]) do |_j, ledger|
      assert ledger.receipts.last.write?
      done
    end
  end

  def test_checkout_lock_refuses_parallel_repairs
    journal.run(["a.rb"]) do |_j, _ledger|
      error = assert_raises(Master::RepairJournal::Error) { journal.run(["a.rb"]) { flunk "parallel repair" } }
      assert_match(/another repair/, error.message)
      done
    end
  end

  def test_finished_checkpoint_references_a_durable_result_not_a_test
    session = journal
    session.run(["a.rb"]) { |_j, _ledger| done }
    state = Master::RepairJournal.current(base: File.join(@tmp, "state"))
    ledger = Master::Ledger.new(dir: session.dir, resume: true)
    result = ledger.receipts.last
    assert_equal "mission_result", result.tool
    assert_equal result.id, state.fetch("result_receipt")
    assert_equal state.fetch("status"), JSON.parse(result.output).fetch("status")
    assert_equal state.fetch("head"), JSON.parse(result.output).fetch("head")
    refute result.observation?
    assert_nil ledger.verification
  end

  def test_receipts_do_not_reuse_ids_after_resume
    session = journal
    assert_raises(Interrupt) do
      session.run(["a.rb"]) do |_j, ledger|
        ledger.record(tool: "read", target: "a.rb", ok: true)
        raise Interrupt
      end
    end
    journal.run(["a.rb"]) do |_j, ledger|
      assert_equal "r2", ledger.record(tool: "read", target: "a.rb", ok: true).id
      done
    end
  end
end
