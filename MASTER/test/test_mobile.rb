# frozen_string_literal: true

require "fileutils"
require "stringio"
require "tmpdir"
require_relative "helper"
require_relative "../lib/master/companion"

# The mobile launcher belongs to the operator and runs in the foreground. It
# refuses a service host, a non-Termux device and an argument it cannot serve.
class TestMobile < Minitest::Test
  def setup
    @home = Dir.mktmpdir("master-mobile-")
    @io = StringIO.new
  end

  def teardown = FileUtils.rm_r(@home)

  def termux_env(overrides = {})
    { "HOME" => @home, "TERMUX_VERSION" => "0.118" }.merge(overrides)
  end

  def run_mobile(args, env)
    Master::Mobile.run(args, root: "/nowhere", env: env, io: @io)
  end

  def test_the_service_host_refuses_the_launcher
    result = run_mobile([], termux_env("MASTER_PRODUCTION" => "1"))

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "prohibited on production"
  end

  def test_a_device_without_termux_is_refused_with_the_web_face_offered
    result = run_mobile([], { "HOME" => @home })

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "requires Android Termux"
    assert_includes result.reason, "web face on iOS"
  end

  def test_an_unknown_argument_prints_the_usage_line
    result = run_mobile(["--boot-service"], termux_env)

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "usage: master mobile"
  end

  def test_a_relative_home_is_refused_instead_of_resolved_against_the_cwd
    result = run_mobile([], termux_env("HOME" => "relative/home"))

    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "HOME must be an absolute path"
  end

  def test_an_inspection_reports_the_widget_absent_and_claims_no_device_proof
    result = run_mobile([], termux_env)

    assert_equal "PASS", result.status
    assert_includes result.reason, "widget and permissions unverified"
    assert_includes @io.string, "widget not installed"
    assert_includes @io.string, "no background service"
  end
end
