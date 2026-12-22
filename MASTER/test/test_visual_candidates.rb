# frozen_string_literal: true

require_relative "helper"
require "zlib"
require "stringio"

class TestVisualCandidates < Minitest::Test
  include TestHelpers

  PAGE = "page.html"

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    @ledger = Master::Ledger.new
    @original = page(0)
    File.write(File.join(@dir, PAGE), @original)
    @alternatives = (1..10).map { |n| { PAGE => page(n) } }
    @reviewers = 3.times.map do |index|
      votes = (1..10).flat_map do |n|
        decision = n == 2 ? "KEEP" : "REJECT"
        [say(JSON.generate(decision: decision, reason: "fixture #{n}"))] * 2
      end
      model = ScriptedProvider.new(*votes)
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    @editor = ScriptedProvider.new(say(JSON.generate(selected: "c2", reason: "fixture selection")))
    @runner = Object.new
    @captures = []
    install_capture_fixture
  end

  def teardown = FileUtils.rm_r(@dir)

  def page(n) = "<!doctype html><html lang=\"en\"><p>#{n}</p></html>"

  def png(width, height, pixel)
    chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
    "\x89PNG\r\n\x1a\n".b +
      chunk.call("IHDR", [width, height, 8, 0, 0, 0, 0].pack("NNCCCCC")) +
      chunk.call("IDAT", Zlib.deflate(("\0" + pixel.chr * width) * height)) +
      chunk.call("IEND", "".b)
  end

  def install_capture_fixture
    capture = @captures
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      source = File.read(File.join(cwd, PAGE))
      n = Integer(source[/<p>(\d+)<\/p>/, 1])
      width, height = argv.find { |a| a.start_with?("--window-size=") }.split("=").last.split(",").map(&:to_i)
      file = argv.find { |a| a.start_with?("--screenshot=") }.split("=", 2).last
      capture << [n, width, height]
      File.binwrite(file, fixture.call(width, height, n))
      ["", 0]
    end
  end

  def view(reviewers: @reviewers, editor: @editor, council_io: nil)
    Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
      model: editor, runner: @runner, log: quiet_log, reviewers: reviewers, council_io: council_io)
  end

  def compare(alternatives = @alternatives, scope: [PAGE], **options)
    view(**options).compare_candidates(page: PAGE, alternatives: alternatives, scope: scope)
  end

  def test_document_profiles_compare_pixels_without_changing_votes
    requires "vips"
    require "vips"
    mark = Vips::Image.black(4, 2)
    samples = [1, 3].map { |x| mark.embed(x, 2, 8, 8, extend: :white).pngsave_buffer }
    captures = { "control" => [samples.first], "c1" => [samples.last], "c2" => [png(8, 8, 255)] }
    reviewer = view
    assert_empty reviewer.send(:composition_evidence, PAGE, captures)
    profiles = reviewer.send(:composition_evidence, "klage.html", captures).fetch(:composition)
    original = profiles.fetch("control").first
    assert_equal 12.5, original[:ink_pct]
    assert_equal [3.0, 3.0], original[:centre_px]
    assert_equal 6, original[:blank_rows]
    assert_equal({ top: 2, left: 1, bottom: 4, right: 3 }, original[:margins_px])
    assert_equal [2.0, 0.0], profiles["c1"].first[:shift_px]
    assert_equal 0.0, profiles["c1"].first[:density_change_pp]
    assert_equal "blank viewport", profiles["c2"].first[:gap]
    assert reviewer.send(:ink_profile, "invalid")[:gap]
  end

  def test_blind_editor_maps_anonymous_pairs_without_disclosing_history
    reviewer = view
    reviewer.define_singleton_method(:candidate_reply) do |_model, task, images|
      raise if task.match?(/control|private|c1|author/i)
      raise unless images.each_slice(2).to_a.sort == [%w[a b], %w[c d]]

      JSON.generate(selected: "v1", reason: "clearer spacing")
    end
    options = { "control" => %w[a b], "c1" => %w[c d] }
    result = reviewer.send(:candidate_editor, "BIZ/private.html", options, {})
    order = result.fetch("display_order")
    assert_equal options.keys.sort, order.values.sort
    if order.fetch("v1") == "control"
      assert_nil result.fetch("selected")
    else
      assert_equal "c1", result.fetch("selected")
    end
  end

  def test_control_and_all_alternatives_are_rendered_before_selection
    output = StringIO.new
    result = compare(council_io: output)
    assert_candidate_dialogue(output)
    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_equal ["c2"], result.fetch(:shortlist)
    assert_equal "c2", result.fetch(:selected).fetch("selected")
    assert_equal 22, @captures.size
    assert_equal 11, result.fetch(:screenshots).size
    assert_equal @original, File.read(File.join(@dir, PAGE))
    assert_equal [PAGE], Dir.children(@dir)
    assert_empty @ledger.writes
    refute @ledger.receipts.last.ok
    @reviewers.each { |model| assert_ballots(model) }
    role = Master::Perception::SCREEN_ROLES.first
    vote = result.fetch(:ballots).fetch("c1").fetch(:first).fetch(role)
    images = @reviewers.first.requests.first.fetch(:history).first.fetch(:image_pngs)
    assert_equal "image_input_hash", vote.fetch("evidence_class")
    assert_equal images.map { |image| Digest::SHA256.hexdigest(Base64.strict_decode64(image)) }, vote.dig("evidence", "sha256")
    assert_equal Master::Perception::VIEWPORTS * 2, vote.dig("evidence", "dimensions")
    assert_equal 4, @editor.requests.first[:history].first.fetch(:image_pngs).size
  end

  def assert_candidate_dialogue(output)
    receipt = @ledger.receipts.last
    recorded = JSON.parse(receipt.output)
    displayed = JSON.parse(output.string.delete_prefix("council0: "))
    assert_equal recorded.except("selected_edits").merge("receipt" => receipt.id), displayed
    refute displayed.key?("selected_edits")
  end

  def assert_ballots(model)
    assert_equal 20, model.requests.size
    model.requests.each_slice(2) do |first, final|
      assert_empty first.fetch(:tools)
      assert_equal 4, first[:history].first.fetch(:image_pngs).size
      assert_equal first[:history].first.fetch(:image_pngs), final[:history].first.fetch(:image_pngs)
      assert_includes final[:history].first.fetch(:text), "Challenge the peer ballots"
    end
  end

  def test_visual_synthesis_requires_fresh_comparative_votes
    first = compare
    reviewers = synthesis_reviewers
    result = view(reviewers: reviewers).compare_candidates(page: PAGE, alternatives: @alternatives, scope: [PAGE],
      synthesis: { "basis" => first.fetch(:receipt), "parents" => %w[c1 c2], "edits" => { PAGE => page(11) } })
    assert_equal "synthesis", result.fetch(:selected).fetch("selected")
    assert_equal first.fetch(:receipt), result.fetch(:basis)
    assert_equal %w[control c2 c1], result.fetch(:ballots).keys
    assert_equal 30, @captures.size
    assert_equal @original, File.read(File.join(@dir, PAGE))
    reviewers.each do |model|
      assert_equal 6, model.requests.size
      assert model.requests.all? { |request| request[:history].first.fetch(:image_pngs).size == 4 }
    end
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    applied = view.apply_visual_candidate(receipt_id: result.fetch(:receipt), scope: [PAGE], tools: tools)
    assert_equal result.fetch(:receipt), applied.fetch(:applied)
    assert_equal page(11), File.read(File.join(@dir, PAGE))
  end

  def test_failed_synthesis_retains_previous_selection
    first = compare
    synthesis = { "basis" => first.fetch(:receipt), "parents" => %w[c1 c2], "edits" => { PAGE => page(11) } }
    reviewer = view(reviewers: synthesis_reviewers("REJECT"))
    invalid = reviewer.compare_candidates(page: PAGE, alternatives: @alternatives.reverse, scope: [PAGE], synthesis: synthesis)
    assert_includes invalid.fetch(:reason), "unchanged original"
    assert_equal 22, @captures.size
    rejected = reviewer.compare_candidates(page: PAGE, alternatives: @alternatives, scope: [PAGE], synthesis: synthesis)
    assert_includes rejected.fetch(:reason), "previous selection retained"
    assert_equal 3, JSON.parse(@ledger.receipts.last.output).fetch("ballots").size
    assert_nil @ledger.receipts.last.before
    assert_equal first.fetch(:receipt), view.candidate_context(@ledger.receipts, [PAGE]).first.fetch(:receipt)
    assert_empty @ledger.writes
  end

  def synthesis_reviewers(decision = "KEEP")
    3.times.map do |index|
      model = ScriptedProvider.new(*Array.new(6) { say(JSON.generate(decision: decision, reason: "fixture comparison")) })
      model.define_singleton_method(:label) { "synthesis:#{index}" }
      model
    end
  end

  def test_out_of_scope_or_duplicate_source_is_rejected_before_rendering
    bad = @alternatives.map(&:dup)
    bad[0]["outside.html"] = page(15)
    assert_includes compare(bad).fetch(:reason), "admitted"
    bad[0] = { PAGE => @original }
    assert_includes compare(bad).fetch(:reason), "differ"
    assert_empty @captures
    assert @reviewers.all? { |model| model.requests.empty? }
  end

  def test_missing_independent_reviewers_and_short_candidate_list_are_refused
    assert_includes compare(reviewers: nil).fetch(:reason), "unavailable"
    assert_includes compare(@alternatives.first(2)).fetch(:reason), "3–50"
    assert_empty @captures
  end

  def test_three_alternatives_meet_the_minimum_comparison
    result = compare(@alternatives.first(3))
    assert_equal 4, result.fetch(:screenshots).size
    assert_equal 8, @captures.size
  end

  def test_editor_cannot_select_rejected_candidate
    editor = ScriptedProvider.new(say(JSON.generate(selected: "c1", reason: "fixture invalid choice")))
    assert_includes compare(editor: editor).fetch(:reason), "invalid rendered candidate selection"
    refute @ledger.receipts.last.ok
    assert_equal @original, File.read(File.join(@dir, PAGE))
  end

  def test_selection_requires_exact_final_bytes_and_survives_failed_comparison
    result = compare
    receipt = @ledger.receipts.last
    assert_equal result.fetch(:receipt), receipt.id
    assert_equal result.fetch(:candidates).fetch("c2"), receipt.after
    assert_includes view.candidate_application_gap(@ledger.receipts), "source mismatch"
    File.write(File.join(@dir, PAGE), page(1))
    assert_includes view.candidate_application_gap(@ledger.receipts), "source mismatch"
    File.write(File.join(@dir, PAGE), page(2))
    assert_nil view.candidate_application_gap(@ledger.receipts)
    File.write(File.join(@dir, PAGE), page(2) + "\n")
    assert_includes view.candidate_application_gap(@ledger.receipts), "source mismatch"
    compare([])
    assert_includes view.candidate_application_gap(@ledger.receipts), receipt.id
  end

  def test_abstention_preserves_the_control
    editor = ScriptedProvider.new(say(JSON.generate(selected: nil, reason: "fixture abstention")))
    result = compare(editor: editor)
    assert_nil result.fetch(:selected).fetch("selected")
    assert_nil @ledger.receipts.last.after
    assert_nil view.candidate_application_gap(@ledger.receipts)
    File.write(File.join(@dir, PAGE), page(2))
    assert_includes view.candidate_application_gap(@ledger.receipts), "source mismatch"
  end

  def test_changed_owned_dependency_invalidates_selection
    # Every render input the face page reads, not just the face files: the
    # shared dot navigation, tokens and the display font are owned inputs too.
    files = Master::Perception::FACE_INPUTS
    files.each do |path|
      FileUtils.mkdir_p(File.dirname(File.join(@dir, path)))
      File.write(File.join(@dir, path), "fixture")
    end
    view = self.view
    original = view.send(:inputs, files.first)
    selected = original.merge(files[1] => "selected")
    before = view.send(:fingerprint, original)
    after = view.send(:fingerprint, selected)
    evidence = { source_sha256: before, candidates: { control: before, c1: after },
                 selected: { selected: "c1" }, shortlist: ["c1"] }
    @ledger.record(tool: "visual_candidates", target: files.first, before: before, after: after,
                   ok: false, output: JSON.generate(evidence))
    File.write(File.join(@dir, files[1]), "selected")
    assert_nil view.candidate_application_gap(@ledger.receipts)
    File.write(File.join(@dir, files.last), "unexpected dependency change")
    assert_includes view.candidate_application_gap(@ledger.receipts), "source mismatch"
  end

  # One uniform council fixture: every seat keeps with a stated acceptance
  # criterion, as a real patch council is required to answer.
  def keeping_council
    Master::Agent::SPECIALISTS.to_h do |role|
      model = ScriptedProvider.new(say(JSON.generate(decision: "KEEP", reason: "fixture",
                                                     acceptance: { criterion: "the owner suite passes with the change", check: "test_run" })))
      model.define_singleton_method(:label) { "local:#{role}" }
      [role, model]
    end
  end

  def repair_candidate(value)
    git_repo(@dir)
    File.write(File.join(@dir, "Rakefile"), "task(:test) { puts 'fixture check' }\n")
    commit_all(@dir)
    view = self.view
    # Isolate the final candidate gate from the separate screenshot quality gate.
    view.define_singleton_method(:review_pages) { |_| { PAGE => { status: "PASS" } } }
    provider = ScriptedProvider.new(
      act(call("read", { "path" => PAGE })),
      act(call("visual_candidates", { "page" => PAGE, "alternatives" => JSON.generate(@alternatives) })),
      value == 2 ? act(call("apply_visual_candidate", { "receipt" => "latest" })) : act(call("write", { "path" => PAGE, "content" => page(value) })),
      act(call("read", { "path" => PAGE })),
      act(call("run", { "command" => "rake test" })),
      say("integration: page.html owns its copy; direct correction.\n\nstatus: PASS"),
      act(call("read", { "path" => PAGE })),
      say("Reviewed.\n\nstatus: PASS")
    )
    resolve_latest_candidate(provider)
    council = keeping_council
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    agent = -> { Master::Agent.new(provider: provider, tools: tools, ledger: @ledger, perception: view, log: quiet_log) }
    Master::Fix.new(root: @dir, tools: tools, ledger: @ledger, agent: agent,
                    perception: view, council: council, log: quiet_log).run([PAGE])
  end

  # Receipt IDs are assigned by ledger order, so resolve the candidate at call
  # time instead of encoding an offset that unrelated receipts can shift.
  def resolve_latest_candidate(provider)
    chat = provider.method(:chat)
    ledger = @ledger
    provider.define_singleton_method(:chat) do |**request|
      reply = chat.call(**request)
      reply[:calls].each do |entry|
        next unless entry[:name] == "apply_visual_candidate"

        receipt = ledger.receipts.reverse.find { |item| item.tool == "visual_candidates" && item.before }
        entry[:args] = entry[:args].merge("receipt" => receipt.id)
      end
      reply
    end
  end

  def test_fix_accepts_selected_source_after_other_gates
    result = repair_candidate(2)
    assert_equal "PASS", result.status, result.reason
    assert_equal page(2), File.read(File.join(@dir, PAGE))
  end

  def test_fix_refuses_unselected_source_despite_other_passing_gates
    result = repair_candidate(3)
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "visual candidate source mismatch"
    assert @ledger.receipts.any? { |receipt| receipt.tool == "council_patch" && receipt.ok }
    assert_equal page(3), File.read(File.join(@dir, PAGE))
  end

  def test_apply_uses_exact_recorded_bytes_and_normal_write_receipts
    result = compare
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    applied = tools.with_write_scope([PAGE]) do
      view.apply_visual_candidate(receipt_id: result.fetch(:receipt), scope: [PAGE], tools: tools)
    end
    assert_equal result.fetch(:receipt), applied.fetch(:applied)
    assert_equal page(2), File.read(File.join(@dir, PAGE))
    assert_equal ["read", "write", "visual_candidate_apply"], @ledger.receipts.last(3).map(&:tool)
    assert_equal Digest::SHA256.hexdigest(page(2)), @ledger.writes.last.after
    assert_nil view.candidate_application_gap(@ledger.receipts)
  end

  def test_selection_survives_durable_receipt_reload
    state = File.join(@dir, "receipt-state")
    @ledger = Master::Ledger.new(dir: state, resume: true)
    result = compare
    @ledger = Master::Ledger.new(dir: state, resume: true)
    context = view.candidate_context(@ledger.receipts, [PAGE]).first
    assert_equal result.fetch(:receipt), context.fetch(:receipt)
    assert_equal context.fetch(:control_sha256), context.fetch(:current_sha256)
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    applied = view.apply_visual_candidate(receipt_id: context.fetch(:receipt), scope: [PAGE], tools: tools)
    assert_equal context.fetch(:receipt), applied.fetch(:applied)
    assert_equal page(2), File.read(File.join(@dir, PAGE))
    assert_nil view.candidate_application_gap(@ledger.receipts)
  end

  def test_superseded_selection_is_not_applied
    result = compare
    previous = @ledger.receipts.last
    @ledger.record(tool: previous.tool, target: previous.target, before: previous.before,
                   after: previous.after, ok: false, output: previous.output)
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    applied = view.apply_visual_candidate(receipt_id: result.fetch(:receipt), scope: [PAGE], tools: tools)
    assert_includes applied.fetch(:reason), "superseded candidate selection"
    assert_empty @ledger.writes
    assert_equal @original, File.read(File.join(@dir, PAGE))
  end

  def test_apply_refuses_stale_control_before_any_write
    result = compare
    File.write(File.join(@dir, PAGE), page(3))
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    applied = view.apply_visual_candidate(receipt_id: result.fetch(:receipt), scope: [PAGE], tools: tools)
    assert_includes applied.fetch(:reason), "stale candidate control"
    assert_empty @ledger.writes
    assert_equal page(3), File.read(File.join(@dir, PAGE))
  end

  def test_guarded_write_refuses_wrong_preimage
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    response = tools.call("write", { "path" => PAGE, "content" => page(2), "expected_sha256" => "wrong" })
    assert_includes response, "source differs from expected digest"
    assert_empty @ledger.writes
    assert_equal @original, File.read(File.join(@dir, PAGE))
  end

  def test_agent_exposes_comparison_only_for_admitted_visual_scope
    provider = ScriptedProvider.new(say("status: INCONCLUSIVE"), say("status: INCONCLUSIVE"))
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    agent = Master::Agent.new(provider: provider, tools: tools, ledger: @ledger, perception: view, log: quiet_log)
    agent.run("ordinary turn", scope: PAGE)
    agent.run("visual repair", scope: PAGE, visual_scope: [PAGE])
    refute provider.requests.first[:tools].any? { |tool| tool[:name] == "visual_candidates" }
    assert provider.requests.last[:tools].any? { |tool| tool[:name] == "visual_candidates" }
  end
end
