# frozen_string_literal: true

require_relative "helper"

class TestProvenance < Minitest::Test
  def provider
    Master::Provider.new(name: "ollama", model: "fixture:latest", key: nil,
                         base: "http://127.0.0.1:11434/v1", format: :openai)
  end

  def capture(usage: nil, reply: { text: "answer", calls: [] }, role: "repair")
    Master::Provenance.capture(
      provider: provider, system: "system", history: [{ role: :user, text: "question" }],
      reply: reply, usage: usage, started: Process.clock_gettime(Process::CLOCK_MONOTONIC) - 0.001,
      role: role, constitution_digest: "a" * 64
    )
  end

  def test_measured_zero_stays_zero
    record = capture(usage: { "prompt_tokens" => 0, "completion_tokens" => 0,
                              "prompt_tokens_details" => { "cached_tokens" => 0 } })
    assert_equal "measured", record["metadata_status"]
    assert_equal 0, record["input_tokens"]
    assert_equal 0, record["output_tokens"]
    assert_equal 0, record["cache_read_tokens"]
    assert_equal 64, record["constitution_digest"].size
    assert_equal({ "status" => "local", "evidence" => "loopback ollama endpoint" }, record["admission"])
  end

  def test_unavailable_metadata_is_nil_not_zero
    record = capture
    assert_equal "unavailable", record["metadata_status"]
    refute record.key?("input_tokens")
    refute record.key?("output_tokens")
    assert_equal "repair", record["role"]
    assert_equal "local", record["route"]
    assert_match(/\A[0-9a-f]{64}\z/, record["prompt_digest"])
  end

  def test_partial_usage_is_marked
    record = capture(usage: { "prompt_tokens" => 3, "completion_tokens" => 4 })
    assert_equal "partial", record["metadata_status"]
    assert_equal 3, record["input_tokens"]
    assert_equal 4, record["output_tokens"]
  end

  def test_validation_rejects_missing_unknown_and_invalid_values
    valid = capture
    assert_equal valid, Master::Provenance.validate!(valid)
    assert_raises(ArgumentError) { Master::Provenance.validate!(valid.except("admission")) }
    assert_raises(ArgumentError) { Master::Provenance.validate!(valid.merge("extra" => 1)) }
    assert_raises(ArgumentError) { Master::Provenance.validate!(valid.merge("role" => "invented")) }
    assert_raises(ArgumentError) { Master::Provenance.validate!(valid.merge("prompt_digest" => "no")) }
    assert_raises(ArgumentError) { Master::Provenance.validate!(valid.merge("latency_ms" => -1)) }
  end

  def test_record_appends_an_inference_receipt
    Dir.mktmpdir do |dir|
      ledger = Master::Ledger.new(dir: dir)
      record = capture(usage: { "prompt_tokens" => 2, "completion_tokens" => 1 })
      receipt = Master::Provenance.record!(ledger, record, target: provider.label)
      assert_equal "inference", receipt.tool
      assert_equal provider.label, receipt.target
      assert_equal record["prompt_digest"], receipt.before
      assert_equal record["output_digest"], receipt.after
      assert_equal record, receipt.provenance
      assert_equal "r1", Master::Ledger.new(dir: dir, resume: true).receipts.first.id
    end
  end

  def test_record_binds_prior_evidence_and_verification_receipts
    ledger = Master::Ledger.new
    run = ledger.record(tool: "run", target: "owner tests", ok: true, exit: 0,
                       output: "1 runs, 1 assertions", verification: "test_suite")
    record = Master::Provenance.record!(ledger, capture, target: provider.label)
    assert_equal [Digest::SHA256.hexdigest(run.output)], record.provenance["evidence_digests"]
    assert_equal [run.id], record.provenance["verification_refs"]
  end

  def test_stats_do_not_turn_missing_counts_into_zero
    ledger = Master::Ledger.new
    first = capture(usage: { "prompt_tokens" => 10, "completion_tokens" => 5 })
    first["latency_ms"] = 2
    second = capture(usage: { "prompt_tokens" => 20 })
    second["latency_ms"] = 4
    Master::Provenance.record!(ledger, first, target: provider.label)
    Master::Provenance.record!(ledger, second, target: provider.label)
    row = Master::Provenance.stats(ledger.receipts).first
    assert_equal 2, row[:calls]
    assert_equal 2, row[:measured]
    assert_equal 30, row[:input_tokens]
    assert_equal 5, row[:output_tokens]
    assert_equal 3.0, row[:avg_latency_ms]
    assert_nil row[:cost]
  end

  def test_redaction_removes_prompt_and_credentials
    record = capture.merge("prompt" => "secret", "api_key" => "ghp_x", "authorization" => "Bearer y")
    redacted = Master::Provenance.redact!(record)
    refute redacted.key?("prompt")
    refute redacted.key?("api_key")
    refute redacted.key?("authorization")
    assert_equal true, redacted["redacted"]
  end

  def test_outcome_stats_group_by_verification_ref
    ledger = Master::Ledger.new
    ledger.record(tool: "run", target: "owner tests", ok: true, exit: 0,
                output: "1 runs, 1 assertions", verification: "test_fix")

    # record! enriches with the last verified receipt as verification_refs
    Master::Provenance.record!(ledger, capture(usage: { "prompt_tokens" => 10, "completion_tokens" => 5 }),
                             target: provider.label)
    Master::Provenance.record!(ledger, capture(usage: { "prompt_tokens" => 7, "completion_tokens" => 2 }),
                             target: provider.label)

    outcomes = Master::Provenance.outcome_stats(ledger.receipts)
    by_outcome = outcomes.to_h { |row| [row[:outcome], row] }
    # Both inferences bind the last verified run; they group under it.
    assert_equal 1, by_outcome.size
    assert_equal 2, by_outcome.values.first[:calls]
    assert_equal 17, by_outcome.values.first[:input_tokens]
    assert_equal 7, by_outcome.values.first[:output_tokens]
    refute by_outcome.key?("unqualified")
  end

  def test_outcome_stats_unqualified_when_no_verification
    ledger = Master::Ledger.new
    record = capture(usage: { "prompt_tokens" => 3, "completion_tokens" => 1 })
    Master::Provenance.record!(ledger, record, target: provider.label)
    outcomes = Master::Provenance.outcome_stats(ledger.receipts)
    assert_equal 1, outcomes.size
    assert_equal "unqualified", outcomes.first[:outcome]
    assert_equal 3, outcomes.first[:input_tokens]
  end
end
