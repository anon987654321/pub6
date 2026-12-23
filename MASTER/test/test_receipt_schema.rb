# frozen_string_literal: true

require_relative "helper"

class TestReceiptSchema < Minitest::Test
  def test_schema_matches_existing_runtime_shapes
    schema = Master::ReceiptSchema
    assert_equal Master::EXIT_CODES.keys, schema::STATUSES
    assert_equal schema::DATA.fetch("receipt").fetch("fields"), Master::Receipt.members.map(&:to_s)
    assert_equal %w[KEEP REJECT INCONCLUSIVE], Master::Council::DECISIONS
  end

  def test_provenance_receipt_loads_and_is_validated
    Dir.mktmpdir do |dir|
      provenance = {
        "provider" => "ollama", "model" => "fixture", "route" => "local",
        "role" => "repair", "prompt_digest" => "a" * 64, "output_digest" => "b" * 64,
        "metadata_status" => "unavailable", "latency_ms" => 0,
        "admission" => { "status" => "local", "evidence" => "loopback" }
      }
      ledger = Master::Ledger.new(dir: dir)
      receipt = ledger.record(tool: "inference", target: "ollama:fixture", ok: true, provenance: provenance)
      assert_equal provenance, receipt.provenance
      assert_equal "inference", Master::Ledger.new(dir: dir, resume: true).receipts.first.tool
      assert_raises(ArgumentError) do
        ledger.record(tool: "inference", target: "ollama:fixture", ok: true, provenance: provenance.merge("route" => "invented"))
      end
    end
  end

  def test_existing_receipts_load_and_append_without_field_migration
    Dir.mktmpdir do |dir|
      legacy = { id: "r1", tool: "read", target: "a.rb", ok: true, at: "2026-12-07T00:00:00Z" }
      File.write(File.join(dir, "receipts.jsonl"), JSON.generate(legacy) + "\n", perm: 0o600)
      ledger = Master::Ledger.new(dir: dir, resume: true)
      assert_equal "r1", ledger.receipts.first.id
      assert_equal "r2", ledger.record(tool: "read", target: "b.rb", ok: true).id
      assert_equal %w[r1 r2], Master::Ledger.new(dir: dir, resume: true).receipts.map(&:id)
    end
  end


  def test_concurrent_threads_allocate_unique_sequential_ids
    Dir.mktmpdir do |dir|
      ledger = Master::Ledger.new(dir: dir)
      ids = Queue.new
      threads = Array.new(4) do
        Thread.new { 10.times { ids << ledger.record(tool: "read", target: "a.rb", ok: true).id } }
      end
      threads.each(&:join)
      values = Array.new(40) { ids.pop }
      assert_equal Array.new(40) { |index| "r#{index + 1}" }, values.sort_by { |id| id.delete_prefix("r").to_i }
      assert_equal 40, File.readlines(File.join(dir, "receipts.jsonl")).size
      assert_equal Array.new(40) { |index| "r#{index + 1}" },
                   Master::Ledger.new(dir: dir, resume: true).receipts.map(&:id)
    end
  end

  def test_concurrent_processes_allocate_unique_sequential_ids
    skip "fork is unavailable" unless Process.respond_to?(:fork)

    Dir.mktmpdir do |dir|
      pids = Array.new(4) do
        fork do
          5.times { Master::Ledger.new(dir: dir).record(tool: "read", target: "a.rb", ok: true) }
          exit! 0
        end
      end
      pids.each { |pid| Process.wait(pid) }
      ids = Master::Ledger.new(dir: dir, resume: true).receipts.map(&:id)
      assert_equal Array.new(20) { |index| "r#{index + 1}" }, ids
    end
  end

  def test_stale_writer_reads_the_journal_before_allocating_an_id
    Dir.mktmpdir do |dir|
      first = Master::Ledger.new(dir: dir)
      first.record(tool: "read", target: "a.rb", ok: true)
      Master::Ledger.new(dir: dir).record(tool: "read", target: "b.rb", ok: true)
      assert_equal "r3", first.record(tool: "read", target: "c.rb", ok: true).id
    end
  end

  def test_incomplete_journal_tail_is_refused_on_resume
    Dir.mktmpdir do |dir|
      path = File.join(dir, "receipts.jsonl")
      File.write(path, JSON.generate(id: "r1", tool: "read", target: "a.rb", ok: true,
                                     at: "2026-12-07T00:00:00Z") + "\n{\"id\":", perm: 0o600)
      assert_raises(ArgumentError) { Master::Ledger.new(dir: dir, resume: true) }
    end
  end

  def test_receipt_store_refuses_unsafe_existing_paths
    Dir.mktmpdir do |dir|
      path = File.join(dir, "receipts.jsonl")
      target = File.join(dir, "unrelated")
      File.write(target, "private original", perm: 0o600)
      ledger = assert_symlink_refused(dir, path, target)
      assert_hardlink_refused(dir, path, target, ledger)
      assert_permissive_refused(dir, path, ledger)
      assert_fifo_refused(dir, path)
      File.chmod(0o755, dir)
      assert_raises(ArgumentError) { Master::Ledger.new(dir: dir) }
    end
  end

  def assert_symlink_refused(dir, path, target)
    File.symlink(target, path)
    assert_raises(SystemCallError) { Master::Ledger.new(dir: dir, resume: true) }
    ledger = Master::Ledger.new(dir: dir)
    assert_raises(SystemCallError) { ledger.record(tool: "read", target: "a.rb", ok: true) }
    assert_empty ledger.receipts
    assert_equal "private original", File.read(target)
    File.unlink(path)
    ledger
  end

  def assert_hardlink_refused(dir, path, target, ledger)
    File.link(target, path)
    assert_raises(ArgumentError) { Master::Ledger.new(dir: dir, resume: true) }
    assert_raises(ArgumentError) { ledger.record(tool: "read", target: "a.rb", ok: true) }
    File.unlink(path)
  end

  def assert_permissive_refused(dir, path, ledger)
    File.write(path, "", perm: 0o644)
    assert_raises(ArgumentError) { Master::Ledger.new(dir: dir, resume: true) }
    assert_raises(ArgumentError) { ledger.record(tool: "read", target: "a.rb", ok: true) }
    assert_empty File.read(path)
    File.unlink(path)
  end

  def assert_fifo_refused(dir, path)
    File.mkfifo(path)
    assert_raises(ArgumentError) { Master::Ledger.new(dir: dir, resume: true) }
    File.unlink(path)
  end

  def test_untrusted_run_does_not_become_test_evidence
    ledger = Master::Ledger.new
    receipt = ledger.record(tool: "run", target: "rake test", ok: true, exit: 0, output: "PASS")
    assert_nil receipt.review_evidence
    receipt = ledger.record(tool: "run", target: "owner tests", ok: false, exit: 1, output: "FAIL", verification: "test_suite")
    assert_equal 1, receipt.review_evidence.dig(:evidence, :exit)
    assert_equal false, receipt.review_evidence.dig(:evidence, :ok)
    refute receipt.ok
  end

  def test_verification_uses_runtime_evidence_not_command_names
    ledger = Master::Ledger.new
    ledger.record(tool: "edit", target: "a.rb", ok: true, before: "old", after: "new")
    ledger.record(tool: "run", target: "rake test", ok: true, exit: 0)
    assert_nil ledger.verification
    ledger.record(tool: "run", target: "owner checks", ok: true, exit: 0, verification: "check")
    assert_equal "r3", ledger.verification.id
    ledger.record(tool: "run", target: "owner checks", ok: false, exit: 1, verification: "check")
    assert_nil ledger.verification
  end

  def test_syntax_evidence_requires_one_matching_stable_changed_file
    ledger = Master::Ledger.new
    ledger.record(tool: "edit", target: "a.rb", ok: true, before: "old", after: "new")
    record = { tool: "run", target: "ruby -c a.rb", ok: true, exit: 0, verification: "syntax",
               subject: "a.rb", before: "new", after: "new" }
    ledger.record(**record.merge(subject: "b.rb"))
    ledger.record(**record.merge(before: "old"))
    assert_nil ledger.verification
    ledger.record(**record)
    assert_equal "r4", ledger.verification.id
    ledger.record(tool: "edit", target: "b.rb", ok: true, before: "old", after: "new")
    ledger.record(**record)
    assert_nil ledger.verification
  end

  def test_invalid_checkpoint_and_intent_are_refused
    state = { "root" => "/fixture", "head" => "a", "args" => [], "phase" => "verification", "updated" => "now" }
    assert_equal state, Master::ReceiptSchema.mission!(state)
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(state.merge("status" => "DONE")) }
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(state.merge("phase" => "invented")) }
    assert_raises(ArgumentError) { Master::ReceiptSchema.validate!("write_intent", { "path" => "a.rb" }) }
    assert_raises(ArgumentError) { Master::ReceiptSchema.validate!("receipt", []) }
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(nil) }
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(state.merge("phase_history" => [{ "from" => nil, "to" => "baseline", "at" => "now" }])) }
  end
  # Each mission kind declares its own phase vocabulary. Repair keeps the long
  # list; a research checkpoint cannot claim a repair phase it never enters.
  def test_every_mission_kind_declares_its_own_phases
    mission = Master::ReceiptSchema::DATA.fetch("mission")
    types = mission.fetch("phases_by_type")
    assert_equal mission.fetch("phases"), types.fetch("repair")
    types.each do |kind, phases|
      assert_equal phases.uniq, phases, kind
      assert_includes phases, "started"
      assert_includes phases, "interrupted"
      assert_includes phases, "finished"
      assert_operator Master::ReceiptSchema.mission_phases(kind).size, :>, 3
    end
  end

  def test_a_checkpoint_must_use_its_own_kind_phase
    research = { "root" => "/r", "head" => "a" * 40, "args" => %w[github ruby], "phase" => "retrieved",
                 "updated" => Time.now.utc.iso8601, "mission_type" => "research" }
    assert_equal research, Master::ReceiptSchema.mission!(research)

    wrong = research.merge("phase" => "rescan")
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(wrong) }

    unknown = research.merge("mission_type" => "gossip")
    assert_raises(ArgumentError) { Master::ReceiptSchema.mission!(unknown) }
  end
end

