# frozen_string_literal: true

require_relative "helper"

class TestGlmLane < Minitest::Test
  GATEWAY = File.join(Master::ROOT, "tools", "glm_gateway.js")
  PROBE = File.join(Master::ROOT, "tools", "probe_glm_lane.rb")

  def test_lane_files_exist
    assert_path_exists GATEWAY
    assert_path_exists PROBE
  end

  def test_probe_file_is_valid_ruby
    assert system(RbConfig.ruby, "-c", PROBE, out: File::NULL, err: File::NULL)
  end

  def test_gateway_file_is_valid_js
    skip "node not available" unless system("node", "-v", out: File::NULL, err: File::NULL)

    assert system("node", "--check", GATEWAY, out: File::NULL, err: File::NULL)
  end

  def test_probe_without_provider_reports_and_exits_nonzero
    without_env("MASTER_MODEL", "ANTHROPIC_API_KEY") do
      out, status = Open3.capture2(RbConfig.ruby, PROBE, err: File::NULL)
      refute status.success?, "probe must fail without a provider"
      assert_empty out
    end
  end

  private

  def without_env(*keys)
    saved = keys.to_h { |k| [k, ENV[k]] }
    keys.each { |k| ENV[k] = nil }
    yield
  ensure
    saved.each { |k, v| ENV[k] = v }
  end
end
