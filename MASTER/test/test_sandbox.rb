# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/execution"

class TestSandbox < Minitest::Test
  def test_conforming_linux_and_openbsd
    report = { os: "linux", zsh: "available", tls: "LibreSSL 4.4.1", ruby_version: "3.4.13" }
    assert Master::Sandbox.compliant?(report)
    assert Master::Sandbox.compliant?(report.merge(os: "openbsd"))
    refute Master::Sandbox.compliant?(report.merge(tls: "OpenSSL 3.5.0"))
    refute Master::Sandbox.compliant?(report.merge(zsh: "missing"))
    refute Master::Sandbox.compliant?(report.merge(images: "unavailable"))
    assert Master::Sandbox.compliant?(report.merge(images: "libvips 8.19.0; 2x2 image created"))
  end

  def test_deviations_identify_each_failed_requirement
    report = { os: "linux", zsh: "missing", tls: "OpenSSL 3.5.0", images: "unavailable" }
    gaps = Master::Sandbox.deviations(report)
    assert_equal %w[STRICT_SHELL LIBRESSL_FIRST TOOL_PIN VIPS_FIRST], gaps.map { |row| row.fetch(:rule) }
    assert gaps.all? { |row| row.keys.sort == %i[expected observed rule] }
    refute Master::Sandbox.compliant?(report)
  end

  def test_production_never_loads_image_runtime
    Master::Sandbox.stub(:production?, true) do
      Master::Sandbox.stub(:image_probe, -> { flunk "image probe on production" }) do
        report = Master::Sandbox.inspect_host(images: true)
        assert_equal "INCONCLUSIVE", report.fetch(:status)
        assert_equal "not run on production", report.fetch(:images)
        assert_includes report.fetch(:deviations).map { |row| row.fetch(:rule) }, "SANDBOX_BOOTSTRAP"
      end
    end
  end

  def test_host_probe_reports_evidence_without_installing
    report = Master::Sandbox.inspect_host
    assert_equal RUBY_DESCRIPTION, report[:ruby]
    assert_equal RUBY_VERSION, report[:ruby_version]
    assert_equal Master::Sandbox.deviations(report), report[:deviations]
    assert_equal RbConfig::CONFIG.fetch("host_os"), report[:os]
    assert_includes %w[PASS INCONCLUSIVE], report[:status]
    refute report.key?(:images)
  end
end
