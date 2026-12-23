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

  def test_a_fallback_records_its_origin_and_reason
    seat = provider
    seat.fallback = ["oxllm:free", "admission failed"]
    record = Master::Provenance.capture(provider: seat, system: "system",
                                        history: [{ role: :user, text: "question" }],
                                        reply: { text: "answer", calls: [] }, usage: nil,
                                        started: Process.clock_gettime(Process::CLOCK_MONOTONIC) - 0.001)

    assert_equal "oxllm:free", record["fallback_origin"]
    assert_equal "admission failed", record["fallback_reason"]
    assert_equal record, Master::Provenance.validate!(record)
  end

  def test_a_direct_call_records_no_fallback
    record = capture

    refute record.key?("fallback_origin")
    refute record.key?("fallback_reason")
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

  def test_accepted_repair_stats_bind_calls_to_each_published_commit
    ledger = Master::Ledger.new
    first = capture(usage: { "prompt_tokens" => 10, "completion_tokens" => 5, "cost" => 0.5, "currency" => "USD" })
    first["latency_ms"] = 1200
    Master::Provenance.record!(ledger, first, target: provider.label)
    noisy = capture # unavailable usage and cost, still a measured latency
    noisy["latency_ms"] = 50
    Master::Provenance.record!(ledger, noisy, target: provider.label)
    ledger.record(tool: "git_commit", target: "refs/heads/main", ok: true, output: "c1" * 10)
    ledger.record(tool: "git_push", target: "refs/heads/main", ok: true, output: "c1" * 10)
    second = capture(usage: { "prompt_tokens" => 7, "completion_tokens" => 3, "cost" => 0.25, "currency" => "USD" })
    second["latency_ms"] = 800
    Master::Provenance.record!(ledger, second, target: provider.label)
    ledger.record(tool: "edit", target: "a.rb", ok: true, before: "x", after: "y")
    ledger.record(tool: "git_commit", target: "refs/heads/main", ok: true, output: "c2" * 10)
    ledger.record(tool: "git_push", target: "refs/heads/main", ok: true, output: "c2" * 10)

    rows = Master::Provenance.accepted_repair_stats(ledger.receipts)
    assert_equal 2, rows.size
    assert_equal({ commit: "c1" * 10, calls: 2, measured: 1, latency_ms: 1250,
                   input_tokens: 10, output_tokens: 5, cost: 0.5,
                   cost_currency: "USD", cost_unavailable: 1 }, rows.first)
    assert_equal({ commit: "c2" * 10, calls: 1, measured: 1, latency_ms: 800,
                   input_tokens: 7, output_tokens: 3, cost: 0.25,
                   cost_currency: "USD", cost_unavailable: 0 }, rows.last)
  end

  def test_accepted_repair_stats_refuse_to_invent_costs_or_currencies
    ledger = Master::Ledger.new
    free = capture
    free["latency_ms"] = 100
    Master::Provenance.record!(ledger, free, target: provider.label)
    ledger.record(tool: "git_push", target: "refs/heads/main", ok: true, output: "c3" * 10)
    mixed = capture(usage: { "prompt_tokens" => 1, "completion_tokens" => 1, "cost" => 1, "currency" => "USD" })
    Master::Provenance.record!(ledger, mixed, target: provider.label)
    other = capture(usage: { "prompt_tokens" => 1, "completion_tokens" => 1, "cost" => 2, "currency" => "EUR" })
    Master::Provenance.record!(ledger, other, target: provider.label)
    unpriced = capture
    Master::Provenance.record!(ledger, unpriced, target: provider.label)
    ledger.record(tool: "git_push", target: "refs/heads/main", ok: true, output: "c4" * 10)

    rows = Master::Provenance.accepted_repair_stats(ledger.receipts)
    refute rows.first.key?(:cost)
    refute rows.first.key?(:cost_currency)
    refute rows.first.key?(:input_tokens)
    assert_equal 1, rows.first[:cost_unavailable]
    assert_equal 3, rows.last[:cost] # only measured costs sum
    assert_equal 1, rows.last[:cost_unavailable] # the unpriced call is counted, never folded into the sum
    refute rows.last.key?(:cost_currency) # mixed currencies never average into one
  end

  def test_accepted_repair_stats_without_publications_is_empty
    ledger = Master::Ledger.new
    Master::Provenance.record!(ledger, capture, target: provider.label)
    assert_empty Master::Provenance.accepted_repair_stats(ledger.receipts)
  end

  def test_provenance_command_reports_routes_and_accepted_repairs
    Dir.mktmpdir do |dir|
      ledger = Master::Ledger.new(dir: dir)
      priced = capture(usage: { "prompt_tokens" => 4, "completion_tokens" => 2, "cost" => 0.1, "currency" => "USD" })
      priced["latency_ms"] = 300
      Master::Provenance.record!(ledger, priced, target: provider.label)
      ledger.record(tool: "git_push", target: "refs/heads/main", ok: true, output: "c5" * 10)
      io = StringIO.new
      cli = Master::CLI.new(io: io, provider: nil, voice: nil, state_dir: dir)
      status = cli.dispatch(["provenance"])
      assert_equal 0, status
      lines = io.string.lines
      assert_match(/\Aprovenance: ollama:fixture:latest repair; calls 1; measured 1;/, lines[0])
      assert_match(/\Aprovenance: accepted repair #{ "c5" * 10 }; calls 1; measured 1; latency_ms 300; cost 0.1; cost_currency USD; cost_unavailable 0\n\z/, lines[1])
    end
  end

  def test_provenance_json_carries_a_versioned_schema_with_both_sections
    Dir.mktmpdir do |dir|
      ledger = Master::Ledger.new(dir: dir)
      Master::Provenance.record!(ledger, capture, target: provider.label)
      io = StringIO.new
      cli = Master::CLI.new(io: io, provider: nil, voice: nil, state_dir: dir)
      status = cli.dispatch(["provenance", "--json"])
      assert_equal 0, status
      payload = JSON.parse(io.string)
      assert_equal 1, payload.fetch("schema")
      assert_equal [["ollama", "fixture:latest", "repair"]], payload.fetch("routes").map { |row| row.values_at("provider", "model", "role") }
      assert_empty payload.fetch("accepted_repairs")
    end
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
