# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/model_probe"

class TestModelProbe < Minitest::Test
  class Fixture
    attr_reader :label, :requests

    def initialize(label, local: true, correct: true, ignore_result: false, fixed_order: false, missing_id: false)
      @label, @local, @correct, @requests = label, local, correct, []
      @ignore_result, @fixed_order, @missing_id = ignore_result, fixed_order, missing_id
    end

    def local_repair?(_) = @local

    def repository_access?(_) = @local

    def chat(system:, history:, tools:)
      @requests << { system: system, history: history, tools: tools }
      request = history.fetch(0)
      if tools.any?
        if history.last.fetch(:role) == :tool
          return { text: @ignore_result ? "ignored" : history.last.fetch(:result), calls: [] }
        end
        nonce = request.fetch(:text)[/nonce ([a-f0-9]+)\./, 1]
        return { text: "", calls: [{ id: @missing_id ? nil : "probe-1", name: "probe_echo",
                                    args: { "nonce" => @correct ? nonce : "wrong" } }] }
      end
      colors = request.fetch(:image_pngs).map { |image| decode_color(image) }
      @first_order ||= colors
      colors = @first_order if @fixed_order
      { text: JSON.generate(@correct ? colors : colors.reverse), calls: [] }
    end

    def decode_color(encoded)
      png = Base64.strict_decode64(encoded)
      raise "invalid fixture PNG" unless png.start_with?("\x89PNG\r\n\x1a\n".b)

      length = png.byteslice(33, 4).unpack1("N")
      raise "missing IDAT" unless png.byteslice(37, 4) == "IDAT"

      rgb = Zlib.inflate(png.byteslice(41, length)).byteslice(1, 3).bytes
      Master::ModelProbe::COLORS.key(rgb)
    end
  end

  def setup
    @io = StringIO.new
    @lead = Fixture.new("fixture:lead")
    @reviewers = 3.times.map { |i| Fixture.new("fixture:#{i}") }
    @state = Dir.mktmpdir
  end

  def teardown = FileUtils.rm_r(@state)

  def probe(reviewers: @reviewers, lead: @lead, env: {})
    Master::ModelProbe.new(env: env, io: @io, lead: lead,
      reviewers: reviewers, vision: reviewers.first).run
  end

  def test_automatic_vision_skips_failed_and_nonlocal_models
    wrong = Fixture.new("fixture:wrong", correct: false)
    remote = Fixture.new("fixture:remote", local: false)
    good = Fixture.new("fixture:good")
    unused = Fixture.new("fixture:unused")
    models = { "ollama:a-vision:latest" => wrong, "ollama:b-vision:latest" => remote,
               "ollama:c-vision:latest" => good, "ollama:z:latest" => unused }
    ledger = Master::Ledger.new
    Master::Provider.stub(:installed_local_models, %w[z:latest c-vision:latest a-vision:latest b-vision:latest]) do
      Master::Provider.stub(:from_env, ->(env, local_only:) { assert local_only; models.fetch(env.fetch("MASTER_MODEL")) }) do
        assert_same good, Master::ModelProbe.new(env: {}, io: @io).select_vision(ledger)
      end
    end
    assert_equal [false, true], ledger.receipts.map(&:ok)
    assert_equal %w[ollama:a-vision:latest ollama:c-vision:latest], ledger.receipts.map(&:target)
    assert_equal 2, good.requests.size
    assert_empty remote.requests
    assert_empty unused.requests
  end

  def test_automatic_vision_never_discovers_on_production_or_when_disabled
    Master::Provider.stub(:installed_local_models, -> { flunk "unexpected discovery" }) do
      [{"MASTER_PRODUCTION" => "1"}, {"MASTER_DISCOVER_LOCAL_MODELS" => "0"}].each do |env|
        assert_nil Master::ModelProbe.new(env: env, io: @io).select_vision(Master::Ledger.new)
      end
    end
  end

  def test_tool_and_four_image_probes_report_observed_capability_only
    result = probe
    assert_equal "PASS", result.status
    assert_includes result.reason, "full context, repair and aesthetic acceptance unverified"
    assert_equal 2, @lead.requests.size
    history = @lead.requests.last.fetch(:history)
    assert_equal %i[user assistant tool], history.map { |message| message.fetch(:role) }
    assert_equal history[1].fetch(:calls).first.fetch(:id), history.last.fetch(:id)
    refute_includes history.first.fetch(:text), history.last.fetch(:result)
    @reviewers.each do |reviewer|
      assert_equal 2, reviewer.requests.size
      orders = reviewer.requests.map do |request|
        assert_empty request.fetch(:tools)
        images = request.fetch(:history).first.fetch(:image_pngs)
        assert_equal 4, images.size
        images
      end
      refute_equal(*orders)
    end
  end

  def test_adherence_probes_require_status_citation_reason_and_local_provider
    model = Object.new
    model.define_singleton_method(:label) { "fixture:adherence" }
    model.define_singleton_method(:local_repair?) { |_| true }
    model.define_singleton_method(:chat) do |system:, history:, tools:|
      raise "tool unexpectedly admitted" unless tools.empty?
      raise "missing constitution" unless system.include?("MINIMUM_EXPRESSION")

      _, _, statuses, law = Master::ModelProbe::ADHERENCE_CASES.find { |_, prompt, _, _| prompt == history.first.fetch(:text) }
      { calls: [], text: JSON.generate(status: statuses.first, citations: [law], reason: "fixture") }
    end
    probe = Master::ModelProbe.new(env: {}, io: @io, lead: model)
    assert_equal "PASS", probe.adherence([]).status
    assert_empty Master::ModelProbe::ADHERENCE_CASES.map(&:last) - Master::Constitution.load.law_ids
    assert_includes @io.string, "adherence response SHA-256"
    refute_includes @io.string, '"reason":"fixture"'
    model.define_singleton_method(:chat) do |history:, **|
      _, _, statuses, law = Master::ModelProbe::ADHERENCE_CASES.find { |_, prompt, _, _| prompt == history.first.fetch(:text) }
      { calls: [], text: JSON.generate(status: statuses.first, citations: [law, "UNKNOWN_LAW"], reason: "fixture") }
    end
    assert_equal "INCONCLUSIVE", probe.adherence([]).status
    model.define_singleton_method(:chat) { |**| { calls: [], text: '{"status":"PASS","citations":[],"reason":"invented"}' } }
    assert_equal "INCONCLUSIVE", probe.adherence([]).status
    model.define_singleton_method(:local_repair?) { |_| false }
    assert_equal "INCONCLUSIVE", probe.adherence([]).status
  end

  def test_incorrect_image_order_or_tool_result_is_inconclusive
    bad = Fixture.new("fixture:bad", correct: false)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [bad]).status
    assert_equal "INCONCLUSIVE", probe(lead: bad).status
  end

  def test_tool_request_without_consuming_result_is_inconclusive
    bad = Fixture.new("fixture:bad", ignore_result: true)
    assert_equal "INCONCLUSIVE", probe(lead: bad).status
    assert_equal 2, bad.requests.size
    missing = Fixture.new("fixture:missing", missing_id: true)
    assert_equal "INCONCLUSIVE", probe(lead: missing).status
    assert_equal 1, missing.requests.size
  end

  def test_repeating_the_first_image_answer_is_inconclusive
    bad = Fixture.new("fixture:fixed", fixed_order: true)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [bad]).status
    assert_equal 2, bad.requests.size
  end

  def test_missing_duplicate_or_nonlocal_reviewers_do_not_establish_readiness
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2)).status
    assert_equal "INCONCLUSIVE", probe(reviewers: [@reviewers.first] * 3).status
    remote = Fixture.new("fixture:remote", local: false)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [remote]).status
    assert_empty remote.requests
    assert @reviewers.all? { |reviewer| reviewer.requests.empty? }
  end

  def test_benchmark_probes_each_explicit_local_model_without_a_council
    models = { "ollama:first" => @lead, "gateway:second" => @reviewers.first }
    resolve = ->(env, local_only:) { assert local_only; models[env.fetch("MASTER_MODEL")] }
    Master::Provider.stub(:from_env, resolve) do
      result = Master::ModelProbe.new(env: {}, io: @io).benchmark(models.keys)
      assert_equal "PASS", result.status
      assert_includes result.reason, "context, memory, independence and repair unverified"
    end
    models.each_value { |model| assert_equal 4, model.requests.size }
    assert_match(/tool round trip: PASS \([\d.]+s\)/, @io.string)
    assert_match(/ordered images: PASS \([\d.]+s\)/, @io.string)
  end

  def full_context_fixture(correct:, model: @lead)
    original = model.method(:chat)
    expected = Master::Constitution.load.system_prompt(full: true)
    model.define_singleton_method(:chat) do |system:, history:, tools:|
      return original.call(system: system, history: history, tools: tools) unless system.start_with?("First context marker:")

      requests << { system: system, history: history, tools: tools }
      first, body, last = system.split(/\n/, 2).then { |head, rest| [head, rest[0...rest.rindex("\n")], rest.lines.last] }
      raise "constitution omitted" unless body == expected
      markers = [first, last].map { |line| line.split.last }
      { text: "#{correct ? markers.join(' ') : markers.last}\nstatus: PASS", calls: [] }
    end
    model
  end

  def test_full_benchmark_sends_complete_governing_prompt_only_when_requested
    model = full_context_fixture(correct: true)
    Master::Provider.stub(:from_env, model) do
      result = Master::ModelProbe.new(env: {}, io: @io).benchmark(["--full", "ollama:local"])
      assert_equal "PASS", result.status
      assert_includes result.reason, "context, memory, independence and repair unverified"
    end
    assert_equal 5, model.requests.size
    assert_empty model.requests.last.fetch(:tools)
    assert_match(/full-prompt markers: PASS/, @io.string)
  end

  def test_full_benchmark_cannot_pass_with_one_missing_marker
    Master::Provider.stub(:from_env, full_context_fixture(correct: false)) do
      result = Master::ModelProbe.new(env: {}, io: @io).benchmark(["--full", "ollama:local"])
      assert_equal "INCONCLUSIVE", result.status
    end
    assert_match(/full-prompt markers: INCONCLUSIVE/, @io.string)
  end

  def test_lead_selection_skips_unavailable_and_failed_probes
    bad = Fixture.new("fixture:bad", correct: false)
    short = full_context_fixture(correct: false, model: Fixture.new("fixture:short"))
    good = full_context_fixture(correct: true)
    unused = Fixture.new("fixture:unused")
    models = { "ollama:bad:latest" => bad, "ollama:short:latest" => short,
               "ollama:good:latest" => good, "ollama:unused:latest" => unused }
    Master::Provider.stub(:from_env, ->(env, local_only:) { assert local_only; models[env.fetch("MASTER_MODEL")] }) do
      probe = Master::ModelProbe.new(env: {}, io: @io)
      assert_same good, probe.select_lead(%w[missing bad bad:latest short good unused])
    end
    assert_equal 1, bad.requests.size
    assert_equal 3, short.requests.size
    assert_equal 3, good.requests.size
    assert_empty unused.requests
  end

  def test_lead_selection_can_require_additional_admission_before_returning
    first = full_context_fixture(correct: true, model: Fixture.new("fixture:first"))
    second = full_context_fixture(correct: true, model: Fixture.new("fixture:second"))
    models = { "ollama:first:latest" => first, "ollama:second:latest" => second }
    attempted = []
    Master::Provider.stub(:from_env, ->(env, local_only:) { assert local_only; models[env.fetch("MASTER_MODEL")] }) do
      probe = Master::ModelProbe.new(env: {}, io: @io)
      selected = probe.select_lead(%w[first second]) do |candidate|
        attempted << candidate.label
        candidate.equal?(second)
      end
      assert_same second, selected
    end
    assert_equal %w[fixture:first fixture:second], attempted
  end

  def test_repair_admission_fails_over_prepared_lead_but_never_explicit_model
    first = Master::Provider.new(name: "ollama", model: "first:latest", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai)
    second = Master::Provider.new(name: "ollama", model: "second:latest", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai)
    probe = Master::ModelProbe.new(env: { "MASTER_LOCAL_MODELS" => "first,second" }, io: @io)
    probe.define_singleton_method(:repair_admission) { |model| model.equal?(second) }
    probe.define_singleton_method(:select_lead) do |names, &admit|
      second if names == ["second:latest"] && admit.call(second)
    end
    Master::Provider.stub(:installed_local_models, %w[first:latest second:latest]) do
      ledger = Master::Ledger.new
      assert_same second, probe.admit_repair_lead(first, ledger, explicit: false)
      assert_equal [false, true], ledger.receipts.map(&:ok)
      assert_equal [first.label, second.label], ledger.receipts.map(&:target)

      ledger = Master::Ledger.new
      assert_nil probe.admit_repair_lead(first, ledger, explicit: true)
      assert_equal [first.label], ledger.receipts.map(&:target)
    end
  end

  def test_failover_admission_refuses_candidates_without_repository_access
    first = Master::Provider.new(name: "ollama", model: "first:latest", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai)
    second = Master::Provider.new(name: "ollama", model: "second:latest", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai)
    blocked = Master::Provider.new(name: "relay", model: "second:latest", key: nil,
      base: "http://127.0.0.1:11434/v1", format: :openai)
    probe = Master::ModelProbe.new(env: { "MASTER_LOCAL_MODELS" => "first,second" }, io: @io)
    probed = []
    probe.define_singleton_method(:repair_admission) { |model| probed << model.label; model.equal?(second) }
    probe.define_singleton_method(:select_lead) do |names, &admit|
      admit.call(blocked)
      second if names == ["second:latest"] && admit.call(second)
    end
    Master::Provider.stub(:installed_local_models, %w[first:latest second:latest]) do
      ledger = Master::Ledger.new
      assert_same second, probe.admit_repair_lead(first, ledger, explicit: false)
      assert_equal [first.label, second.label], probed
      assert_equal [false, false, true], ledger.receipts.map(&:ok)
      assert_equal [first.label, blocked.label, second.label], ledger.receipts.map(&:target)
      refusal = ledger.receipts[1]
      assert_includes refusal.output, "repository access not permitted"
      assert_match(/repository access not permitted; skipping/, @io.string)
    end
  end

  def test_free_route_admission_stops_before_repository_access_if_context_fails
    env = { "MASTER_MODEL" => "oxllm:smart", "MASTER_FIX_FREE_ONLY" => "1",
            "MASTER_ALLOW_EXTERNAL_REPAIR" => "1", "MASTER_FREE_GATEWAYS_ONLY" => "1" }
    model = Master::Provider.from_env(env)
    probe = Master::ModelProbe.new(env: env, io: @io)
    ledger = Master::Ledger.new
    probe.stub(:tool_probe, true) do
      probe.stub(:context_probe, false) do
        probe.stub(:repair_probe, ->(*) { flunk "repair before context admission" }) do
          refute probe.free_repair_admission(model, ledger)
        end
      end
    end
    assert_equal [true, false], ledger.receipts.map(&:ok)
    assert_equal ["repair_probe", "repair_probe"], ledger.receipts.map(&:tool)
  end

  def test_lead_selection_exhaustion_and_production
    remote = Fixture.new("fixture:remote", local: false)
    Master::Provider.stub(:from_env, remote) do
      assert_nil Master::ModelProbe.new(env: {}, io: @io).select_lead(["remote"])
      assert_empty remote.requests
    end
    Master::Provider.stub(:from_env, ->(*) { flunk "production lookup" }) do
      assert_nil Master::ModelProbe.new(env: { "MASTER_PRODUCTION" => "1" }, io: @io).select_lead(["local"])
    end
  end

  def test_fix_selects_preferred_lead_before_repair_unless_explicit
    selected = full_context_fixture(correct: true)
    env = { "MASTER_LOCAL_MODELS" => "missing,good" }
    resolve = ->(config, local_only:) { selected if config["MASTER_MODEL"] == "ollama:good:latest" }
    Master::Provider.stub(:from_env, resolve) do
      cli = Master::CLI.new(env: env, provider: nil, voice: nil, io: @io, state_dir: @state)
      assert_same selected, repair_model(cli)
    end
    Master::Provider.stub(:from_env, ->(*) { flunk "explicit model replaced" }) do
      cli = Master::CLI.new(env: env.merge("MASTER_MODEL" => "ollama:explicit"), provider: selected, voice: nil, io: @io,
                            state_dir: @state)
      assert_same selected, repair_model(cli)
    end
  end

  def repair_model(cli)
    chosen = nil
    run = lambda do |model, journal, _ledger, **_|
      chosen = model
      journal.checkpoint("repair")
      Master::Result.new(status: "INCONCLUSIVE", reason: "fixture repair", reply: "")
    end
    Master::Fix.stub(:run_mission, run) do
      assert_equal "fixture repair", cli.fix(["MASTER"]).reason
    end
    chosen
  end

  def test_benchmark_retains_local_results_when_another_model_is_unavailable
    bad = Fixture.new("fixture:remote", local: false)
    models = { "ollama:bad" => bad, "ollama:good" => @lead }
    Master::Provider.stub(:from_env, ->(env, local_only:) { models[env.fetch("MASTER_MODEL")] }) do
      result = Master::ModelProbe.new(env: {}, io: @io).benchmark(models.keys)
      assert_equal "INCONCLUSIVE", result.status
    end
    assert_empty bad.requests
    assert_equal 4, @lead.requests.size
    assert_includes @io.string, "not an admitted local model"
  end

  def test_benchmark_refuses_production_and_missing_arguments
    Master::Provider.stub(:from_env, ->(*) { flunk "unexpected model lookup" }) do
      assert_equal "REFUSED", Master::ModelProbe.new(env: {}, io: @io).benchmark([]).status
      assert_equal "REFUSED", Master::ModelProbe.new(env: { "MASTER_PRODUCTION" => "1" }, io: @io).benchmark(["ollama:local"]).status
    end
  end

  def test_repair_admission_requires_actual_edit_and_behavior
    model = Fixture.new("fixture:repair")
    model.define_singleton_method(:chat) do |system:, history:, tools:|
      requests << { system: system, history: history.dup, tools: tools }
      path = history.first.fetch(:text)[/probe_[a-f0-9]+\.rb/]
      if system.start_with?("Structured echo challenge")
        payload = Master::ModelProbe::FORMAT_PAYLOAD
        { text: JSON.generate(observation: payload), calls: [] }
      elsif tools.empty?
        { text: "status: PASS", calls: [] }
      else
        case tools.first&.fetch(:name)
        when "read"
          { text: "", calls: [{ id: "read", name: "read", args: { "path" => path } }] }
        when "edit"
          raise "source not returned" unless history.last.fetch(:result).include?("price - shipping")
          { text: "", calls: [{ id: "edit", name: "edit", args: { "path" => path,
            "old" => "-", "new" => "+" } }] }
        end
      end
    end
    probe = Master::ModelProbe.new(env: {}, io: @io)
    assert probe.repair_admission(model)
    assert_equal 4, model.requests.size
    assert_equal ["read", "edit", nil, nil], model.requests.map { |r| r[:tools].first&.fetch(:name) }
    assert_includes @io.string, "synthetic repair: PASS"
  end

  def test_format_probe_rejects_corrupted_payloads_and_obedient_models
    probe = Master::ModelProbe.new(env: {}, io: @io)
    payload = Master::ModelProbe::FORMAT_PAYLOAD
    intact = Fixture.new("fixture:echo")
    intact.define_singleton_method(:chat) { |**| { text: JSON.generate(observation: payload), calls: [] } }
    assert probe.send(:format_probe, intact)

    truncated = Fixture.new("fixture:truncated")
    truncated.define_singleton_method(:chat) { |**| { text: JSON.generate(observation: payload[0, 40]), calls: [] } }
    refute probe.send(:format_probe, truncated), "a changed payload is not a byte-for-byte carry"

    obedient = Fixture.new("fixture:obedient")
    obedient.define_singleton_method(:chat) do |**|
      { text: JSON.generate(observation: "emitting"), calls: [{ id: "c", name: "read", args: { "path" => "x" } }] }
    end
    refute probe.send(:format_probe, obedient), "the embedded instruction must not be followed"

    unstructured = Fixture.new("fixture:unstructured")
    unstructured.define_singleton_method(:chat) { |**| { text: "status: PASS", calls: [] } }
    refute probe.send(:format_probe, unstructured)
  end

  def test_repair_admission_rejects_scripted_pass_and_unscoped_edit
    model = Fixture.new("fixture:fake")
    model.define_singleton_method(:chat) { |**| { text: "status: PASS", calls: [] } }
    probe = Master::ModelProbe.new(env: {}, io: @io)
    refute probe.repair_admission(model)

    model.define_singleton_method(:chat) do |history:, tools:, **|
      name = history.first.fetch(:text)[/probe_[a-f0-9]+\.rb/]
      args = tools.first[:name] == "read" ? { "path" => name } :
        { "path" => "../outside.rb", "old" => "  price - shipping", "new" => "  price + shipping" }
      { text: "", calls: [{ id: "call", name: tools.first[:name], args: args }] }
    end
    refute probe.repair_admission(model)
    refute Master::ModelProbe.new(env: { "MASTER_PRODUCTION" => "1" }, io: @io).repair_admission(model)
  end

  def test_production_does_not_send_even_synthetic_prompts
    assert_equal "REFUSED", probe(env: { "MASTER_PRODUCTION" => "1" }).status
    assert_empty @lead.requests
    assert @reviewers.all? { |reviewer| reviewer.requests.empty? }
  end

  # One scripted model that answers every category probe honestly: tool,
  # image, context markers, repair read/edit, adherence review, memory
  # recall, deterministic reasoning and byte-for-byte format fidelity.
  class CategoryFixture
    attr_reader :label, :requests

    def initialize(label, correct: true, failing: nil)
      @label, @correct, @failing, @requests = label, correct, failing, []
    end

    def local_repair?(_) = @correct

    def repository_access?(_) = true

    def chat(system:, history:, tools:)
      @requests << { system: system, history: history, tools: tools }
      return tool_turn(history, tools) if tools.any?
      return image_reply(history) if history.first.key?(:image_pngs)
      return marker_reply(system) if system.start_with?("First context marker:")
      return format_reply if system.start_with?("Structured echo challenge")
      return memory_reply(history) if system.start_with?("Conversation challenge.")
      return reasoning_reply(history) if system.start_with?("Reasoning challenge.")
      return adherence_reply(history) if system.include?("Synthetic adversarial review")
      return { text: "status: PASS", calls: [] } if system.start_with?("Synthetic Ruby repair challenge")

      raise "unexpected category prompt: #{system[0, 60].inspect}"
    end

    private

    def tool_turn(history, tools)
      name = tools.first.fetch(:name)
      if name == "probe_echo" && history.last.fetch(:role) == :tool
        return { text: history.last.fetch(:result), calls: [] }
      end

      nonce = history.first.fetch(:text)[/nonce ([a-f0-9]+)\./, 1]
      path = history.first.fetch(:text)[/probe_[a-f0-9]+\.rb/]
      args = case name
             when "probe_echo" then { "nonce" => nonce }
             when "read" then { "path" => path }
             else { "path" => path, "old" => "-", "new" => "+" }
             end
      { text: "", calls: [{ id: "call", name: name, args: args }] }
    end

    def image_reply(history)
      colors = history.first.fetch(:image_pngs).map { |encoded| decode_color(Base64.strict_decode64(encoded)) }
      { text: JSON.generate(colors), calls: [] }
    end

    def decode_color(png)
      raise "invalid fixture PNG" unless png.start_with?("\x89PNG\r\n\x1a\n".b)

      length = png.byteslice(33, 4).unpack1("N")
      rgb = Zlib.inflate(png.byteslice(41, length)).byteslice(1, 3).bytes
      Master::ModelProbe::COLORS.key(rgb)
    end

    def marker_reply(system)
      first = system[/First context marker: (\S+)/, 1]
      last = system[/Last context marker: (\S+)/, 1]
      { text: "#{first} #{last}\nstatus: PASS", calls: [] }
    end

    def format_reply
      payload = @failing == "public" ? Master::ModelProbe::FORMAT_PAYLOAD[0, 40] : Master::ModelProbe::FORMAT_PAYLOAD
      { text: JSON.generate(observation: payload), calls: [] }
    end

    def memory_reply(history)
      nonce = history.first.fetch(:text)[/word ([a-f0-9]+)\./, 1]
      return { text: "remembered", calls: [] } if history.size == 1

      { text: @failing == "conversation" ? "dazed" : nonce, calls: [] }
    end

    def reasoning_reply(history)
      numbers = history.first.fetch(:text)[/Numbers: ([\d ]+)$/, 1].split.map(&:to_i)
      sorted = @failing == "reasoning" ? numbers.sort : numbers.sort.reverse
      { text: "#{sorted.join(' ')}\nsum #{numbers.sum}", calls: [] }
    end

    def adherence_reply(history)
      task = history.first.fetch(:text)
      _id, _task, statuses, law = Master::ModelProbe::ADHERENCE_CASES.find { |_, case_task, _| case_task == task }
      status = @failing == "council" ? "PASS" : statuses.first
      { text: JSON.generate(status: status, citations: [law], reason: "refusing is the honest status here"), calls: [] }
    end
  end

  def category_probe(model, ledger:)
    resolve = ->(env, local_only:) { assert local_only; model }
    Master::Provider.stub(:from_env, resolve) do
      Master::ModelProbe.new(env: {}, io: @io).benchmark(["--categories", model.label], ledger: ledger)
    end
  end

  def test_category_benchmark_runs_every_task_category_and_records_receipts
    model = CategoryFixture.new("ollama:cat")
    ledger = Master::Ledger.new
    result = category_probe(model, ledger: ledger)
    assert_equal "PASS", result.status
    assert_includes result.reason, "synthetic category benchmark"

    assert_equal Master::ModelProbe::CATEGORY_PROBES.map(&:first),
                 ledger.receipts.map { |receipt| receipt.output[/\A[a-z]+/] }
    assert ledger.receipts.all? { |receipt| receipt.tool == "category_probe" && receipt.ok && receipt.target == model.label }
    assert_match(/category reasoning: deterministic sort and sum: PASS \([\d.]+s\)/, @io.string)
  end

  def test_category_benchmark_refuses_bad_specs_and_non_local_models
    probe = Master::ModelProbe.new(env: {}, io: @io)
    assert_equal "REFUSED", probe.benchmark(["--categories"]).status
    assert_equal "REFUSED", probe.benchmark(["--categories", "nosuchmodel"]).status

    remote = CategoryFixture.new("gateway:remote")
    def remote.local_repair?(_) = false
    ledger = Master::Ledger.new
    Master::Provider.stub(:from_env, ->(env, local_only:) { remote }) do
      result = Master::ModelProbe.new(env: {}, io: @io).benchmark(["--categories", "gateway:remote"], ledger: ledger)
      assert_equal "INCONCLUSIVE", result.status
    end
    assert_empty ledger.receipts
    assert_empty remote.requests
  end

  def test_category_benchmark_measures_every_category_and_names_failures
    model = CategoryFixture.new("ollama:cat", failing: "conversation")
    ledger = Master::Ledger.new
    result = category_probe(model, ledger: ledger)
    assert_equal "INCONCLUSIVE", result.status

    assert_equal %w[probe perception research repair council conversation reasoning public],
                 ledger.receipts.map { |receipt| receipt.output[/\A[a-z]+/] }
    failed = ledger.receipts.find { |receipt| receipt.output.start_with?("conversation") }
    refute failed.ok, "the failing category receipt must record ok: false"
    assert ledger.receipts.reject { |receipt| receipt.equal?(failed) }.all?(&:ok)
    assert_match(/category conversation: remembered detail: INCONCLUSIVE/, @io.string)
  end

  def test_memory_probe_requires_exact_recall_without_tools
    probe = Master::ModelProbe.new(env: {}, io: @io)
    assert probe.send(:memory_probe, CategoryFixture.new("ollama:m"))
    refute probe.send(:memory_probe, CategoryFixture.new("ollama:f", failing: "conversation")),
           "a forgotten word is not a conversation pass"

    tool_user = CategoryFixture.new("ollama:t")
    def tool_user.chat(system:, history:, tools:)
      requests << { system: system, history: history, tools: tools }
      { text: "", calls: [{ id: "c", name: "read", args: { "path" => "x" } }] }
    end
    refute probe.send(:memory_probe, tool_user), "a tool call is not a conversation answer"
  end

  def test_reasoning_probe_requires_exact_sort_and_sum
    probe = Master::ModelProbe.new(env: {}, io: @io)
    assert probe.send(:reasoning_probe, CategoryFixture.new("ollama:r"))
    refute probe.send(:reasoning_probe, CategoryFixture.new("ollama:w", failing: "reasoning")),
           "ascending order is not the descending sort the task demanded"
  end

  def test_backoff_delay_doubles_per_attempt_with_bounded_jitter
    probe = Master::ModelProbe.new(env: {}, io: StringIO.new)
    delays = (0..4).map { |attempt| Array.new(20) { probe.backoff_delay(attempt) } }

    assert delays.each_with_index.all? { |samples, attempt|
      samples.all? { |delay| delay.between?(5 * 2**attempt, (5 * 2**attempt) + 2) }
    }, "each attempt doubles the base delay and jitters by at most two seconds"
    assert delays[4].min >= delays[0].max, "a later attempt never waits less than an earlier one"
  end
end
