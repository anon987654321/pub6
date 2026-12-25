# frozen_string_literal: true

require_relative "helper"

# The operator's standing choice: a fix that names no model drafts through the
# free gateways, never a local model. Only the process entry carries the
# default, so the library and a CLI built by hand in a test stay offline.
class TestFixFreeDefault < Minitest::Test
  def test_no_model_means_free_gateways
    env = Master::CLI.default_free_gateways({})

    assert_equal "1", env.fetch("MASTER_FIX_FREE_ONLY")
    assert_equal "1", env.fetch("MASTER_ALLOW_EXTERNAL_REPAIR")
    assert_equal "1", env.fetch("MASTER_FREE_GATEWAYS_ONLY")
  end

  def test_an_explicit_refusal_is_kept
    env = { "MASTER_ALLOW_EXTERNAL_REPAIR" => "0", "MASTER_FREE_GATEWAYS_ONLY" => "0", "MASTER_FIX_FREE_ONLY" => "0" }

    assert_equal({ "MASTER_ALLOW_EXTERNAL_REPAIR" => "0", "MASTER_FREE_GATEWAYS_ONLY" => "0", "MASTER_FIX_FREE_ONLY" => "0" },
                 Master::CLI.default_free_gateways(env))
  end

  def test_a_named_model_keeps_its_own_gates
    env = { "MASTER_MODEL" => "relay:claude-sonnet-5-5", "MASTER_RELAY_ALLOW_EXTERNAL" => "1" }

    assert_equal({ "MASTER_MODEL" => "relay:claude-sonnet-5-5", "MASTER_RELAY_ALLOW_EXTERNAL" => "1" },
                 Master::CLI.default_free_gateways(env))
  end

  def test_local_models_stay_out_unless_asked_for
    refute Master::Provider.local_models_allowed?({})
    assert Master::Provider.local_models_allowed?({ "MASTER_ALLOW_LOCAL_MODELS" => "1" })
  end
end
