# frozen_string_literal: true

require "stringio"
require_relative "helper"

class TestCouncil < Minitest::Test
  include TestHelpers
  def test_trym_uses_six_musical_lenses_and_engineering
    names = Master::Council.repair_personas("STUDIO/dilla/dilla.html")
    ["Röyksopp Production Lens", "J Dilla Theorist", "Flying Lotus Production Lens",
     "HATE Podcast Curation Lens", "Warp Records A&R Lens", "Brainfeeder A&R Lens",
     "Sound Engineer", "Sound Designer"].each { |name| assert_includes names, name }
    assert_empty names - Master::Council::PERSONAS.keys
    assert_equal names.uniq, names
  end

  # The default roster is the three core seats, the task's domain seats, and
  # every researched default seat. The producers sit in that last group, so they
  # are present whatever the task is: their charges are about reuse, layering
  # and timing, which are not music-only questions.
  def test_the_default_roster_seats_the_producers_for_any_task
    ["RAILS/brgen", "OPENBSD/relayd", "BIZ/plan"].each do |task|
      names = Master::Council.repair_personas(task)

      ["J Dilla Theorist", "Flying Lotus Production Lens", "Madlib Production Lens"].each do |producer|
        assert_includes names, producer, "#{task} should seat #{producer}"
      end
    end
  end

  # A working set, not a shelf: nineteen seats by default, the whole researched
  # list on request. The bench is the part that always speaks.
  def test_the_default_roster_is_a_working_set
    names = Master::Council.repair_personas("BIZ/plan")

    assert_operator names.size, :<=, 20
    Master::Council::BENCH.each { |seat| assert_includes names, seat }
  end

  def test_the_whole_shelf_is_one_variable_away
    old = ENV["MASTER_COUNCIL_BENCH"]
    ENV["MASTER_COUNCIL_BENCH"] = "all"

    names = Master::Council.repair_personas("BIZ/plan")
    assert_equal Master::Council::PERSONAS.keys.sort, names.sort
    seated = names & Master::Council::DEFAULT_PERSONAS.keys

    assert_operator names.size, :>, 60
    assert_equal Master::Council::DEFAULT_PERSONAS.keys.sort, seated.sort
  ensure
    ENV["MASTER_COUNCIL_BENCH"] = old
  end

  def test_every_default_seat_names_a_public_source
    Master::Council::DEFAULT_PERSONAS.each do |name, reference|
      assert reference.fetch("source").start_with?("https://"), "#{name} needs an https source"
      refute_empty reference.fetch("prompt"), "#{name} needs a charge"
    end
  end

  def test_roster_names_every_persona_with_a_voice
    names = Master::Council::PERSONAS.keys
    registered = Master::Council::ROSTER.fetch("personas").map { |entry| entry.fetch("name") }
    assert_equal (registered | Master::Council::DEFAULT_PERSONAS.keys).sort, names.sort
    assert_includes names, "Pixel Surgeon"
    assert_includes names, "Whole-Picture Art Director"
    assert_includes names, "J Dilla Theorist"
    assert_includes names, "Johann Sebastian Bach Theorist"
    assert_equal names.sort, Master::Council::VOICE_PROFILES.keys.sort
  end

  def roster_seats(calls)
    3.times.to_h do |i|
      model = Object.new
      model.define_singleton_method(:label) { "fixture:#{i}" }
      model.define_singleton_method(:chat) do |**request|
        calls << request
        { text: JSON.generate(observation: "observation #{calls.size}", proposals: %w[delete correct reuse]), calls: [] }
      end
      [i, model]
    end
  end

  def test_a_seat_deadline_is_opt_in_and_bounded
    previous = ENV.delete("MASTER_COUNCIL_DEADLINE")
    assert_nil Master::Council.council_expires

    ENV["MASTER_COUNCIL_DEADLINE"] = "soon"
    assert_nil Master::Council.council_expires

    ENV["MASTER_COUNCIL_DEADLINE"] = "0.05"
    expires = Master::Council.council_expires
    assert_in_delta Process.clock_gettime(Process::CLOCK_MONOTONIC) + 0.05, expires, 0.02
    assert_raises(Master::Council::RosterDeadline) { Master::Council.within_deadline(expires) { sleep 0.2 } }
    assert_equal :answered, Master::Council.within_deadline(nil) { :answered }
  ensure
    ENV["MASTER_COUNCIL_DEADLINE"] = previous
  end

  def test_one_model_on_many_personas_is_not_a_quorum
    ledger = Master::Ledger.new
    review = Master::Council.roster_review(task: "Review layout",
                                           specialists: { only: roster_seats([]).fetch(0) },
                                           constitution: Master::Constitution.load, ledger: ledger,
                                           names: %w[Skeptic Architect Pragmatist])

    assert review.fetch(:complete)
    refute review.fetch(:quorum)
    assert_equal 1, review.fetch(:distinct_models)
    requested = JSON.parse(ledger.receipts.first.output)
    assert_equal false, requested.fetch("quorum")
  end

  def test_separately_configured_models_meet_the_quorum
    ledger = Master::Ledger.new
    seats = roster_seats([])
    review = Master::Council.roster_review(task: "Review layout",
                                           specialists: { first: seats.fetch(0), second: seats.fetch(1) },
                                           constitution: Master::Constitution.load, ledger: ledger,
                                           names: %w[Skeptic Architect])

    assert review.fetch(:quorum)
    assert_equal 2, review.fetch(:distinct_models)
    assert_equal true, JSON.parse(ledger.receipts.first.output).fetch("quorum")
  end

  def test_full_roster_records_every_persona_and_real_peer_response
    names = Master::Council::PERSONAS.keys
    calls = []
    seats = roster_seats(calls)
    ledger = Master::Ledger.new
    roster = Master::Council.roster_review(task: "Review layout", specialists: seats,
                                           constitution: Master::Constitution.load, ledger: ledger, names: names)
    assert roster.fetch(:complete)
    assert_equal names, roster.fetch(:proposals).keys
    assert_equal names, roster.fetch(:critiques).first.keys
    assert_equal names, roster.fetch(:critique_proposals).keys
    assert roster.fetch(:critique_proposals).values.all? { |entries| entries.values == [%w[delete correct reuse]] }
    assert_equal 3, roster.fetch(:distinct_models)
    assert_equal 2 * names.size, calls.size
    assert_equal 1 + 2 * names.size, ledger.receipts.size
    assert calls.all? { |request| request.fetch(:tools).empty? }
    names.each_with_index do |name, i|
      assert_persona_exchange(roster, name, calls.fetch(i), calls.fetch(i + names.size))
    end
    assert_roster_chats(ledger, calls)
  end

  def assert_roster_chats(ledger, calls)
    # Every persona stage publishes its verbatim chat log with the parsed text.
    stages = ledger.receipts.select { |receipt| receipt.tool == "council_stage" }[1..]
    assert_equal calls.size, stages.size
    stages.zip(calls).each do |receipt, request|
      chat = JSON.parse(receipt.output).fetch("chat")
      assert_equal request.fetch(:system), chat.fetch("system")
      assert_equal request.fetch(:history).first.fetch(:text), chat.fetch("prompt")
      assert_includes chat.fetch("reply"), "observation"
      assert chat.fetch("model").start_with?("fixture:")
    end
  end

  # The persona speaks first in its own voice, then answers one real peer
  # observation from a different model seat.
  def assert_persona_exchange(roster, name, first, second)
    peer = roster.fetch(:critiques).first.fetch(name).keys.fetch(0)
    refute_equal name, peer
    refute_equal roster.fetch(:specialists).fetch(name), roster.fetch(:specialists).fetch(peer)
    assert_includes first.fetch(:system), name
    assert_includes first.fetch(:system), "Challenge the strongest alternative"
    assert_includes first.fetch(:system), "Never fill a defect quota"
    assert_includes first.fetch(:system), "Speak like colleagues talking in a room"
    assert_includes second.fetch(:system), "Respond to the actual peer point"
    assert_includes first.fetch(:system), "Never invent personal experience or pretend to be human"
    refute_includes first.fetch(:history).first.fetch(:text), "recorded peer observation"
    assert_includes second.fetch(:history).first.fetch(:text), roster.fetch(:proposals).fetch(peer).first
  end

  def test_rails_product_specialists_take_precedence_over_incidental_keywords
    { "amber/app/views/outfits/show.html.erb" => "Fashion Editor",
      "brgen/marketplace/checkout" => "User Advocate", "brgen/radio/player" => "Sound Engineer",
      "brgen/maps/places" => "Urban Planner", "bsdports/search" => "Data Steward",
      "master/face" => "Cinematographer", "__shared/forms" => "Web Designer" }.each do |path, role|
      names = Master::Council.repair_personas("RAILS/#{path} with photography and music")
      assert_includes names, role
      assert_includes names, "Accessibility"
      assert_empty names - Master::Council::PERSONAS.keys
    end
  end

  def test_automatic_persona_review_is_bounded_and_domain_specific
    names = Master::Council.repair_personas("RAILS/brgen screenshot")
    assert_equal names.uniq, names
    assert_empty Master::Council::BENCH - names
    assert_includes names, "Typographer"
    assert_empty names - Master::Council::PERSONAS.keys
    refute_equal names, Master::Council.repair_personas("STUDIO/dilla audio")
  end

  def test_each_automatic_roster_names_registered_personas
    ["STUDIO/dilla/dilla.html", "STUDIO/dilla audio", "STUDIO/photo/postpro",
     "RAILS/brgen", "OPENBSD/pf.conf", "BIZ/fetat", "general repair"].each do |task|
      names = Master::Council.repair_personas(task)
      assert_empty names - Master::Council::PERSONAS.keys, task
      assert_equal names.uniq, names, task
    end
  end

  # The pop-culture icons are gone. Each duty they carried is still seated, on a
  # body of work rather than a character: subtraction (Ruthless Editor), small
  # reversible change (Pragmatist), verified versus compiled (Theo de Raadt) and
  # inference from evidence (Investigative Journalist).
  def test_master_tree_roster_seats_discipline_not_characters
    names = Master::Council.repair_personas("council critique session over MASTER")

    ["Architect", "Skeptic", "Maintainer", "Reliability", "Ruthless Editor",
     "Pragmatist", "Theo de Raadt", "Investigative Journalist"].each do |seat|
      assert_includes names, seat
    end
    ["Spock", "Sherlock Holmes", "HAL 9000", "Marie Kondo", "Gordon Ramsay", "Yoda"].each do |icon|
      refute_includes Master::Council::PERSONAS.keys, icon, "#{icon} is a character, not a seat"
    end
    assert_empty names - Master::Council::PERSONAS.keys
    assert_equal names.uniq, names
  end

  def test_advisory_failure_retains_observation_and_reports_inconclusive
    calls = 0
    model = Object.new
    model.define_singleton_method(:label) { "fixture:advisory" }
    model.define_singleton_method(:chat) do |**_request|
      calls += 1
      raise Master::Provider::Error, "fixture unavailable" if calls > 1

      { text: JSON.generate(observation: "observed"), calls: [] }
    end
    ledger = Master::Ledger.new
    review = Master::Council.roster_review(task: "Review layout", specialists: { first: model },
                                           constitution: Master::Constitution.load, ledger: ledger)
    refute review.fetch(:complete)
    assert_equal "fixture unavailable", review.fetch(:reason)
    assert_equal 1, review.fetch(:proposals).size
    assert_equal 2, calls
    assert_equal "persona review incomplete", JSON.parse(ledger.receipts.last.output).fetch("stage")
  end

  def test_a_failed_seat_is_named_before_the_review_stops
    good = roster_seats([]).fetch(0)
    bad = Object.new
    bad.define_singleton_method(:label) { "fixture:bad" }
    bad.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "seat unavailable" }
    ledger = Master::Ledger.new

    review = Master::Council.roster_review(task: "Review layout", specialists: { a: bad, b: good },
                                           constitution: Master::Constitution.load, ledger: ledger,
                                           names: %w[Skeptic Architect])

    refute review.fetch(:complete)
    assert_equal ["Skeptic"], review.fetch(:failed)
    stages = ledger.receipts.map { |receipt| JSON.parse(receipt.output) }
    failure = stages.find { |stage| stage["stage"] == "persona proposal failed" }
    assert_equal ["Skeptic"], failure.fetch("specialists").keys
    assert_equal "fixture:bad", failure.fetch("specialists").fetch("Skeptic")
    assert_equal "INCONCLUSIVE", failure.fetch("status")
    assert_equal "Error", failure.fetch("failure_class")
    assert_equal "seat unavailable", failure.fetch("reason")
    incomplete = stages.last
    assert_equal "persona review incomplete", incomplete.fetch("stage")
    assert_equal ["Skeptic"], incomplete.fetch("failed")
  end

  def test_advisory_deadline_preserves_inconclusive_receipt
    model = Object.new
    model.define_singleton_method(:label) { "fixture:slow" }
    model.define_singleton_method(:chat) { |**_request| sleep 2 }
    ledger = Master::Ledger.new
    review = Master::Council.roster_review(task: "Review layout", specialists: { first: model },
                                           constitution: Master::Constitution.load, ledger: ledger, deadline: 0.05)
    refute review.fetch(:complete)
    assert_includes review.fetch(:reason), "deadline reached"
    assert_empty review.fetch(:proposals)
    assert_equal ["Architect"], review.fetch(:failed)
    failed = ledger.receipts.map { |receipt| JSON.parse(receipt.output) }
    assert_equal "RosterDeadline", failed.find { |stage| stage["stage"] == "persona proposal failed" }.fetch("failure_class")
    assert_equal "INCONCLUSIVE", JSON.parse(ledger.receipts.last.output).fetch("status")
  end

  def test_ballot_deadline_reads_operator_seconds_and_refuses_noise
    assert_nil Master::Council.ballot_deadline({})
    assert_equal 1.5, Master::Council.ballot_deadline({ "MASTER_COUNCIL_DEADLINE" => "1.5" })
    assert_equal 30.0, Master::Council.ballot_deadline({ "MASTER_COUNCIL_DEADLINE" => " 30 " })
    [nil, "abc", "-3", "0", "1e3", "0.0.1", "soon"].each do |noise|
      assert_nil Master::Council.ballot_deadline("MASTER_COUNCIL_DEADLINE" => noise), "refuses #{noise.inspect}"
    end
  end

  def test_advisory_expiry_during_persist_does_not_reuse_receipt_id
    Dir.mktmpdir do |dir|
      ledger = Master::Ledger.new(dir: dir)
      ledger.define_singleton_method(:append_receipt) do |**fields|
        receipt = super(**fields)
        sleep 0.1 if receipt.id == "r2"
        receipt
      end
      model = Object.new
      model.define_singleton_method(:label) { "fixture:fast" }
      model.define_singleton_method(:chat) do |**_request|
        { text: JSON.generate(observation: "observed"), calls: [] }
      end
      review = Master::Council.roster_review(task: "Review layout", specialists: { first: model },
        constitution: Master::Constitution.load, ledger: ledger, deadline: 0.05)
      refute review.fetch(:complete)
      assert_equal 1, review.fetch(:proposals).size
      reopened = Master::Ledger.new(dir: dir, read_only: true)
      assert_equal %w[r1 r2 r3 r4], reopened.receipts.map(&:id)
      failure = JSON.parse(reopened.receipts[-2].output)
      assert_match(/failed\z/, failure.fetch("stage"))
      assert_equal "RosterDeadline", failure.fetch("failure_class")
      assert_equal "INCONCLUSIVE", JSON.parse(reopened.receipts.last.output).fetch("status")
    end
  end

  def test_reciprocal_rounds_exclude_self_and_preserve_independent_observations
    members = { "a" => 1, "b" => 2, "c" => 3 }
    calls = []
    rounds = Master::Council.stub(:parallel?, false) do
      Master::Council.reciprocal(members) do |role, value, peers|
        calls << [role, peers]
        peers ? peers.values.sum : value
      end
    end
    assert_equal members, rounds.fetch(:first)
    assert_equal({ "a" => 5, "b" => 4, "c" => 3 }, rounds.fetch(:final))
    assert_equal [["a", nil], ["b", nil], ["c", nil],
                  ["a", { "b" => 2, "c" => 3 }],
                  ["b", { "a" => 1, "c" => 3 }],
                  ["c", { "a" => 1, "b" => 2 }]], calls
  end

  def test_observation_preserves_order_and_serial_default
    members = { "a" => 1, "b" => 2, "c" => 3 }
    thread = Thread.current
    serial = Master::Council.observe(members, parallel: false) do |role, value|
      assert_same thread, Thread.current
      [role, value]
    end
    assert_equal members, serial
    entered = Queue.new
    release = Queue.new
    coordinator = Thread.new do
      Master::Council.observe(members, parallel: true) do |role, value|
        entered << role
        release.pop
        [role, value]
      end
    end
    begin
      assert_equal members.keys.sort, Timeout.timeout(5) { 3.times.map { entered.pop }.sort }
    ensure
      3.times { release << true }
      coordinator.join
    end
    assert_equal members.to_a, coordinator.value.to_a
  end

  def test_parallel_observation_waits_for_all_workers_on_error
    members = { "a" => 1, "b" => 2, "c" => 3 }
    completed = Queue.new
    assert_raises(Master::Provider::Error) do
      Master::Council.observe(members, parallel: true) do |role, value|
        raise Master::Provider::Error, "unavailable" if role == "a"

        completed << role
        [role, value]
      end
    end
    assert_equal %w[b c], 2.times.map { completed.pop }.sort
  end

  def test_parallel_policy_requires_distinct_models_and_explicit_enablement
    members = reviewers("KEEP", "KEEP", "KEEP")
    assert Master::Council.parallel?(members, enabled: true)
    refute Master::Council.parallel?(members, enabled: false)
    duplicate = members.transform_values { members.values.first }
    refute Master::Council.parallel?(duplicate, enabled: true)
    refute Master::Council.parallel?(members.to_a.first(2), enabled: true)
  end

  def test_candidate_veto_and_missing_evidence
    candidates = Master::Council.candidates("architect" => ["first", "second", "third"])
    ballots = {
      "architect" => votes("KEEP", "KEEP", "KEEP"),
      "designer" => votes("KEEP", "KEEP", "INCONCLUSIVE"),
      "reliability" => votes("INCONCLUSIVE", "REJECT", "INCONCLUSIVE")
    }
    assert_equal ["c1"], Master::Council.shortlist(candidates, ballots)
  end

  def test_critique_proposals_require_three_distinct_nonempty_options
    assert_equal %w[delete correct reuse], Master::Council.proposal_set(%w[delete correct reuse])
    [%w[delete correct], ["delete", " DELETE ", "reuse"], ["delete", "", "reuse"]].each do |ideas|
      assert_raises(Master::Provider::Error) { Master::Council.proposal_set(ideas) }
    end
    assert_raises(Master::Provider::Error) { Master::Council.critique_exchange('{"c1":{"critique":"risk","proposals":["a","b","c"]}}', %w[c1 c2]) }
  end

  def test_critique_requires_complete_external_candidate_coverage
    ids = %w[c5 c6]
    valid = { "c5" => "Adds an unnecessary dependency", "c6" => "Needs a boundary test" }
    assert_equal valid, Master::Council.parse_critiques(JSON.generate(valid), ids)
    [valid.reject { |id, _| id == "c6" }, valid.merge("c1" => "own candidate"),
     valid.merge("c6" => " "), valid.merge("c6" => true)].each do |invalid|
      assert_raises(Master::Provider::Error) { Master::Council.parse_critiques(JSON.generate(invalid), ids) }
    end
    assert_raises(Master::Provider::Error) { Master::Council.parse_critiques("Looks good", ids) }
  end

  def test_ballot_requires_complete_ids_and_specific_reasons
    valid = votes("KEEP", "INCONCLUSIVE", "REJECT")
    expected = valid.transform_values { |vote| vote.merge("evidence_class" => "none", "evidence_class_status" => "inconclusive_evidence_class") }
    assert_equal expected, Master::Council.parse_votes(JSON.generate(valid), %w[c1 c2 c3])
    assert_equal expected, Master::Council.parse_votes("```json\n#{JSON.generate(valid)}\n```", %w[c1 c2 c3])
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("```json\n{}\n```", %w[c1]) }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("extra\n```json\n#{JSON.generate(valid)}\n```", %w[c1 c2 c3]) }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("{}", %w[c1]) }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes("not JSON", %w[c1]) }
    invalid = { "c1" => { "decision" => "KEEP", "reason" => "" } }
    assert_raises(Master::Provider::Error) { Master::Council.parse_votes(JSON.generate(invalid), %w[c1]) }
  end

  # A ballot may name the assumptions and conclusions it challenges, each
  # with what would decide the question. Valid challenges survive contract
  # validation and qualification; malformed ones are refused, not dropped.
  def test_ballot_challenges_are_validated_and_preserved
    challenges = ["assumes the page renders: a fresh render would decide it"]
    vote = { "decision" => "REJECT", "reason" => "fixture", "challenges" => challenges }
    parsed = Master::Council.parse_votes(JSON.generate("c1" => vote), %w[c1]).fetch("c1")
    assert_equal challenges, parsed.fetch("challenges")
    qualified = Master::Council.qualify_vote(vote, evidence_class: "git_diff_hash", evidence: { "sha256" => "a" * 64 })
    assert_equal challenges, qualified.fetch("challenges")
    assert Master::ReceiptSchema.validate!("ballot", qualified)
    refute Master::Council.qualify_vote({ "decision" => "KEEP", "reason" => "fixture" }).key?("challenges")
    ["a claim", ["", "x"], ["ok", 3], []].each do |bad|
      refute Master::Council.valid_challenges?(bad)
      broken = JSON.generate("c1" => { "decision" => "KEEP", "reason" => "fixture", "challenges" => bad })
      assert_raises(Master::Provider::Error) { Master::Council.parse_votes(broken, %w[c1]) }
    end
    assert Master::Council.valid_challenges?(nil)
    refute Master::Council.valid_vote?(JSON.parse(JSON.generate("decision" => "KEEP", "reason" => "r", "challenges" => "a claim")))
    schema = Master::StructuredOutput.json_schema("ballot")
    assert_equal({ "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => 1 },
                 schema.fetch("properties").fetch("challenges"))
  end

  # The challenge duty is charged in every admission prompt: name the
  # assumption or conclusion, state what would decide it, and never rest a
  # decision on an unverified claim.
  def test_prompts_charge_challenging_unsupported_assumptions
    assert_includes Master::Council.patch_instruction, "Challenge unsupported assumptions and unproven conclusions by name"
    assert_includes Master::Council.patch_instruction, "vote INCONCLUSIVE rather than on unsupported grounds"
    assert_includes Master::Council.ballot_prompt(%w[c1]), "challenges array"
    assert_includes Master::Council.ballot_prompt(%w[c1]), "never rest a decision on an unverified claim"
    assert_includes Master::Council::ROSTER_PROPOSAL_CHARGE, "assumption or conclusion you challenge"
    assert_includes Master::Council::ROSTER_PROPOSAL_CHARGE, "evidence gap, not a defect"
  end

  # A patch ballot that names its challenges carries them through
  # qualification into the receipt record.
  def test_patch_vote_preserves_named_challenges
    model = ScriptedProvider.new(say(JSON.generate(
      decision: "INCONCLUSIVE", reason: "claimed behavior unobserved",
      challenges: ["the diff assumes the page renders: a fresh render decides it"],
      acceptance: { criterion: "a fresh render shows the updated label", check: "visual_compare" }
    )))
    model.define_singleton_method(:label) { "local:challenge" }
    vote, chat = Master::Council.patch_vote("software architect", model, "diff", Master::Constitution.load)
    assert_equal ["the diff assumes the page renders: a fresh render decides it"], vote.fetch("challenges")
    assert_equal "INCONCLUSIVE", vote.fetch("decision")
    assert_equal "git_diff_hash", vote.fetch("evidence_class")
    assert_equal "observed_input", vote.fetch("evidence_class_status")
    assert_equal({ "criterion" => "a fresh render shows the updated label", "check" => "visual_compare" }, vote.fetch("acceptance"))
    assert chat.key?("reply")
  end

  # A patch ballot owes a falsifiable acceptance criterion: criterion plus a
  # check from the runtime's verification vocabulary. A bare or malformed one
  # is refused like any other malformed field, before qualification.
  def test_patch_vote_requires_falsifiable_acceptance
    refusal = ->(ballot) do
      model = ScriptedProvider.new(say(JSON.generate(ballot)))
      model.define_singleton_method(:label) { "local:no-acceptance" }
      assert_raises(Master::Provider::Error) do
        Master::Council.patch_vote("software architect", model, "diff", Master::Constitution.load)
      end
    end
    refusal.call(decision: "KEEP", reason: "fixture reason")
    refusal.call(decision: "KEEP", reason: "fixture reason", acceptance: { criterion: "it works" })
    refusal.call(decision: "KEEP", reason: "fixture reason", acceptance: { criterion: "it works", check: "vibes" })
    refusal.call(decision: "KEEP", reason: "fixture reason", acceptance: "the suite passes")
  end

  # Validated acceptance and claims ride qualification into the receipt
  # record; present-and-invalid is refused, absent stays absent.
  def test_ballot_acceptance_and_claims_are_validated_and_preserved
    acceptance = { "criterion" => "the owner suite passes with the change", "check" => "test_run" }
    claims = [{ "statement" => "the diff renames one helper", "kind" => "observation" },
              { "statement" => "callers now resolve both names", "kind" => "inference" }]
    vote = { "decision" => "KEEP", "reason" => "fixture", "acceptance" => acceptance, "claims" => claims }
    parsed = Master::Council.parse_votes(JSON.generate("c1" => vote), %w[c1]).fetch("c1")
    assert_equal acceptance, parsed.fetch("acceptance")
    assert_equal claims, parsed.fetch("claims")
    qualified = Master::Council.qualify_vote(vote, evidence_class: "test_suite_receipt",
                                                    evidence: { "receipt" => "r1", "tests" => "test_agent", "exit" => 0, "ok" => true, "output_sha256" => "b" * 64 })
    assert_equal acceptance, qualified.fetch("acceptance")
    assert_equal claims, qualified.fetch("claims")
    assert Master::ReceiptSchema.validate!("ballot", qualified)
    refute Master::Council.qualify_vote({ "decision" => "KEEP", "reason" => "fixture" }).key?("acceptance")
    refute Master::Council.qualify_vote({ "decision" => "KEEP", "reason" => "fixture" }).key?("claims")
    [{ "statement" => "x", "kind" => "guess" }, { "statement" => "", "kind" => "observation" },
     "a claim", [], { "statement" => "x" }].each do |bad|
      broken = JSON.generate("c1" => { "decision" => "KEEP", "reason" => "fixture", "claims" => bad })
      assert_raises(Master::Provider::Error) { Master::Council.parse_votes(broken, %w[c1]) }
    end
    refute Master::Council.valid_vote?(JSON.parse(JSON.generate("decision" => "KEEP", "reason" => "r", "acceptance" => { criterion: "x" })))
    schema = Master::StructuredOutput.json_schema("ballot")
    assert_equal Master::StructuredOutput.json_schema("acceptance_criteria"), schema.fetch("properties").fetch("acceptance")
    assert_equal Master::StructuredOutput.json_schema("claim_list"), schema.fetch("properties").fetch("claims")
  end

  # The check vocabulary has one owner: the structured-output contract. The
  # prompts name exactly those checks, so a seat cannot invent a fifth path.
  def test_acceptance_check_vocabulary_has_one_owner
    contract = Master::StructuredOutput::SCHEMA.fetch("contracts").fetch("acceptance_criteria")
    assert_equal %w[test_run law_check visual_compare operator_signoff],
                 contract.fetch("fields").fetch("check").fetch("values")
    assert_equal contract.fetch("fields").fetch("check").fetch("values"), Master::Council::ACCEPTANCE_CHECKS
    assert_includes Master::Council.patch_instruction, "#{Master::Council::ACCEPTANCE_CHECKS.join(', ')}"
    assert_includes Master::Council.ballot_prompt(%w[c1]), "#{Master::Council::ACCEPTANCE_CHECKS.join(', ')}"
  end

  def test_consequential_patch_requires_distinct_reviewers_and_exact_final_content
    with_patch do |path, args|
      ledger = args.fetch(:ledger)
      assert_match(/three separately configured/, Master::Council.review_patch(**args, specialists: nil))
      specialists = reviewers("KEEP", "KEEP", "KEEP")
      output = StringIO.new
      assert_nil Master::Council.review_patch(**args, specialists: specialists, io: output)
      receipt = ledger.receipts.last
      assert_patch_receipt(receipt, specialists)
      assert_equal JSON.parse(receipt.output).merge("receipt" => receipt.id), JSON.parse(output.string.delete_prefix("council0: "))
      assert_match(/REJECT/, Master::Council.review_patch(**args, specialists: reviewers("KEEP", "REJECT", "KEEP")))
      refute ledger.receipts.last.ok
      evidence = JSON.parse(ledger.receipts.last.output)
      rejected = evidence.fetch("votes").values.find { |vote| vote["decision"] == "REJECT" }
      assert_equal %w[delete correct reuse], rejected.fetch("critique_proposals")
      review = evidence.fetch("alternative_review")
      assert review.fetch("complete")
      assert_equal ["r2"], review.fetch("qualified")
      assert_equal 3, review.fetch("ballots").size
      assert_equal "correct", review.dig("candidates", "r2", "proposal")
      assert_equal rejected.fetch("reason"), review.dig("candidates", "r2", "critique")
      File.write(path, "x = 3\n")
      assert_match(/differs from repair receipt/, Master::Council.review_patch(**args, specialists: reviewers("KEEP", "KEEP", "KEEP")))
    end
  end

  def test_stale_patch_retains_completed_ballots_without_accepting_new_source
    with_patch do |path, args|
      specialists = reviewers("KEEP", "REJECT", "KEEP")
      reviewer = specialists.values.last
      original = reviewer.method(:chat)
      reviewer.define_singleton_method(:chat) do |**request|
        response = original.call(**request)
        File.write(path, "x = 3\n")
        response
      end
      output = StringIO.new
      assert_match(/differs from repair receipt/, Master::Council.review_patch(**args, specialists: specialists, io: output))
      receipt = args.fetch(:ledger).receipts.last
      evidence = JSON.parse(receipt.output)
      assert_equal "INCONCLUSIVE", evidence.fetch("status")
      assert_equal %w[KEEP REJECT KEEP], evidence.fetch("votes").values.map { |vote| vote.fetch("decision") }
      assert_equal 64, evidence.fetch("source_sha256").size
      chats = evidence.fetch("chats")
      assert_equal 3, chats.size
      assert chats.values.all? { |chat| chat.is_a?(Hash) && chat.key?("reply") && chat.key?("prompt") }
      refute receipt.ok
      assert_nil receipt.before
      refute Master::Council.rejected_patch?(receipt)
      assert_equal evidence.merge("receipt" => receipt.id), JSON.parse(output.string.delete_prefix("council0: "))
    end
  end

  def test_patch_ballots_and_remedies_share_one_deadline
    with_patch do |_, args|
      specialists = reviewers("KEEP", "REJECT", "KEEP")
      expiry_count = 0
      expires = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
      Master::Council.stub(:council_expires, -> { expiry_count += 1; expires }) do
        assert_match(/REJECT/, Master::Council.review_patch(**args, specialists: specialists))
      end
      evidence = JSON.parse(args.fetch(:ledger).receipts.last.output)
      assert_equal 3, evidence.fetch("votes").size
      assert_equal 3, evidence.fetch("alternative_review").fetch("ballots").size
      assert_equal 1, expiry_count
    end
  end

  def test_interrupted_patch_review_is_recorded_without_approval
    with_patch do |_, args|
      specialists = reviewers("KEEP", "KEEP", "KEEP")
      specialists.values.first.define_singleton_method(:chat) { |**| raise Interrupt }
      assert_raises(Interrupt) { Master::Council.review_patch(**args, specialists: specialists) }
      receipt = args.fetch(:ledger).receipts.last
      evidence = JSON.parse(receipt.output)
      assert_equal "INCONCLUSIVE", evidence.fetch("status")
      assert_equal "operator interrupted", evidence.fetch("reason")
      refute receipt.ok
      refute evidence.key?("votes")
      assert_nil receipt.before
    end
  end

  def test_unavailable_reviewer_preserves_other_votes_without_approval
    with_patch do |_, args|
      specialists = reviewers("KEEP", "KEEP", "REJECT")
      specialists.values.first.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "model unavailable" }
      gap = Master::Council.review_patch(**args, specialists: specialists)
      assert_match(/council patch not accepted:/, gap)
      assert_match(/model unavailable/, gap)
      receipt = args.fetch(:ledger).receipts.last
      refute receipt.ok
      assert Master::Council.rejected_patch?(receipt)
      votes = JSON.parse(receipt.output).fetch("votes")
      assert_equal "INCONCLUSIVE", votes.values.first.fetch("decision")
      assert_equal false, votes.values.first.fetch("observed")
      assert_equal %w[INCONCLUSIVE KEEP REJECT], votes.values.map { |vote| vote.fetch("decision") }
      assert specialists.values.drop(1).all? { |reviewer| reviewer.requests.size == 2 }
      review = JSON.parse(receipt.output).fetch("alternative_review")
      refute review.fetch("complete")
      assert_empty review.fetch("qualified")
      assert_equal 2, review.fetch("ballots").size
      chats = JSON.parse(receipt.output).fetch("chats")
      assert_equal specialists.keys.drop(1).sort, chats.keys.sort
      refute chats.key?(specialists.keys.first)
    end
  end

  def test_one_model_in_every_role_cannot_close_a_consequential_repair
    with_patch do |_, args|
      single = reviewers("KEEP", "KEEP", "KEEP").values.first
      specialists = Master::Agent::SPECIALISTS.to_h { |role| [role, single] }

      assert_match(/three separately configured/, Master::Council.review_patch(**args, specialists: specialists))
    end
  end

  def test_complete_council_failure_records_every_unobserved_ballot
    with_patch do |_, args|
      specialists = reviewers("KEEP", "KEEP", "KEEP")
      specialists.each_value do |reviewer|
        reviewer.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "model unavailable" }
      end

      gap = Master::Council.review_patch(**args, specialists: specialists)

      assert_match(/council patch not accepted:/, gap)
      receipt = args.fetch(:ledger).receipts.last
      refute receipt.ok
      evidence = JSON.parse(receipt.output)
      votes = evidence.fetch("votes")
      assert_equal specialists.keys.sort, votes.keys.sort
      assert votes.values.all? { |vote| vote.fetch("decision") == "INCONCLUSIVE" }
      assert votes.values.none? { |vote| vote.fetch("observed") }
      assert votes.values.all? { |vote| vote.fetch("reason") == "model unavailable" }
      refute evidence.key?("alternative_review")
    end
  end

  def test_unavailable_reviewer_is_not_an_observed_veto
    with_patch do |_, args|
      specialists = reviewers("KEEP", "KEEP", "KEEP")
      specialists.values.last.define_singleton_method(:chat) { |**| raise Master::Provider::Error, "model unavailable" }
      gap = Master::Council.review_patch(**args, specialists: specialists)
      assert_match(/council patch not accepted:/, gap)
      receipt = args.fetch(:ledger).receipts.last
      refute receipt.ok
      refute Master::Council.rejected_patch?(receipt)
    end
  end

  def with_patch
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      git_repo(dir)
      path = File.join(dir, "auth.rb")
      File.write(path, "x = 1\n")
      commit_all(dir)
      ledger = Master::Ledger.new
      Master::Tools.new(root: dir, ledger: ledger).call("edit", "path" => "auth.rb", "old" => "1", "new" => "2")
      yield path, { root: dir, writes: ledger.latest_writes, ledger: ledger }
    end
  end

  # A kept patch names why it stood, and its stated acceptance checks stay
  # an INCONCLUSIVE verification debt until they are observed.
  def assert_patch_selection_record(evidence)
    assert_equal "patch", evidence.fetch("selection").fetch("selected")
    assert_includes evidence.fetch("selection").fetch("reason"), "unanimous KEEP ballots on the observed diff"
    debt = evidence.fetch("verification")
    assert_equal "INCONCLUSIVE", debt.fetch("status")
    assert_equal %w[test_run], debt.fetch("unobserved_checks")
  end

  def assert_patch_receipt(receipt, specialists)
    assert_equal "council_patch", receipt.tool
    assert receipt.ok
    assert_equal 64, receipt.before.size
    evidence = JSON.parse(receipt.output)
    evidence.fetch("votes").each_value do |vote|
      assert_equal "git_diff_hash", vote.fetch("evidence_class")
      assert_equal receipt.before, vote.dig("evidence", "sha256")
      assert_equal "observed_input", vote.fetch("evidence_class_status")
    end
    # Why the patch stood, and which stated acceptance checks stay unobserved.
    assert_patch_selection_record(evidence)
    constitution = Master::Constitution.load
    assert_published_chats(receipt, specialists)
    specialists.each do |role, reviewer|
      request = reviewer.requests.first
      assert_includes request[:history].first[:text], "+x = 2"
      assert_empty request[:tools]
      assert_equal constitution.reviewer_prompt(role), request[:system]
      assert request[:system].start_with?(constitution.text)
      assert_includes request[:system], "\nelaborations:\n"
      assert_includes request[:system], "Return only the requested JSON."
      refute_includes request[:system], Master::Constitution::RUNTIME_NOTE
    end
  end

  # The published chat log carries each reviewer's verbatim exchange.
  def assert_published_chats(receipt, specialists)
    chats = JSON.parse(receipt.output).fetch("chats")
    assert_equal specialists.keys.sort, chats.keys.sort
    specialists.each do |role, reviewer|
      chat = chats.fetch(role)
      assert_equal reviewer.label, chat.fetch("model")
      assert_equal reviewer.requests.first[:system], chat.fetch("system")
      assert_equal reviewer.requests.first[:history].first[:text], chat.fetch("prompt")
      assert_includes chat.fetch("prompt"), "+x = 2"
      assert_includes chat.fetch("reply"), '"decision"'
    end
  end

  def test_correlated_findings_group_normalized_identical_reasons_and_keep_singles
    votes = {
      "architect" => { "decision" => "REJECT", "reason" => "  Value  drifts.  Use value 3.  " },
      "skeptic" => { "decision" => "KEEP", "reason" => "value drifts. use value 3." },
      "editor" => { "decision" => "KEEP", "reason" => "the boundary is clean; keep it" }
    }
    findings = Master::Council.correlated_findings(votes)
    assert_equal 1, findings.size
    assert_equal "value drifts. use value 3.", findings.first.fetch("finding")
    assert_equal %w[architect skeptic], findings.first.fetch("signatories")
    assert_equal %w[KEEP REJECT], findings.first.fetch("decisions")
  end

  def test_distinct_reasons_produce_no_correlated_findings
    votes = {
      "architect" => { "decision" => "KEEP", "reason" => "clean subtraction" },
      "skeptic" => { "decision" => "KEEP", "reason" => "tests still pass" }
    }
    assert_empty Master::Council.correlated_findings(votes)
  end

  def test_model_cannot_certify_its_own_evidence
    vote = { "decision" => "KEEP", "reason" => "fixture", "evidence_class" => "test_suite_receipt",
             "evidence" => { "receipt" => "invented" }, "evidence_class_status" => "observed_input" }
    result = Master::Council.parse_votes(JSON.generate("c1" => vote), ["c1"]).fetch("c1")
    assert_equal "KEEP", result.fetch("decision")
    assert_equal "test_suite_receipt", result.fetch("declared_evidence_class")
    assert_equal "none", result.fetch("evidence_class")
    assert_equal "inconclusive_evidence_class", result.fetch("evidence_class_status")
    refute result.key?("evidence")
    assert_raises(ArgumentError) { Master::Council.qualify_vote(vote, evidence_class: "git_diff_hash") }
  end

  def test_small_source_change_needs_no_council
    refute Master::Council.consequential?(["a.rb"])
    assert Master::Council.consequential?(["RAILS/master/index.html"])
    assert Master::Council.consequential?(%w[a.rb b.rb c.rb])
  end

  def test_a_served_script_requires_council_at_its_checkout
    Dir.mktmpdir do |root|
      File.write(File.join(root, "index.html"), '<script src="worker.js"></script>')
      assert Master::Council.consequential?(["worker.js"], root: root)
    end
  end

  def deadline_seat(label, reply, seconds: nil)
    model = ScriptedProvider.new
    model.define_singleton_method(:label) { "local:#{label}" }
    model.define_singleton_method(:chat) do |**|
      sleep seconds if seconds
      { text: reply, calls: [] }
    end
    model
  end

  def test_ballot_deadline_records_timed_out_ballots_and_keeps_completed_ones
    fast = deadline_seat("fast", JSON.generate(decision: "KEEP", reason: "fixture reason",
                                               acceptance: { criterion: "suite passes", check: "test_run" }))
    slow = deadline_seat("slow", JSON.generate(decision: "KEEP", reason: "late",
                                               acceptance: { criterion: "suite passes", check: "test_run" }), seconds: 0.12)
    late = deadline_seat("late", nil)
    late.define_singleton_method(:chat) { |**| flunk "a seat asked after expiry must not infer" }
    specialists = { "software architect" => fast, "design and accessibility critic" => slow,
                    "reliability and domain critic" => late }
    previous = ENV["MASTER_COUNCIL_DEADLINE"]
    ENV["MASTER_COUNCIL_DEADLINE"] = "0.05"
    ballots, = Master::Council.review_ballots(specialists, "diff", Master::Constitution.load, nil)
    assert_equal "KEEP", ballots.fetch("software architect").fetch("decision"), "completed ballots stay"
    assert_equal "INCONCLUSIVE", ballots.fetch("design and accessibility critic").fetch("decision")
    assert_equal "INCONCLUSIVE", ballots.fetch("reliability and domain critic").fetch("decision")
    refute ballots.fetch("reliability and domain critic").fetch("observed")
    assert_empty late.requests, "the expired seat answers no call"
  ensure
    ENV["MASTER_COUNCIL_DEADLINE"] = previous
  end

  def test_alternative_ballot_past_deadline_records_a_gap_without_inference
    specialists = reviewers("REJECT", "KEEP", "KEEP")
    votes = { "software architect" => { "decision" => "REJECT", "reason" => "fixture reason",
                                        "critique_proposals" => ["delete"] } }
    expired = Process.clock_gettime(Process::CLOCK_MONOTONIC) - 1
    report = nil
    Master::Council.stub(:council_expires, expired) do
      report = Master::Council.review_patch_alternatives(specialists, "diff", Master::Constitution.load,
                                                         votes, independent: true)
    end
    assert_empty report.fetch(:ballots), "an expired round admits no ballots"
    refute report.fetch(:complete)
    assert report.fetch(:gaps).values.join.include?("deadline")
    assert_empty specialists.values.flat_map(&:requests), "no inference runs past the deadline"
  end

  def reviewers(*decisions)
    Master::Agent::SPECIALISTS.zip(decisions).to_h do |role, decision|
      replies = [say(JSON.generate(decision: decision, reason: "fixture reason", proposals: %w[delete correct reuse],
                                   acceptance: { criterion: "the owner suite passes with the change", check: "test_run" }))]
      replies << say(revision_ballot) if decisions.include?("REJECT")
      model = ScriptedProvider.new(*replies)
      model.define_singleton_method(:label) { "local:#{role}" }
      [role, model]
    end
  end

  def votes(*decisions)
    decisions.each_with_index.to_h do |decision, i|
      ["c#{i + 1}", { "decision" => decision, "reason" => "fixture rationale #{i}" }]
    end
  end

  # Evidence-weighted ranking orders qualified candidates by observed
  # evidence, then the binary tally, then challenge-backed approval. Length
  # never enters, and input order never matters: identical components tie
  # deterministically by candidate ID.
  def test_rank_candidates_orders_by_recorded_components_only
    base = lambda do |decision, status: nil, challenges: nil|
      vote = { "decision" => decision, "reason" => "fixture rationale" }
      vote["evidence_class_status"] = status if status
      vote["challenges"] = challenges if challenges
      vote
    end
    ballots = {
      "architect" => { "c1" => base.call("KEEP"), "c2" => base.call("KEEP", status: "observed_input"),
                       "c3" => base.call("KEEP"), "c4" => base.call("INCONCLUSIVE") },
      "designer" => { "c1" => base.call("KEEP"), "c2" => base.call("KEEP"),
                      "c3" => base.call("INCONCLUSIVE"), "c4" => base.call("KEEP") },
      "reliability" => { "c1" => base.call("KEEP", status: "observed_input"), "c2" => base.call("INCONCLUSIVE"),
                         "c3" => base.call("KEEP"), "c4" => base.call("KEEP") }
    }
    ranked = Master::Council.rank_candidates(%w[c1 c2 c3 c4], ballots)
    assert_equal({ "id" => "c1", "evidence" => 1, "correctness" => 3, "compliance" => 0 }, ranked.first)
    assert_equal %w[c1 c2 c3 c4], ranked.map { |row| row.fetch("id") }
    assert_equal %w[c1 c2 c3 c4], Master::Council.rank_candidates(%w[c4 c3 c2 c1], ballots).map { |row| row.fetch("id") }
    ballots["architect"]["c3"] = base.call("KEEP", challenges: ["names the assumption and what decides it"])
    assert_equal %w[c1 c2 c3 c4], Master::Council.rank_candidates(%w[c1 c2 c3 c4], ballots).map { |row| row.fetch("id") }
    assert_equal 1, Master::Council.rank_candidates(%w[c3], ballots).first.fetch("compliance")
  end

  # A sole leader names its recorded margins; a tie records itself instead of
  # inventing a winner from equal evidence.
  def test_selection_names_sole_leader_and_records_ties
    leader = [{ "id" => "c5", "evidence" => 2, "correctness" => 3, "compliance" => 1 },
              { "id" => "c2", "evidence" => 0, "correctness" => 2, "compliance" => 0 }]
    assert_equal({ "selected" => "c5", "reason" => "sole leader on recorded ballots: evidence 2, correctness 3, compliance 1" },
                 Master::Council.selection(leader))
    tie = [{ "id" => "c9", "evidence" => 1, "correctness" => 2, "compliance" => 0 },
           { "id" => "c1", "evidence" => 1, "correctness" => 2, "compliance" => 0 }]
    assert_equal({ "selected" => nil, "tied" => %w[c9 c1], "reason" => "tied on every recorded component; no winner invented" },
                 Master::Council.selection(tie))
    assert_nil Master::Council.selection([])
  end

  # Ballots without an observed evidence class stay comparative judgment:
  # the status record says INCONCLUSIVE by name, observed ones say PASS.
  def test_evidence_status_names_unobserved_ballots_inconclusive
    observed = { "decision" => "KEEP", "reason" => "r", "evidence_class_status" => "observed_input" }
    unobserved = { "decision" => "KEEP", "reason" => "r", "evidence_class_status" => "inconclusive_evidence_class" }
    status = Master::Council.evidence_status([unobserved, unobserved])
    assert_equal "INCONCLUSIVE", status.fetch("status")
    assert_equal "no ballot carries an observed evidence class; comparative judgment only", status.fetch("reason")
    passing = Master::Council.evidence_status([observed, unobserved])
    assert_equal "PASS", passing.fetch("status")
    assert_equal "1 of 2 ballots carry an observed evidence class", passing.fetch("reason")
  end
end
