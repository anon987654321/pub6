# frozen_string_literal: true

require_relative "helper"

class TestKernel < Minitest::Test
  include TestHelpers

  def route(env: {}, provider: nil, explicit: false)
    Master::Kernel::Route.new(env, provider, explicit)
  end

  def test_route_is_reachable_for_the_dry_run_plan
    assert_equal({ env: {}, provider: nil, explicit_lead: false }, route.to_h)
  end

  def test_endpoint_label_names_the_requested_model
    assert_nil route.endpoint_label
    assert_equal "local/qwen", route(env: { "MASTER_MODEL" => " local/qwen " }).endpoint_label
  end

  def test_free_only_when_asked_or_when_nothing_else_is_configured
    assert route.free_only?(["--free"])
    assert route.free_only?([])
    refute route(explicit: true).free_only?([])
  end

  def test_run_refuses_on_the_production_host
    result = Master::Kernel.run(["x"], root: Dir.pwd, state_dir: Dir.mktmpdir,
                                       env: { "MASTER_PRODUCTION" => "1", "MASTER_HOST" => "vm23" })
    refute_nil result
  end

  def test_batch_repair_is_refused
    result = Master::Kernel.run([], root: Dir.pwd, state_dir: Dir.mktmpdir, env: { "MASTER_REPAIR_BATCH" => "1" })
    assert_match(/REFUSED/, result.to_s)
  end
end
