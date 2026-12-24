# frozen_string_literal: true

require "stringio"
require_relative "helper"
require_relative "../lib/master/model_router"

# One router serves conversation, repair and council. A refusal is disclosed
# and returns nothing; it never raises into a caller that only wanted a model.
class TestModelRouter < Minitest::Test
  def log
    @log ||= StringIO.new
  end

  def test_an_unknown_context_is_named_rather_than_guessed
    error = assert_raises(ArgumentError) { Master::ModelRouter.route({}, context: :chat, io: log) }

    assert_includes error.message, "chat"
  end

  def test_a_repair_route_without_a_model_and_without_discovery_answers_none
    router = Master::ModelRouter

    assert_nil router.repair({ "MASTER_DISCOVER_LOCAL_MODELS" => "0" }, io: log)
    assert_includes log.string, "repair: none"
  end

  def test_select_lead_keeps_the_default_when_discovery_is_off
    router = Master::ModelRouter

    assert_equal :default, router.select_lead(:default, env: { "MASTER_DISCOVER_LOCAL_MODELS" => "0" }, io: log)
    assert_equal :default, router.select_lead(:default, env: { "MASTER_MODEL" => "ollama:lead" }, io: log),
                           "an explicit model keeps the caller's lead"
  end

  def test_a_refused_provider_is_disclosed_and_never_raised
    router = Master::ModelRouter

    assert_nil router.conversation({ "MASTER_MODEL" => "bogus:v1" }, io: log)
    assert_includes log.string, "conversation refused: unknown provider bogus"
    assert_empty log.string.lines.grep(/api[_-]?key/i), "the refusal never echoes a secret"
  end
end
