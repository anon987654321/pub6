# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/model_rotation"

# When a model stops answering, the next authorized one takes the batch and
# the cause is repaired, rested or named for the operator.
class TestModelRotation < Minitest::Test
  Model = Struct.new(:label, :name, :fallback)

  def model(label) = Model.new(label, label.split(":").first)

  def setup
    @now = 0.0
    @slept = []
    @io = StringIO.new
    @ledger = Master::Ledger.new
  end

  def rotation(lead, others = [], admit: ->(_) { true }, **options)
    Master::ModelRotation.new(lead, candidates: -> { others }, admit:, io: @io, ledger: @ledger,
                                    clock: -> { @now }, sleeper: ->(seconds) { @slept << seconds; @now += seconds }, **options)
  end

  def test_a_rate_limited_model_rests_while_the_next_one_works_and_then_returns
    first, second = model("ollama:a"), model("ollama:b")
    subject = rotation(first, [second])

    assert subject.recover("ollama:a", "ollama:a HTTP 429; body withheld")
    assert_same second, subject.lead
    assert_equal ["ollama:a", "ollama:a: ollama:a HTTP 429; body withheld"], second.fallback
    assert_same second, subject.refresh, "the first model is still resting"

    @now += Master::ModelRotation::REST_S
    assert_same first, subject.refresh
    assert_empty @slept
  end

  def test_a_refused_key_retires_the_model_and_names_the_remedy
    subject = rotation(model("x:a"), [model("x:b")])

    assert subject.recover("x:a", "x:a HTTP 401; body withheld")
    @now += 100_000
    assert_equal "x:b", subject.refresh.label
    assert_includes subject.exhausted, "x:a: replace its API key"
    assert_includes @ledger.receipts.map(&:tool), "model_failover"
  end

  def test_a_dead_local_server_is_restarted_before_anyone_is_replaced
    revived = 0
    lead = model("ollama:a")
    subject = rotation(lead, [model("ollama:b")], revive: ->(_) { revived += 1; true })

    2.times { assert subject.recover("ollama:a", "ollama:a transport unavailable (Errno::ECONNREFUSED)") }
    assert_same lead, subject.lead
    assert subject.recover("ollama:a", "ollama:a transport unavailable (Errno::ECONNREFUSED)")
    assert_equal "ollama:b", subject.lead.label, "a server that keeps dying is not restarted forever"
    assert_equal 2, revived
  end

  def test_a_lone_rate_limited_model_is_waited_for_within_a_bound
    subject = rotation(model("x:a"), max_wait: 60)

    assert subject.recover("x:a", "HTTP 503")
    assert_equal [30.0], @slept
    refute subject.recover("x:a", "HTTP 503"), "sixty more seconds exceed what is left"
    assert_equal 60, @slept.sum
  end

  def test_a_candidate_that_fails_the_repair_probe_never_receives_the_batch
    subject = rotation(model("x:a"), [model("x:weak"), model("x:c")], admit: ->(candidate) { candidate.label == "x:c" })

    assert subject.recover("x:a", "HTTP 402")
    assert_equal "x:c", subject.lead.label
    assert_includes subject.exhausted, "x:weak: did not pass the synthetic repair probe"
  end

  def test_one_malformed_reply_is_forgiven_but_a_habit_is_not
    subject = rotation(model("x:a"))
    2.times { assert subject.recover("x:a", "invalid provider text") }
    refute subject.recover("x:a", "invalid provider text")
    assert_includes subject.exhausted, "unexplained refusal"
  end

  def test_an_empty_bench_says_what_each_model_needs
    subject = rotation(model("x:a"), [model("x:b")])
    assert subject.recover("x:a", "HTTP 401")
    refute subject.recover("x:b", "HTTP 402")

    assert_equal "x:a: replace its API key; x:b: restore its quota or billing", subject.exhausted
  end

  def test_a_silent_reviewer_yields_its_seat_and_the_lead_keeps_working
    lead = model("x:a")
    council = { "critic" => model("x:r1"), "subtractor" => model("x:r2"), "experience" => model("x:r3") }
    subject = rotation(lead, council:)

    assert subject.recover("x:r2", "x:r2 HTTP 500")
    assert_same lead, subject.lead
    assert_equal %w[x:r1 x:a x:r3], subject.council.values.map(&:label)
  end

  def test_only_routes_the_operator_authorized_are_offered
    env = { "MASTER_FALLBACK_MODELS" => "anthropic:claude-opus-5-6, nonesuch:x, ollama:local", "ANTHROPIC_API_KEY" => "k" }
    Master::Provider.stub(:installed_local_models, %w[local:latest]) do
      Master::Provider.stub(:ollama_models, [{ "name" => "local:latest" }]) do
        labels = Master::ModelRotation.authorized(env, io: @io).map(&:label)
        assert_equal ["ollama:local:latest"], labels
      end
    end
    assert_includes @io.string, "anthropic:claude-opus-5-6: not authorized to receive this checkout"
  end
end
