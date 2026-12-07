# frozen_string_literal: true

require_relative "helper"
require "zlib"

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

  def view(reviewers: @reviewers, editor: @editor)
    Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
      model: editor, runner: @runner, log: quiet_log, reviewers: reviewers)
  end

  def compare(alternatives = @alternatives, scope: [PAGE], **options)
    view(**options).compare_candidates(page: PAGE, alternatives: alternatives, scope: scope)
  end

  def test_control_and_all_alternatives_are_rendered_before_selection
    result = compare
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
    assert_equal 4, @editor.requests.first[:history].first.fetch(:image_pngs).size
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
    assert_includes compare(@alternatives.first(2)).fetch(:reason), "10–50"
    assert_empty @captures
  end

  def test_editor_cannot_select_rejected_candidate
    editor = ScriptedProvider.new(say(JSON.generate(selected: "c1", reason: "fixture invalid choice")))
    assert_includes compare(editor: editor).fetch(:reason), "invalid rendered candidate selection"
    refute @ledger.receipts.last.ok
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
