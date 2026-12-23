# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/research"

class TestResearch < Minitest::Test
  include TestHelpers

  def setup
    @ledger = Master::Ledger.new
    @io = StringIO.new
    @seen = []
  end

  def search(args, body, env: {}, code: "200", **options)
    type = code == "200" ? Net::HTTPOK : Net::HTTPForbidden
    request = lambda do |uri, outgoing|
      @seen << [uri, outgoing]
      response = type.new("1.1", code, "fixture")
      response.define_singleton_method(:body) { body }
      response
    end
    Master::Research.new(env: env, io: @io, ledger: @ledger, request: request, **options).run(args)
  end

  def test_github_metadata_is_observed_without_execution
    body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo", description: "untrusted", stargazers_count: 12}])
    assert_equal "PASS", search(%w[github ruby], body).status
    assert_equal "api.github.com", @seen.first.first.host
    assert_includes URI.decode_www_form(@seen.first.first.query).to_h.fetch("q"), "is:public"
    evidence = JSON.parse(@ledger.receipts.last.output)
    assert_equal Digest::SHA256.hexdigest(body), evidence.fetch("sha256")
    assert_equal "example/repo", evidence.fetch("entries").first.fetch("full_name")
  end

  def test_arxiv_and_codepen_feeds_are_metadata
    atom = '<feed xmlns="http://www.w3.org/2005/Atom"><entry><id>https://arxiv.org/abs/2601.00001</id><title>Example paper</title></entry></feed>'
    rss = '<rss><channel><item><title>Example pen</title><link>https://codepen.io/example/pen/abc</link></item></channel></rss>'
    assert_equal "PASS", search(%w[arxiv inference], atom).status
    assert_equal "PASS", search(%w[codepen], rss).status
    assert_equal %w[export.arxiv.org codepen.io], @seen.map { |uri, _| uri.host }
  end

  def test_huggingface_and_missing_evidence
    assert_equal "PASS", search(%w[huggingface gguf], '[{"id":"example/model","sha":"abc"}]').status
    assert_equal "INCONCLUSIVE", search(%w[huggingface gguf], "[]").status
    assert_equal "INCONCLUSIVE", search(%w[github ruby], '{"incomplete_results":true}').status
    assert_equal "INCONCLUSIVE", search(%w[codepen], "<html/>").status
    assert_equal "INCONCLUSIVE", search(%w[arxiv ruby], '<!DOCTYPE feed><feed/>').status
    assert_equal "INCONCLUSIVE", search(%w[github ruby], "{}", code: "403").status
  end

  def test_claim_inventory_is_cumulative_and_never_certifies_physics
    Dir.mktmpdir do |dir|
      path = File.join(dir, "claims.json")
      evidence = { "flight_scaling_gap" => { source: "fixture", reviewer: "reviewer", finding: "declared" } }
      row = { claim_id: "example", source: "fixture", claim: "hypothesis", adversarial_finding: "thermal drift",
              next_test: "null test", evidence: evidence }
      File.write(path, JSON.generate(schema: 1, claims: [row]))
      assert_equal "INCONCLUSIVE", search(["claims", path], "").status
      assert_empty @seen
      report = JSON.parse(@ledger.receipts.last.output)
      claim = report.fetch("claims").first
      assert_nil claim.fetch("declared_level")
      assert_includes claim.fetch("missing_evidence"), "derivation"
      assert_equal "INCONCLUSIVE", claim.fetch("status")
      Master::Research::CLAIM_LEVELS.fetch("L0").each { |key| evidence[key] = evidence.values.first }
      File.write(path, JSON.generate(schema: 1, claims: [row]))
      assert_equal "INCONCLUSIVE", search(["claims", path], "").status
      assert_equal "L0", JSON.parse(@ledger.receipts.last.output).fetch("claims").first.fetch("declared_level")
      File.write(path, JSON.generate(schema: 1, claims: [row, row]))
      assert_includes search(["claims", path], "").reason, "duplicate claim id"
    end
  end

  def test_history_survives_instances_without_contacting_sources
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checkout")
      Dir.mkdir(root)
      options = { history_dir: File.join(dir, "history"), root: root }
      body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo", description: "Ruby research"}])
      assert_equal "PASS", search(%w[github ruby], body, **options).status
      assert_equal 1, @seen.size
      @io.truncate(0)
      @io.rewind
      assert_equal "PASS", search(%w[history RUBY], "", **options).status
      assert_equal 1, @seen.size
      report = JSON.parse(@io.string)
      assert_equal true, report.fetch("historical")
      assert_equal Digest::SHA256.hexdigest(body), report.fetch("entries").first.fetch("sha256")
      assert_equal "INCONCLUSIVE", search(%w[history missing], "", **options).status
      assert_equal 0o600, File.stat(File.join(options[:history_dir], "observations.jsonl")).mode & 0o777
    end
  end

  def test_history_refuses_checkout_and_symlink_storage
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checkout")
      Dir.mkdir(root)
      inside = File.join(root, "history")
      assert_equal "INCONCLUSIVE", search(%w[history], "", root: root, history_dir: inside).status
      refute File.exist?(inside)
      external = File.join(dir, "external")
      Dir.mkdir(external, 0o700)
      File.symlink(external, File.join(dir, "link"))
      assert_equal "INCONCLUSIVE", search(%w[history], "", root: root, history_dir: File.join(dir, "link")).status
      assert_empty @seen
    end
  end

  def test_history_refuses_corrupt_or_linked_observations
    Dir.mktmpdir do |dir|
      path = File.join(dir, "observations.jsonl")
      File.write(path, "{broken", perm: 0o600)
      assert_equal "INCONCLUSIVE", search(%w[history], "", history_dir: dir).status
      File.unlink(path)
      File.symlink("/dev/null", path)
      assert_equal "INCONCLUSIVE", search(%w[history], "", history_dir: dir).status
      assert_empty @seen
    end
  end

  def test_refusals_do_not_contact_sources
    assert_equal "REFUSED", search(%w[github ruby], "", env: {"MASTER_PRODUCTION" => "1"}).status
    assert_equal "REFUSED", search(["github", "/private/source.rb"], "").status
    assert_equal "REFUSED", search(["https://localhost", "ruby"], "").status
    assert_empty @seen
  end

  def test_negative_result_records_no_entries_without_source_binding
    body = JSON.generate(incomplete_results: false, items: [])
    result = search(%w[github ruby], body)
    assert_equal "INCONCLUSIVE", result.status
    evidence = JSON.parse(@ledger.receipts.last.output)
    assert_equal true, evidence.fetch("negative_result")
    assert_equal "negative result: no entries matched", result.reason.split("; ").last
    assert evidence.key?("self_critique")
    assert_includes evidence.fetch("self_critique").fetch("limitations"), "no source metadata matched the query"
    refute evidence.fetch("self_critique").fetch("generalizable_lesson")
  end

  def test_positive_result_self_critique_limits_generalization
    body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo", description: "untrusted"}])
    result = search(%w[github ruby], body)
    assert_equal "PASS", result.status
    evidence = JSON.parse(@ledger.receipts.last.output)
    refute evidence.key?("negative_result")
    assert evidence.key?("self_critique")
    assert_includes evidence.fetch("self_critique").fetch("limitations"), "public metadata is discovery only; claims and rights unverified"
    assert_includes evidence.fetch("self_critique").fetch("limitations"), "single source github cannot establish generalizability"
    refute evidence.fetch("self_critique").fetch("generalizable_lesson").empty?
  end

  def checkout
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checkout")
      Dir.mkdir(root)
      git_repo(root)
      File.write(File.join(root, "a.rb"), "x = 1\n")
      commit_all(root)
      yield root, File.join(dir, "state")
    end
  end

  def metadata(body, interrupt: false)
    lambda do |_uri, _outgoing|
      raise Interrupt if interrupt

      response = Net::HTTPOK.new("1.1", "200", "fixture")
      response.define_singleton_method(:body) { body }
      response
    end
  end

  def test_a_discovery_records_its_durable_phases
    checkout do |root, state|
      journal = Master::RepairJournal.new(root: root, base: state, mission_type: "research")
      body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo"}])
      research = Master::Research.new(env: {}, io: @io, request: metadata(body))
      result = research.run_journaled(journal, %w[github ruby])

      assert_equal "PASS", result.status
      current = Master::RepairJournal.current(base: state, mission_type: "research")
      assert_equal "finished", current.fetch("phase")
      assert_equal %w[started admitted retrieved finished], Master::MissionChain.visited(current)
      assert_nil Master::MissionChain.unsupported_claim(current)
    end
  end

  def test_an_interrupted_discovery_names_its_phase_and_resumes_at_the_same_revision
    checkout do |root, state|
      journal = Master::RepairJournal.new(root: root, base: state, mission_type: "research")
      body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo"}])
      research = Master::Research.new(env: {}, io: @io, request: metadata(body, interrupt: true))
      assert_raises(Interrupt) { research.run_journaled(journal, %w[github ruby]) }

      stopped = Master::RepairJournal.current(base: state, mission_type: "research")
      assert_equal "interrupted", stopped.fetch("phase")
      assert_equal "admitted", stopped.fetch("interrupted_phase")

      resumed = Master::Research.new(env: {}, io: @io, request: metadata(body)).run_journaled(journal, %w[github ruby])
      assert_equal "PASS", resumed.status
      current = Master::RepairJournal.current(base: state, mission_type: "research")
      assert_equal({ from: "admitted", action: "operator_interrupt" }, Master::MissionChain.resume_point(current))
      assert_equal 1, current.fetch("phase_history").count { |row| row["to"] == "started" }
    end
  end

  def test_a_finished_discovery_starts_a_new_mission_and_keeps_the_old
    checkout do |root, state|
      journal = Master::RepairJournal.new(root: root, base: state, mission_type: "research")
      body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo"}])
      research = Master::Research.new(env: {}, io: @io, request: metadata(body))
      research.run_journaled(journal, %w[github ruby])
      first, = Master::RepairJournal.current_record(base: state, mission_type: "research")
      research.run_journaled(journal, %w[huggingface gguf])
      second, = Master::RepairJournal.current_record(base: state, mission_type: "research")

      refute_equal first, second
      assert File.directory?(File.join(state, "research", first))
    end
  end

  def test_status_reports_the_current_research_mission
    checkout do |root, state|
      journal = Master::RepairJournal.new(root: root, base: state, mission_type: "research")
      body = JSON.generate(incomplete_results: false, items: [{full_name: "example/repo"}])
      Master::Research.new(env: {}, io: @io, request: metadata(body)).run_journaled(journal, %w[github ruby])

      out = StringIO.new
      Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root, state_dir: state).status

      assert_includes out.string, "research0: last research PASS at"
    end
  end

  def discovery(root, overrides = {})
    row = { "source" => "https://api.github.com/search/repositories", "sha256" => "a" * 64,
            "generalizable_lesson" => "reuse the registry observation class",
            "proof" => { "command" => "ruby MASTER/test/test_agent.rb", "exit" => 0,
                         "revision" => Open3.capture2("git", "-C", root, "rev-parse", "HEAD").first.strip,
                         "observed" => "53 runs, 508 assertions, 0 failures" } }.merge(overrides)
    path = File.join(root, "discovery.json")
    File.write(path, JSON.generate(row))
    path
  end

  def test_a_lesson_is_adopted_only_with_a_proof_at_this_revision
    checkout do |root, _state|
      research = Master::Research.new(env: {}, io: @io, ledger: @ledger, root: root)
      result = research.run(["adopt", discovery(root)])

      assert_equal "PASS", result.status
      record = JSON.parse(@ledger.receipts.last.output)
      assert_equal true, record.fetch("adopted")
      assert_empty record.fetch("gaps")
      assert_equal Digest::SHA256.hexdigest(File.binread(discovery(root))), record.fetch("sha256")
      assert_includes result.reason, "generalization unverified"
    end
  end

  def test_an_unproven_or_foreign_lesson_is_not_adopted
    checkout do |root, _state|
      research = Master::Research.new(env: {}, io: @io, ledger: @ledger, root: root)
      cases = {
        "no proof" => { "proof" => nil },
        "proof did not pass" => { "proof" => { "command" => "ruby x.rb", "exit" => 1,
                                               "revision" => "a" * 40, "observed" => "1 failure" } },
        "proof is from another revision" => { "proof" => { "command" => "ruby x.rb", "exit" => 0,
                                                           "revision" => "b" * 40, "observed" => "ok" } },
        "no generalizable lesson" => { "generalizable_lesson" => " " }
      }
      cases.each do |gap, overrides|
        result = research.run(["adopt", discovery(root, overrides)])
        assert_equal "INCONCLUSIVE", result.status, gap
        assert_includes result.reason, gap
        refute JSON.parse(@ledger.receipts.last.output).fetch("adopted"), gap
      end
    end
  end

  def test_a_discovery_without_a_source_binding_is_refused
    checkout do |root, _state|
      path = discovery(root, "source" => "ftp://example.invalid/x")
      result = Master::Research.new(env: {}, io: @io, ledger: @ledger, root: root).run(["adopt", path])

      assert_equal "INCONCLUSIVE", result.status
      assert_includes result.reason, "needs an http source"
    end
  end
  # The owner records exactly the evidence class it can support, and the
  # self-critique says what would overturn the reading. Neither is adoption.
  def test_evidence_is_bound_to_its_declared_class_and_names_a_falsifier
    search(%w[github ruby], JSON.generate(incomplete_results: false, items: []))
    evidence = JSON.parse(@io.string)
    declared = evidence.fetch("evidence_class")
    assert_equal Master::Research::EVIDENCE_CLASS, declared
    Master::Council::EVIDENCE_CLASSES.fetch(declared).fetch("requires").each do |key|
      assert evidence.key?(key), "missing #{key}"
    end
    assert_equal true, evidence.fetch("negative_result")
    critique = evidence.fetch("self_critique")
    assert_includes critique.fetch("falsifier"), "github"
    assert_match(/\Anone;/, critique.fetch("adoption"))
    assert_nil critique.fetch("generalizable_lesson")
  end
end

