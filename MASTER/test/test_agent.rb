# frozen_string_literal: true

require "stringio"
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
    assert provider.requests.first[:system].start_with?(Master::Constitution.load.spine_text)
  end

  def test_ordinary_turns_receive_rules_without_operator_prompting
    provider = ScriptedProvider.new(say("status: REFUSED"), say("status: REFUSED"))
    session = agent(provider)
    session.run("Inspect the logs", scope: @dir)
    session.run("Improve the design", scope: @dir)
    provider.requests.each do |request|
      %w[RUBY_FIRST STRICT_SHELL STRUNK_WHITE CONSTITUTIONAL_PROPAGATION TRANSITIVE_ADHERENCE SEAMLESS_INTEGRATION MEASURED_REFINEMENT].each do |law|
        assert_includes request[:system], law
      end
      assert_includes request[:system], Master::Constitution.load.digest
    end
  end

  def test_ordinary_turn_can_retrieve_complete_law
    id = "PRESERVE_FIRST"
    provider = ScriptedProvider.new(act(call("law", { "id" => id })), say("status: REFUSED"))
    assert_equal "REFUSED", agent(provider).run("Consult the law", scope: @dir).status
    first = provider.requests.first
    assert first[:tools].any? { |tool| tool[:name] == "law" }
    assert_includes first[:system], "Use the law tool"
    result = provider.requests.last[:history].find { |entry| entry[:role] == :tool }
    assert_equal Master::Constitution.load.lookup_law(id), result[:result]
  end

  def test_indexed_context_preserves_spine_and_returns_complete_law
    constitution = Master::Constitution.load
    id = "PRESERVE_FIRST"
    expected = constitution.lookup_law(id)
    provider = ScriptedProvider.new(act(call("law", { "id" => id })), say("status: REFUSED"))
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger,
                                log: quiet_log, constitution: constitution, indexed_prompt: true)
    assert_equal "REFUSED", session.run("Consult the law", scope: @dir).status
    first = provider.requests.first
    assert first[:system].start_with?(constitution.spine_text)
    assert_includes first[:system], constitution.law_ids.join(", ")
    assert_operator first[:system].bytesize, :<, constitution.system_prompt(full: true).bytesize
    assert first[:tools].any? { |tool| tool[:name] == "law" }
    assert_equal expected, provider.requests.last[:history].find { |entry| entry[:role] == :tool }[:result]
    receipt = @ledger.receipts.find { |event| event.tool == "law" }
    assert_equal "law", receipt.tool
    assert_equal id, receipt.target
    assert receipt.ok
    assert_equal expected, receipt.output
    assert_equal Digest::SHA256.hexdigest(expected), receipt.after
    refute receipt.observation?
    assert_equal constitution.snapshot_digest, receipt.before
    assert_indexed_coverage(@ledger.receipts.last, constitution, id)
  end

  def assert_indexed_coverage(coverage, constitution, id)
    assert_equal "law_coverage", coverage.tool
    refute coverage.observation?
    assert_equal Digest::SHA256.hexdigest(coverage.output), coverage.after
    data = JSON.parse(coverage.output)
    assert_equal [id], data.fetch("retrieved_ids")
    assert_equal [id], data.fetch("returned_ids")
    assert_equal constitution.law_ids.sort, data.fetch("spine_ids")
    assert_equal constitution.reference_entries.keys.sort - [id], data.fetch("corpus_not_returned_ids")
    assert_equal "unproved", data.fetch("applicability")
    assert_equal "unproved", data.fetch("adherence")
  end

  def test_indexed_coverage_does_not_count_unsent_tool_results_or_previous_turn
    provider = ScriptedProvider.new(act(call("law", { "id" => "PRESERVE_FIRST" })),
                                    say("status: REFUSED"),
                                    act(call("law", { "id" => "NO_TRUNCATION" })))
    original = provider.method(:chat)
    provider.define_singleton_method(:chat) do |**request|
      raise Master::Provider::Error, "transport unavailable" if requests.size == 3

      original.call(**request)
    end
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log,
                                indexed_prompt: true, max_steps: 2)
    assert_equal "REFUSED", session.run("First", scope: "a.rb").status
    assert_equal "INCONCLUSIVE", session.run("Second", scope: "b.rb").status
    coverage = @ledger.receipts.select { |receipt| receipt.tool == "law_coverage" }
    assert_equal %w[a.rb b.rb], coverage.map(&:target)
    last = JSON.parse(coverage.last.output)
    assert_equal ["NO_TRUNCATION"], last.fetch("retrieved_ids")
    # The scripted provider has no explicit successful response after the lookup.
    assert_empty last.fetch("returned_ids")
  end

  def test_indexed_turn_records_review_seeds_without_exempting_other_laws
    provider = ScriptedProvider.new(act(call("law", { "id" => "PRESERVE_FIRST" })), say("status: REFUSED"))
    constitution = Master::Constitution.load
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log,
                                constitution: constitution, indexed_prompt: true)
    session.run("Inspect", scope: "a.rb", detector_laws: { "a.rb" => ["PRESERVE_FIRST"] })
    prompt = provider.requests.first.fetch(:history).first.fetch(:text)
    assert_includes prompt, "Positive law review hints by path"
    assert_includes prompt, "other laws remain in scope"
    coverage = JSON.parse(@ledger.receipts.last.output)
    seeds = coverage.fetch("review_seeds").fetch("a.rb")
    assert_includes seeds, "PRESERVE_FIRST"
    assert_includes seeds, "RUBY_IDIOMS"
    assert_equal (seeds & constitution.reference_entries.keys).sort - ["PRESERVE_FIRST"],
                 coverage.fetch("seed_corpus_not_returned_ids")
    assert_equal "unproved", coverage.fetch("applicability")
  end

  def test_indexed_lookup_rejects_unknown_id_and_path
    provider = ScriptedProvider.new(act(call("law", { "id" => "UNKNOWN_LAW" })),
                                    act(call("law", { "id" => "../a.rb" })), say("status: PASS"))
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log, indexed_prompt: true)
    assert_equal "INCONCLUSIVE", session.run("Consult the law", scope: @dir).status
    assert_equal 2, @ledger.receipts.count { |receipt| receipt.tool == "law" && !receipt.ok }
    assert_empty @ledger.writes
  end

  def test_provider_failure_leaves_a_failed_receipt
    provider = ScriptedProvider.new
    provider.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "transport unavailable" }
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_equal "transport unavailable", result.reason
    assert_equal "provider_error", @ledger.receipts.last.tool
    refute @ledger.receipts.last.ok
  end

  def test_unexpected_provider_failure_preserves_local_trace_without_response_body
    provider = ScriptedProvider.new
    provider.define_singleton_method(:chat) { |**| raise RuntimeError, "private provider body" }
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/internal provider error \(RuntimeError\)/, result.reason)
    receipt = @ledger.receipts.last
    assert_equal "provider_error", receipt.tool
    refute receipt.ok
    assert_match(/RuntimeError\n.*test_agent.rb/, receipt.output)
    refute_includes receipt.output, "private provider body"
  end

  def test_tool_failure_is_not_disguised_as_provider_failure
    @tools.define_singleton_method(:call) { |*| raise IOError, "journal unavailable" }
    provider = ScriptedProvider.new(act(call("read", { "path" => "a.rb" })))
    error = assert_raises(IOError) { agent(provider).run("fix", scope: @dir) }
    assert_equal "journal unavailable", error.message
    refute @ledger.receipts.any? { |receipt| receipt.tool == "provider_error" }
  end

  def test_repeated_failed_action_stops_before_turn_limit
    failed = ->(id) { act(call("read", { "path" => "missing.rb" }, id: id)) }
    provider = ScriptedProvider.new(failed.call("one"), failed.call("two"), failed.call("three"), say("status: PASS"))
    result = agent(provider).run("read", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "repeated unsuccessful read"
    assert_equal 3, provider.requests.size
    assert_equal 3, @ledger.receipts.count { |receipt| receipt.tool == "read" && !receipt.ok }
    assert_equal "agent_stop", @ledger.receipts.last.tool
    assert_match(/\A[0-9a-f]{64}\z/, @ledger.receipts.last.before)
  end

  def test_repeated_refused_browse_stops_before_turn_limit
    refused = ->(id) { act(call("browse", { "url" => "https://example.org/page" }, id: id)) }
    provider = ScriptedProvider.new(refused.call("one"), refused.call("two"), refused.call("three"), say("status: PASS"))
    result = agent(provider).run("browse evidence", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "repeated unsuccessful browse"
    assert_equal 3, @ledger.receipts.count { |receipt| receipt.tool == "browse" && !receipt.ok }
    assert_equal "agent_stop", @ledger.receipts.last.tool
  end

  def test_repeated_successful_read_stops_without_waiting_for_turn_limit
    repeated = ->(id) { act(call("read", { "path" => "a.rb" }, id: id)) }
    provider = ScriptedProvider.new(repeated.call("one"), repeated.call("two"), repeated.call("three"), say("status: PASS"))
    result = agent(provider).run("read", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "repeated identical successful observations"
    assert_equal 3, provider.requests.size
    assert_equal "agent_stop", @ledger.receipts.last.tool
  end

  def test_exact_repeated_observations_reuse_full_payload_without_losing_receipts
    content = "# " + ("complete observation " * 100) + "\n"
    File.write(File.join(@dir, "a.rb"), content)
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" }, id: "first")),
      act(call("read", { "path" => "a.rb" }, id: "second")),
      say("status: REFUSED")
    )
    assert_equal "REFUSED", agent(provider).run("review", scope: @dir).status
    results = provider.requests.last.fetch(:history).select { |message| message[:role] == :tool }.map { |message| message.fetch(:result) }
    assert_includes results.first, content
    assert_includes results.last, "Full result is in earlier tool response first"
    assert_operator results.last.bytesize, :<, results.first.bytesize
    assert_equal 2, @ledger.receipts.count { |receipt| receipt.tool == "read" && receipt.ok }
    reuse = JSON.parse(@ledger.receipts.last.output)
    assert_equal 1, reuse.fetch("identical_observations")
    assert_equal results.first.bytesize - results.last.bytesize, reuse.fetch("duplicate_bytes_avoided")
  end

  def test_repeated_verification_receipts_reference_the_first_full_copy
    output = "failure\n" * 200
    event = @ledger.record(tool: "run", target: ".: rake test", ok: false, exit: 1,
                           verification: "test_suite", output: output)
    provider = ScriptedProvider.new(
      act(call("verification_receipt", { "id" => event.id }, id: "first")),
      act(call("verification_receipt", { "id" => event.id }, id: "second")),
      say("status: REFUSED")
    )
    result = @tools.with_write_scope(["ok.txt"], diagnostic_receipts: [event.id]) do
      agent(provider).run("diagnose", scope: @dir)
    end
    assert_equal "REFUSED", result.status
    results = provider.requests.last.fetch(:history).select { |message| message[:role] == :tool }.map { |message| message.fetch(:result) }
    assert_includes results.first, "test_suite"
    assert_includes results.last, "Full result is in earlier tool response first"
    assert_operator results.last.bytesize, :<, results.first.bytesize
    assert_equal 2, @ledger.receipts.count { |receipt| receipt.tool == "verification_receipt" && receipt.ok }
    reuse = JSON.parse(@ledger.receipts.last.output)
    assert_equal 1, reuse.fetch("identical_observations")
    assert_equal results.first.bytesize - results.last.bytesize, reuse.fetch("duplicate_bytes_avoided")
  end

  def test_repeated_law_lookups_keep_one_full_statement_and_reference_the_rest
    provider = ScriptedProvider.new(
      act(call("law", { "id" => "PRESERVE_FIRST" }, id: "one")),
      act(call("law", { "id" => "PRESERVE_FIRST" }, id: "two")),
      say("status: REFUSED")
    )
    assert_equal "REFUSED", agent(provider).run("recite", scope: @dir).status
    results = provider.requests.last.fetch(:history).select { |message| message[:role] == :tool }.map { |message| message.fetch(:result) }
    assert_includes results.first, "PRESERVE_FIRST"
    assert_includes results.last, "Full result is in earlier tool response one"
    assert_equal 2, @ledger.receipts.count { |receipt| receipt.tool == "law" && receipt.ok }
  end

  def test_reuse_set_is_the_registry_observation_class
    assert_equal Master::Agent::PARALLEL_TOOLS, Master::Agent::REUSABLE_TOOLS
    assert_includes Master::Agent::REUSABLE_TOOLS, "manual"
    assert_includes Master::Agent::REUSABLE_TOOLS, "verification_receipt"
    refute_includes Master::Agent::REUSABLE_TOOLS, "write"
    refute_includes Master::Agent::REUSABLE_TOOLS, "run"
  end

  def test_new_read_bytes_reset_observation_stall
    provider = ScriptedProvider.new
    count = 0
    provider.define_singleton_method(:chat) do |**_request|
      count += 1
      if count == 3
        File.write(File.join(root, "a.rb"), "x = 2\n")
      end
      count <= 3 ? { text: "", calls: [{ id: count.to_s, name: "read", args: { "path" => "a.rb" } }] } :
        { text: "status: REFUSED", calls: [] }
    end
    root = @dir
    provider.define_singleton_method(:root) { root }
    result = agent(provider).run("read", scope: @dir)
    assert_equal "REFUSED", result.status
    assert_equal 4, count
    refute @ledger.receipts.any? { |r| r.tool == "agent_stop" }
  end

  def test_failure_fingerprint_ignores_argument_order_and_call_id
    session = agent(ScriptedProvider.new)
    a = call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" }, id: "one")
    b = call("edit", { "new" => "2", "old" => "1", "path" => "a.rb" }, id: "two")
    assert_equal session.send(:action_fingerprint, a), session.send(:action_fingerprint, b)
    refute_equal session.send(:action_fingerprint, a), session.send(:action_fingerprint, call("read", { "path" => "a.rb" }))
  end

  def test_real_write_resets_failure_counter
    failed = -> { act(call("read", { "path" => "missing.rb" })) }
    provider = ScriptedProvider.new(failed.call, failed.call,
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      failed.call, failed.call, say("status: REFUSED"))
    result = agent(provider).run("repair", scope: @dir)
    assert_equal "REFUSED", result.status
    assert_equal 6, provider.requests.size
    refute @ledger.receipts.any? { |receipt| receipt.tool == "agent_stop" }
  end

  def test_failure_budget_is_turn_local
    failed = -> { act(call("read", { "path" => "missing.rb" })) }
    provider = ScriptedProvider.new(failed.call, failed.call, say("status: REFUSED"),
                                    failed.call, failed.call, say("status: REFUSED"))
    session = agent(provider)
    2.times { assert_equal "REFUSED", session.run("read", scope: @dir).status }
    refute @ledger.receipts.any? { |receipt| receipt.tool == "agent_stop" }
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
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      say("Changed a.rb.\n\nstatus: PASS"),
      say("integration: a.rb owns the value; no extra layer.\n\nChanged a.rb.\n\nstatus: PASS")
    )
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/no passing check/, result.reason)
  end

  def test_change_then_passing_check_is_pass
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("Changed a.rb; ruby -c reports Syntax OK.\n\nstatus: PASS"),
      say("integration: a.rb owns the value; no extra layer.\n\nChanged a.rb; ruby -c reports Syntax OK.\n\nstatus: PASS")
    )
    result = agent(provider).run("fix", scope: @dir)
    assert_equal "PASS", result.status, result.reason
    assert_empty @ledger.unreviewed_changes
    assert_includes result.reason, "not independent proof"
    assert_includes result.reason, "syntax only, behavior unverified"
    receipt = @ledger.verification
    assert_equal "syntax", receipt.verification
    assert_equal "a.rb", receipt.subject
    assert_equal Digest::SHA256.file(File.join(@dir, "a.rb")).hexdigest, receipt.after
  end

  def test_batched_observations_preserve_all_receipts
    File.write(File.join(@dir, "b.rb"), "y = 1\n")
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" }, id: "original"), call("read", { "path" => "b.rb" }, id: "neighbor")),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" }, id: "final"), call("run", { "command" => "ruby -c a.rb" }, id: "syntax")),
      say("integration: a.rb owns the value; no extra layer.\n\nstatus: PASS"),
      say("integration: a.rb owns the value; no extra layer.\n\nstatus: PASS")
    )
    result = agent(provider).run("Change the value", scope: @dir)
    assert_equal "PASS", result.status, result.reason
    assert_equal 5, provider.requests.size
    assert_equal %w[original neighbor final syntax].sort,
                 provider.requests.last[:history].select { |m| m[:role] == :tool }.map { |m| m[:id] }.reject { |id| id.start_with?("c") }.sort
    assert_nil @ledger.integration_gap
    assert @ledger.verification.passed_run?
  end

  def test_parallel_observation_run_keeps_order_and_leaves_mutations_on_the_coordinator
    File.write(File.join(@dir, "b.rb"), "y = 2\n")
    inner = @tools
    events = Queue.new
    tools = Object.new
    tools.define_singleton_method(:call) do |name, args|
      events << [name, Thread.current.object_id]
      sleep 0.05 if name == "read"
      inner.call(name, args)
    end
    coordinator = Thread.current.object_id
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" }, id: "first"), call("read", { "path" => "b.rb" }, id: "second"),
          call("run", { "command" => "ls" }, id: "external")),
      say("status: PASS")
    )
    session = Master::Agent.new(provider: provider, tools: tools, ledger: @ledger, log: quiet_log)
    assert_equal "PASS", session.run("observe", scope: @dir).status
    tool_events = provider.requests.last[:history].select { |m| m[:role] == :tool }
    assert_equal %w[first second external], tool_events.map { |m| m[:id] }, "history keeps proposal order"
    seen = 3.times.map { events.pop }
    assert_equal %w[read read run], seen.map(&:first)
    tids = seen.to_h { |name, tid| [name, tid] }
    refute_equal tids["read"], coordinator, "observation calls run on bounded workers"
    assert_operator tids.values.uniq.size, :>=, 2, "the two reads do not share one worker"
    assert_equal coordinator, tids["run"], "external calls never leave the coordinator"
  end

  def test_failing_read_inside_parallel_run_is_recorded_and_the_batch_continues
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "missing.rb" }, id: "gone"), call("read", { "path" => "a.rb" }, id: "here")),
      say("status: PASS")
    )
    assert_equal "PASS", agent(provider).run("observe", scope: @dir).status
    events = provider.requests.last[:history].select { |m| m[:role] == :tool }
    assert_equal %w[gone here], events.map { |m| m[:id] }
    assert events.first.fetch(:result).start_with?("error:")
    assert events.last.fetch(:result).include?("x = 1")
    # Journal order is completion order once workers run concurrently; the
    # multiset of outcomes is what the contract fixes.
    reads = @ledger.receipts.select { |r| r.tool == "read" }
    assert_equal 1, reads.count(&:ok)
    assert_equal 1, reads.count { |r| !r.ok }
  end

  def test_read_only_refusal_applies_inside_a_parallel_run
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" }, id: "allowed"),
          call("verification_receipt", { "id" => "r9" }, id: "refused")),
      say("status: PASS")
    )
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log,
                                read_only: true, file_tools: %w[read])
    assert_equal "PASS", session.run("observe", scope: @dir).status
    events = provider.requests.last[:history].select { |m| m[:role] == :tool }
    assert_equal %w[allowed refused], events.map { |m| m[:id] }, "history keeps proposal order across the worker run"
    assert events.last.fetch(:result).start_with?("error: tools disabled")
    refusal = @ledger.receipts.find { |r| r.tool == "verification_receipt" }
    refute refusal.ok, "the worker applies the same read-only gate the coordinator would"
  end

  def test_ordinary_patch_requires_contextual_review
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("Changed.\n\nstatus: PASS"),
      say("Changed.\n\nstatus: PASS")
    )
    result = agent(provider).run("Change the value", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/contextual review missing/, result.reason)
    assert_includes provider.requests.last[:history].last[:text], "Observed writes"
    assert_includes provider.requests.last[:history].last[:text], "lines 1 -> 1"
  end

  def test_complete_contextual_review_still_requires_refinement
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("integration: a.rb owns the value; no extra layer.\n\nSyntax passes.\n\nstatus: PASS"),
      say("No supported improvement; syntax remains verified.\n\nstatus: PASS")
    )
    result = agent(provider).run("Change the value", scope: @dir)
    assert_equal "PASS", result.status, result.reason
    assert_equal 6, provider.requests.size
    assert_includes provider.requests.last[:history].last[:text], "MEASURED_REFINEMENT"
    assert_nil @ledger.integration_gap
  end

  def test_refinement_write_reopens_review_and_verification
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("integration: a.rb owns the value.\n\nstatus: PASS"),
      act(call("edit", { "path" => "a.rb", "old" => "2", "new" => "3" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("integration: a.rb owns the revised value.\n\nstatus: PASS"),
      say("No supported improvement; unchanged final review.\n\nstatus: PASS")
    )
    result = agent(provider).run("Change the value", scope: @dir)
    assert_equal "PASS", result.status, result.reason
    assert_equal 2, provider.requests.last[:history].count { |m| m[:role] == :user && m[:text].include?("MEASURED_REFINEMENT") }
    assert_equal Digest::SHA256.file(File.join(@dir, "a.rb")).hexdigest, @ledger.verification.after
  end

  def test_refinement_stops_repeated_source_state
    replies = [act(call("read", { "path" => "a.rb" }))]
    %w[2 3 2].zip(%w[1 2 3]).each do |new_value, old_value|
      replies += [
        act(call("edit", { "path" => "a.rb", "old" => old_value, "new" => new_value })),
        act(call("read", { "path" => "a.rb" })),
        act(call("run", { "command" => "ruby -c a.rb" })),
        say("integration: a.rb owns the revised value.\n\nstatus: PASS")
      ]
    end
    result = agent(ScriptedProvider.new(*replies)).run("Change the value", scope: @dir)
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "repeated source state"
  end

  def test_fix_owns_its_outer_refinement_loop
    provider = ScriptedProvider.new(
      act(call("read", { "path" => "a.rb" })),
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("read", { "path" => "a.rb" })),
      act(call("run", { "command" => "ruby -c a.rb" })),
      say("integration: a.rb owns the value.\n\nstatus: PASS")
    )
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log)
    assert_equal "PASS", session.run("Repair pass", scope: @dir, refine: false).status
    assert_equal 5, provider.requests.size
  end

  def test_exit_zero_listing_does_not_verify_a_write
    provider = ScriptedProvider.new(
      act(call("edit", { "path" => "a.rb", "old" => "1", "new" => "2" })),
      act(call("run", { "command" => "ls" })),
      say("Changed and listed.\n\nstatus: PASS"),
      say("integration: a.rb owns the value; no extra layer.\n\nChanged and listed.\n\nstatus: PASS")
    )
    assert_equal "INCONCLUSIVE", agent(provider).run("fix", scope: @dir).status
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

  def test_ordinary_turn_has_council_available
    provider = ScriptedProvider.new(say("status: REFUSED"))
    agent(provider).run("Review architecture", scope: @dir)
    assert provider.requests.first[:tools].any? { |tool| tool[:name] == "council" }
  end

  def test_council_parses_fenced_json_without_admitting_extra_text
    value = { "candidate" => ["subtraction", "reuse"] }
    fence = "\x60" * 3
    body = "#{fence}json\n#{JSON.generate(value)}\n#{fence}"
    assert_equal value, Master::Council.parse_json(body)
    assert_equal value, Master::Council.parse_json(JSON.generate(value))
    assert_raises(JSON::ParserError) { Master::Council.parse_json("commentary\n#{body}") }
    assert_raises(JSON::ParserError) { Master::Council.parse_json("#{body}\ncommentary") }
  end

  def test_council_uses_isolated_read_only_histories_and_two_rounds
    proposals = 3.times.map { |i| say(JSON.generate(4.times.map { |j| "role #{i} proposal #{j}" })) }
    critiques = 3.times.map { |i| say(council_critique(i)) }
    ballots = council_ballots.flat_map { |reply| [reply, reply, reply] }
    provider = ScriptedProvider.new(
      act(call("council", { "task" => "Improve the interface" })),
      *proposals, *critiques, *ballots, say("Review only.\n\nstatus: INCONCLUSIVE")
    )
    output = StringIO.new
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log,
                                full_prompt: true, council_io: output)
    assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    receipt = @ledger.receipts.find { |r| r.tool == "council" }
    assert receipt.ok
    assert_council_receipt(JSON.parse(receipt.output), provider)
    stages = @ledger.receipts.select { |r| r.tool == "council_stage" }
    assert_equal ["proposals requested", "proposals", "peer critiques"], stages.map { |r| JSON.parse(r.output).fetch("stage") }
    assert stages.none?(&:ok)
    assert_equal stages.first.id, JSON.parse(receipt.output).fetch("review_run")
    assert_equal stages.first.id, JSON.parse(stages.last.output).fetch("review_run")
    assert_live_council(output, stages, receipt, %w[review_run specialists critiques qualified ranking selection acceptance])
  end

  def assert_live_council(output, stages, receipt, fields)
    expected = stages.map { |stage| JSON.parse(stage.output).merge("receipt" => stage.id) }
    expected << JSON.parse(receipt.output).slice(*fields).merge("receipt" => receipt.id)
    actual = output.string.lines.map do |line|
      assert line.start_with?("council0: ")
      JSON.parse(line.delete_prefix("council0: "))
    end
    assert_equal expected, actual
  end

  # The ranking reads only recorded ballots; these two tie on every
  # component, so the selection records the tie instead of a winner.
  def assert_council_ranking(result)
    assert_equal %w[c1 c13], result.fetch("ranking").map { |row| row.fetch("id") }
    assert_equal({ "id" => "c1", "evidence" => 0, "correctness" => 3, "compliance" => 0 }, result.fetch("ranking").first)
    assert_equal({ "selected" => nil, "tied" => %w[c1 c13], "reason" => "tied on every recorded component; no winner invented" },
                 result.fetch("selection"))
  end

  def assert_council_receipt(result, provider)
    assert_equal 1, result.fetch("distinct_models")
    refute result.fetch("quorum")
    assert provider.requests.any? { |request| request[:history].any? { |entry| entry[:text].to_s.include?(Master::Council::SUBTRACTIVE_REVIEW) } }
    assert_equal 12, result.fetch("proposals").values.flatten.size
    assert_equal 2, result.fetch("critiques").size
    alternatives = result.fetch("critique_proposals")
    assert_equal 72, alternatives.values.flat_map(&:values).flatten.size
    assert_equal 72, result.fetch("followup_candidates").size
    assert_equal "c1", result.fetch("followup_candidates").fetch("c13").fetch("parent")
    assert_includes provider.requests[7][:history].first[:text], "Alternative 1:1:0"
    assert_equal %w[c5 c6 c7 c8 c9 c10 c11 c12].sort,
                 result.fetch("critiques").first.fetch(Master::Agent::SPECIALISTS.first).keys.sort
    assert_equal %w[c1 c13], result.fetch("qualified")
    assert_council_ranking(result)
    assert result.fetch("critiques").last.values.all? { |votes| votes.size == 84 }
    assert_equal 12, result.fetch("candidates").size
    assert_equal 18, provider.requests[1, 18].count { |r| r[:tools].empty? && r[:history].size == 1 }
    assert_includes provider.requests[7][:history].first[:text], "Critique 1"
    provider.requests[1, 18].each do |request|
      assert_includes request[:system], "TRANSITIVE_ADHERENCE"
      assert_includes request[:system], "elaborations:"
      assert_includes request[:system], "Return only the requested JSON."
      refute_includes request[:system], Master::Constitution::RUNTIME_NOTE
    end
  end

  def test_incomplete_council_retains_validated_proposals_and_peer_critiques
    task = "Improve the interface"
    proposals = 3.times.map { |i| say(JSON.generate(4.times.map { |j| "role #{i} proposal #{j}" })) }
    critiques = 3.times.map { |i| say(council_critique(i)) }
    provider = ScriptedProvider.new(act(call("council", { "task" => task })), *proposals, *critiques,
      say("invalid ballot"), say(council_ballot(0)), say(council_ballot(0)), say("status: INCONCLUSIVE"))
    output = StringIO.new
    session = Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log, council_io: output)
    session.run("review", scope: @dir)
    receipt = @ledger.receipts.find { |r| r.tool == "council" }
    refute receipt.ok
    data = JSON.parse(receipt.output)
    assert_equal "INCONCLUSIVE", data.fetch("status")
    assert_equal Digest::SHA256.hexdigest(task), data.fetch("task_sha256")
    assert_equal 12, data.fetch("candidates").size
    assert_equal 1, data.fetch("critiques").size
    refute data.key?("qualified")
    refute_includes receipt.output, "invalid ballot"
    stages = @ledger.receipts.select { |r| r.tool == "council_stage" }
    assert_live_council(output, stages, receipt, %w[review_run status reason acceptance])
  end

  def test_identical_council_task_reuses_complete_deliberation
    task = "Improve the interface"
    proposals = 3.times.map { |i| say(JSON.generate(4.times.map { |j| "role #{i} proposal #{j}" })) }
    critiques = 3.times.map { |i| say(council_critique(i)) }
    ballots = council_ballots.flat_map { |reply| [reply, reply, reply] }
    provider = ScriptedProvider.new(
      act(call("council", { "task" => task })),
      *proposals, *critiques, *ballots,
      act(call("council", { "task" => task })),
      say("status: INCONCLUSIVE")
    )
    agent(provider).run("review", scope: @dir)
    assert_equal 21, provider.requests.size
    assert_equal 1, @ledger.receipts.count { |r| r.tool == "council" && r.ok }
    results = provider.requests.last[:history].select { |entry| entry[:role] == :tool }
    assert_equal 2, results.size
    assert_equal results.first[:result], results.last[:result]
  end

  def test_council_dispatches_to_distinct_configured_models
    lead = ScriptedProvider.new(act(call("council", { "task" => "Review" })), say("status: INCONCLUSIVE"))
    specialists = Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      model = ScriptedProvider.new(say(JSON.generate(4.times.map { |j| "proposal #{i}:#{j}" })),
                                   say(council_critique(i)), *council_ballots)
      model.define_singleton_method(:label) { "local:#{i}" }
      [role, model]
    end
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log,
                                full_prompt: true, council: specialists)
    stdout, stderr = capture_io { session.run("review", scope: @dir) }
    refute_includes stdout, "council0:"
    refute_includes stderr, "council0:"
    receipt = @ledger.receipts.find { |r| r.tool == "council" }
    assert receipt.ok
    assert_equal 3, JSON.parse(receipt.output).fetch("distinct_models")
    assert JSON.parse(receipt.output).fetch("quorum")
    assert_equal 2, lead.requests.size
    specialists.each_value do |model|
      assert_equal 6, model.requests.size
      assert model.requests.all? { |request| request[:tools].empty? && request[:history].size == 1 }
      assert_includes model.requests.last[:history].first[:text], "Critique 0"
    end
  end

  def test_parallel_council_records_failures_on_coordinator_after_workers_finish
    previous = ENV["MASTER_COUNCIL_PARALLEL"]
    ENV["MASTER_COUNCIL_PARALLEL"] = "1"
    lead = ScriptedProvider.new(act(call("council", { "task" => "Review" })), say("status: INCONCLUSIVE"))
    entered = Queue.new
    specialists = parallel_specialists(entered)
    coordinator = Thread.current
    recorder = @ledger.method(:record)
    @ledger.stub(:record, lambda do |**fields|
      assert_same coordinator, Thread.current
      recorder.call(**fields)
    end) do
      session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log, council: specialists)
      assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    end
    assert_equal 3, entered.size
    assert_equal 3, 3.times.map { entered.pop }.uniq.size
    errors = @ledger.receipts.select { |r| r.tool == "provider_error" }
    assert_equal %w[local:0 local:1 local:2], errors.map(&:target)
    assert_equal ["unavailable 0", "unavailable 1", "unavailable 2"], errors.map(&:output)
    refute @ledger.receipts.find { |r| r.tool == "council" }.ok
  ensure
    ENV["MASTER_COUNCIL_PARALLEL"] = previous
  end

  def sleeping_specialists(seconds)
    Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      model = ScriptedProvider.new
      model.define_singleton_method(:label) { "local:#{i}" }
      model.define_singleton_method(:chat) do |**_request|
        sleep seconds
        { text: "late answer", calls: [] }
      end
      [role, model]
    end
  end

  def test_an_interrupted_batch_records_the_calls_it_never_reached
    File.write(File.join(@dir, "a.rb"), "x = 1\n")
    File.write(File.join(@dir, "b.rb"), "y = 2\n")
    lead = ScriptedProvider.new(act(call("read", { "path" => "a.rb" }), call("read", { "path" => "b.rb" })),
                                say("status: INCONCLUSIVE"))
    original = @tools.method(:call)
    reads = 0
    @tools.define_singleton_method(:call) do |name, args|
      reads += 1
      raise Interrupt if reads == 2

      original.call(name, args)
    end
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log)

    assert_raises(Interrupt) { session.run("review", scope: @dir) }

    batch = @ledger.receipts.find { |receipt| receipt.tool == "agent_batch" }
    refute_nil batch
    refute batch.ok
    evidence = JSON.parse(batch.output)
    assert_equal %w[read read], evidence.fetch("proposed")
    assert_equal %w[read], evidence.fetch("completed")
    assert_equal "INCONCLUSIVE", evidence.fetch("status")
    assert_match(/Interrupt/, evidence.fetch("reason"))
  end

  def test_parallel_council_deadline_cuts_a_hung_seat_and_names_it
    previous = ENV["MASTER_COUNCIL_PARALLEL"]
    previous_deadline = ENV["MASTER_COUNCIL_DEADLINE"]
    ENV["MASTER_COUNCIL_PARALLEL"] = "1"
    ENV["MASTER_COUNCIL_DEADLINE"] = "0.05"
    lead = ScriptedProvider.new(act(call("council", { "task" => "Review" })), say("status: INCONCLUSIVE"))
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log,
                                council: sleeping_specialists(0.5))
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.4,
                   "the deadline must cut each seat instead of waiting out the sleep"
    errors = @ledger.receipts.select { |r| r.tool == "provider_error" }
    assert_equal %w[local:0 local:1 local:2], errors.map(&:target)
    assert errors.map(&:output).all? { |message| message.include?("RosterDeadline") },
           "a hung seat is a named timeout failure, not a silent absence"
  ensure
    ENV["MASTER_COUNCIL_PARALLEL"] = previous
    ENV["MASTER_COUNCIL_DEADLINE"] = previous_deadline
  end

  def test_serial_council_deadline_cuts_a_hung_seat
    previous = ENV["MASTER_COUNCIL_PARALLEL"]
    previous_deadline = ENV["MASTER_COUNCIL_DEADLINE"]
    ENV["MASTER_COUNCIL_PARALLEL"] = "0"
    ENV["MASTER_COUNCIL_DEADLINE"] = "0.05"
    lead = ScriptedProvider.new(act(call("council", { "task" => "Review" })), say("status: INCONCLUSIVE"))
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log,
                                council: sleeping_specialists(0.5))
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.4
    errors = @ledger.receipts.select { |r| r.tool == "provider_error" }
    assert_equal ["local:0"], errors.map(&:target)
    assert_includes errors.first.output, "RosterDeadline"
  ensure
    ENV["MASTER_COUNCIL_PARALLEL"] = previous
    ENV["MASTER_COUNCIL_DEADLINE"] = previous_deadline
  end

  def deliberating_specialists(seconds)
    Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      model = ScriptedProvider.new(say(JSON.generate(4.times.map { |j| "proposal #{i}:#{j}" })),
                                   say(council_critique(i)), *council_ballots)
      model.define_singleton_method(:label) { "local:#{i}" }
      model.define_singleton_method(:chat) do |**request|
        sleep seconds
        super(**request)
      end
      [role, model]
    end
  end

  def test_parallel_council_shares_deadline_across_rounds
    previous = ENV["MASTER_COUNCIL_PARALLEL"]
    previous_deadline = ENV["MASTER_COUNCIL_DEADLINE"]
    ENV["MASTER_COUNCIL_PARALLEL"] = "1"
    ENV["MASTER_COUNCIL_DEADLINE"] = "0.3"
    lead = ScriptedProvider.new(act(call("council", { "task" => "Review" })), say("status: INCONCLUSIVE"))
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log,
                                council: deliberating_specialists(0.18))
    assert_equal "INCONCLUSIVE", session.run("review", scope: @dir).status
    receipt = @ledger.receipts.find { |r| r.tool == "council" }
    refute receipt.ok
    data = JSON.parse(receipt.output)
    assert_equal 12, data.fetch("candidates").size
    refute data.key?("qualified")
    assert_equal %w[local:0 local:1 local:2], @ledger.receipts.select { |r| r.tool == "provider_error" }.map(&:target)
  ensure
    ENV["MASTER_COUNCIL_PARALLEL"] = previous
    ENV["MASTER_COUNCIL_DEADLINE"] = previous_deadline
  end

  def parallel_specialists(entered)
    Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      model = ScriptedProvider.new
      model.define_singleton_method(:label) { "local:#{i}" }
      model.define_singleton_method(:chat) do |**_request|
        entered << Thread.current
        raise Master::Provider::Error, "unavailable #{i}"
      end
      [role, model]
    end
  end

  def test_synthesis_is_reviewed_against_its_original_council
    task = "Review"
    proposal = JSON.generate(parents: %w[c1 c5], proposal: "Combine the shared boundary with direct correction",
                             acceptance: { criterion: "the owner suite passes with the combined repair", check: "test_run" })
    bare = JSON.generate(parents: %w[c1 c5], proposal: "A synthesis without an acceptance criterion")
    lead = ScriptedProvider.new(act(call("council", { "task" => task })),
      act(call("council", { "task" => task, "synthesis" => bare })),
      act(call("council", { "task" => task, "synthesis" => proposal })),
      act(call("council", { "task" => task, "synthesis" => proposal })), say("status: INCONCLUSIVE"),
      act(call("council", { "task" => task, "synthesis" => proposal })), say("status: INCONCLUSIVE"))
    specialists = Master::Agent::SPECIALISTS.each_with_index.to_h do |role, i|
      synthesis_vote = JSON.generate(synthesis: { decision: i == 2 ? "REJECT" : "KEEP", reason: "Specific tradeoff" })
      model = ScriptedProvider.new(say(JSON.generate(4.times.map { |j| "proposal #{i}:#{j}" })),
                                   say(council_critique(i)), *council_ballots, say(synthesis_vote))
      [role, model]
    end
    session = Master::Agent.new(provider: lead, tools: @tools, ledger: @ledger, log: quiet_log, council: specialists)
    session.run(task, scope: @dir)
    refute @ledger.receipts.select { |r| r.tool == "council" }.last.ok # Bare synthesis was refused.
    assert_synthesis_review(specialists)
    refute @ledger.receipts.last.ok # Repeated synthesis was refused.
    session.run(task, scope: @dir)
    refute @ledger.receipts.last.ok
    assert specialists.values.all? { |model| model.requests.size == 7 }
  end

  # A withheld qualification states the ballots behind it, and the stated
  # acceptance criterion stays an INCONCLUSIVE verification debt.
  def assert_withheld_synthesis_record(result)
    assert_equal({ "selected" => nil,
                   "reason" => "KEEP: Specific tradeoff; KEEP: Specific tradeoff; REJECT: Specific tradeoff" },
                 result.fetch("selection"))
    verification = result.fetch("verification")
    assert_equal "INCONCLUSIVE", verification.fetch("status")
    assert_equal "test_run", verification.fetch("check")
    assert_includes verification.fetch("reason"), "not observed evidence"
  end

  def assert_synthesis_review(specialists)
    council_receipts = @ledger.receipts.select { |receipt| receipt.tool == "council" }
    first = council_receipts.find { |receipt| receipt.ok } # the completed deliberation
    second = council_receipts.find { |receipt| JSON.parse(receipt.output).key?("basis") }
    result = JSON.parse(second.output)
    assert_equal first.id, result.fetch("basis")
    assert_equal %w[c1 c5], result.dig("synthesis", "parents")
    assert_empty result.fetch("qualified")
    assert_equal %w[KEEP KEEP REJECT], result.fetch("votes").values.map { |vote| vote.fetch("decision") }
    assert_withheld_synthesis_record(result)
    specialists.each_value do |model|
      assert_equal 7, model.requests.size
      assert_includes model.requests.last[:history].first[:text], "prior objections"
      assert_empty model.requests.last[:tools]
    end
  end

  def test_external_council_requires_explicit_review_gate
    env = {
      "MASTER_ALLOW_EXTERNAL_REVIEW" => "1",
      "MASTER_COUNCIL_MODELS" => "gemini:one,gemini:two,gemini:three",
      "GEMINI_API_KEY" => "fixture",
    }
    assert_equal %w[gemini:one gemini:two gemini:three],
                 Master::Provider.council_from_env(env).values.map(&:label)

    assert_raises(Master::Provider::Error) do
      Master::Provider.council_from_env(env.reject { |key, _| key == "MASTER_ALLOW_EXTERNAL_REVIEW" })
    end
  end

  def test_council_configuration_requires_distinct_local_models
    assert_nil Master::Provider.council_from_env({})
    env = { "MASTER_COUNCIL_MODELS" => "ollama:first,ollama:second,ollama:third" }
    inventory = %w[first second third].map { |name| { "name" => "#{name}:latest" } }
    Master::Provider.stub(:ollama_models, inventory) do
      assert_equal %w[ollama:first ollama:second ollama:third],
                   Master::Provider.council_from_env(env).values.map(&:label)
    end
    %w[ollama:first,ollama:first,ollama:third ollama:first,ollama:first:latest,ollama:third ollama:first:cloud,ollama:second,ollama:third openai:gpt,ollama:second,ollama:third].each do |specs|
      assert_raises(Master::Provider::Error) do
        Master::Provider.council_from_env("MASTER_COUNCIL_MODELS" => specs)
      end
    end
  end
end
