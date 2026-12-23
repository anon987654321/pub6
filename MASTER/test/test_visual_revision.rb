# frozen_string_literal: true

require_relative "helper"

class TestVisualRevision < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    git_repo(@dir)
    File.write(File.join(@dir, "page.html"), '<!doctype html><html lang="en"><p>Original</p></html>')
    File.write(File.join(@dir, "Rakefile"), "task(:test) { puts 'fixture check' }\n")
    commit_all(@dir)
    @ledger = Master::Ledger.new
    @tools = Master::Tools.new(root: @dir, ledger: @ledger)
  end

  def teardown = FileUtils.rm_r(@dir)

  # Fixture feedback exercises the repair lifecycle, not a live model or render.
  class VisualFixture
    attr_reader :captures

    def initialize(root, status)
      @root, @status = root, status
      @captures = []
    end

    def review_pages(_files)
      source = File.read(File.join(@root, "page.html"))
      @captures << source unless @captures.include?(source)
      status = source.include?("Revised") ? "PASS" : @status
      observation = { observations: ["fixture visible defect"],
                      critique_proposals: { o1: { observation: "fixture visible defect", proposals: %w[remove correct reuse] } } }
      { "page.html" => { status: status, views: [observation] } }
    end

    def unresolved(files, reviews)
      files.reject { |path| reviews.fetch(path).fetch(:status) == "PASS" }
    end
  end

  def repair(provider, view)
    council = Master::Agent::SPECIALISTS.to_h do |role|
      model = ScriptedProvider.new(say(JSON.generate(decision: "KEEP", reason: "fixture",
                                                     acceptance: { criterion: "the owner suite passes with the change", check: "test_run" })))
      model.define_singleton_method(:label) { "local:#{role}" }
      [role, model]
    end
    agent = -> { Master::Agent.new(provider: provider, tools: @tools, ledger: @ledger, log: quiet_log) }
    Master::Fix.new(root: @dir, tools: @tools, ledger: @ledger, agent: agent,
                    perception: view, council: council, log: quiet_log).run(["page.html"])
  end

  def read_steps
    [act(call("read", { "path" => "page.html" })), say("Reviewed.\n\nstatus: PASS")]
  end

  def test_observed_defect_drives_revision_and_fresh_acceptance
    view = VisualFixture.new(@dir, "FAIL")
    provider = ScriptedProvider.new(
      *read_steps,
      act(call("read", { "path" => "page.html" })),
      act(call("edit", { "path" => "page.html", "old" => "Original", "new" => "Revised" })),
      act(call("read", { "path" => "page.html" })),
      say("integration: page.html owns its copy; direct correction.\n\nstatus: INCONCLUSIVE"),
      act(call("read", { "path" => "page.html" })),
      say("integration: page.html owns its copy; direct correction.\n\nReviewed.\n\nstatus: PASS")
    )
    outcome = repair(provider, view)
    assert_equal "PASS", outcome.status, outcome.reason
    assert_equal 2, view.captures.size
    assert_includes File.read(File.join(@dir, "page.html")), "Revised"
    assert provider.requests.any? { |request| request[:history].any? { |entry| entry[:text].to_s.include?("preceding visual gate") && entry[:text].to_s.include?("critique_proposals") && entry[:text].to_s.include?("visual_candidates") } }
  end

  def test_unchanged_visual_rejection_stops_without_repeated_revision
    view = VisualFixture.new(@dir, "FAIL")
    provider = ScriptedProvider.new(*read_steps, *read_steps)
    outcome = repair(provider, view)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "no revised surface"
    assert_equal 4, provider.requests.size
    assert_equal 1, view.captures.size
  end

  def test_missing_evidence_does_not_trigger_speculative_repair
    view = VisualFixture.new(@dir, "INCONCLUSIVE")
    provider = ScriptedProvider.new(*read_steps)
    outcome = repair(provider, view)
    assert_equal "INCONCLUSIVE", outcome.status
    assert_includes outcome.reason, "rendered or listening evidence unavailable"
    assert_equal 2, provider.requests.size
  end
end
