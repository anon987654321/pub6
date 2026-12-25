# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/local_runtime"

class TestLocalModels < Minitest::Test
  def setup
    @rows = [{ "name" => "first:2b" }]
    @pulls = []
    @io = StringIO.new
    @env = {
      "MASTER_MODEL" => "ollama:first:2b",
      "MASTER_VISION_MODEL" => "ollama:second:3b",
      "MASTER_COUNCIL_MODELS" => "ollama:first:2b,ollama:second:3b,ollama:third:4b"
    }
  end

  def prepare(env = @env, pull: nil)
    download = pull || ->(name) { @pulls << name; @rows << { "name" => name } }
    Master::LocalModels.new(env: env, io: @io, inventory: -> { @rows }, pull: download).prepare
  end

  def test_pulls_only_missing_configured_models_then_rechecks_installation
    assert_equal "PASS", prepare.status
    assert_equal %w[second:3b third:4b], @pulls
    assert_equal "PASS", prepare.status
    assert_equal %w[second:3b third:4b], @pulls
    assert_includes @io.string, "pulling second:3b"
  end

  def test_configuration_does_not_require_live_council_admission
    Master::Provider.stub(:ollama_models, -> { flunk "preparation must use its own inventory" }) do
      models = Master::LocalModels.new(env: @env, io: @io, inventory: -> { @rows })
      assert_equal %w[first:2b second:3b third:4b], models.configured_names
      assert_equal "PASS", prepare.status
      assert_equal %w[second:3b third:4b], @pulls
    end
  end

  def test_preference_uses_installed_choice_and_pulls_only_first_missing_choice
    env = { "MASTER_LOCAL_MODELS" => "missing:2b,first:2b" }
    assert_equal "PASS", prepare(env).status
    assert_empty @pulls
    assert_equal "PASS", prepare({ "MASTER_LOCAL_MODELS" => "one:2b,two:2b" }).status
    assert_equal ["one:2b"], @pulls
  end

  def test_production_refusal_precedes_inventory
    inventory = -> { flunk "production must not contact daemon" }
    result = Master::LocalModels.new(env: @env.merge("MASTER_PRODUCTION" => "1"),
      io: @io, inventory: inventory).prepare
    assert_equal "REFUSED", result.status
    assert_empty @pulls
  end

  def test_cloud_alias_and_external_names_never_trigger_pulls
    @rows << { "name" => "second:3b", "remote_host" => "https://ollama.com" }
    assert_equal "REFUSED", prepare.status
    %w[openai:example ollama:example:cloud ollama:example:235b-cloud ollama:other/registry].each do |spec|
      result = prepare(@env.merge("MASTER_MODEL" => spec))
      assert_equal "INCONCLUSIVE", result.status
    end
    assert_empty @pulls
  end

  def test_unconfirmed_download_is_not_success
    result = prepare(@env, pull: ->(name) { @pulls << name })
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "did not establish local installation"
    assert_equal ["second:3b"], @pulls
  end

  def test_missing_weight_pull_has_total_elapsed_deadline
    result = prepare(@env.merge("MASTER_MODEL_PULL_TIMEOUT" => "0.05"), pull: ->(name) {
      @pulls << name
      loop { sleep 0.01 }
    })
    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "pull timed out"
    assert_includes result.reason, "daemon-side cancellation unverified"
    assert_equal ["second:3b"], @pulls
  end

  def test_invalid_pull_timeout_refuses_download
    %w[0 -1 NaN Infinity invalid].each do |seconds|
      result = prepare(@env.merge("MASTER_MODEL_PULL_TIMEOUT" => seconds))
      assert_equal "INCONCLUSIVE", result.status
      assert_includes result.reason, "MASTER_MODEL_PULL_TIMEOUT must be positive and finite"
    end
    assert_empty @pulls
  end

  def test_missing_configuration_never_downloads_a_default
    assert_equal "REFUSED", prepare({}).status
    assert_empty @pulls
  end

  def test_stream_progress_requires_success_and_handles_fragmented_json
    instance = Master::LocalModels.new(env: @env, io: @io)
    response = Object.new
    response.define_singleton_method(:read_body) do |&block|
      ['{"status":"pulling', ' manifest"}' + "\n", '{"status":"success"}' + "\n"].each(&block)
    end
    instance.send(:consume_progress, response)
    assert_includes @io.string, "pulling manifest"
    assert_includes @io.string, "success"
    response.define_singleton_method(:read_body) { |&block| block.call('{"status":"pulling manifest"}' + "\n") }
    assert_raises(Master::Provider::Error) { instance.send(:consume_progress, response) }
  end
end
