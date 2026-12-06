# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/sandbox"

class TestSandbox < Minitest::Test
  def test_conforming_linux_and_openbsd
    report = { os: "linux", zsh: "available", tls: "LibreSSL 4.2.0" }
    assert Master::Sandbox.compliant?(report)
    assert Master::Sandbox.compliant?(report.merge(os: "openbsd"))
    refute Master::Sandbox.compliant?(report.merge(tls: "OpenSSL 3.5.0"))
    refute Master::Sandbox.compliant?(report.merge(zsh: "missing"))
    refute Master::Sandbox.compliant?(report.merge(images: "unavailable"))
    assert Master::Sandbox.compliant?(report.merge(images: "libvips 8.17.0; 2x2 image created"))
  end

  def test_host_probe_reports_evidence_without_installing
    report = Master::Sandbox.inspect_host
    assert_equal RUBY_DESCRIPTION, report[:ruby]
    assert_equal RbConfig::CONFIG.fetch("host_os"), report[:os]
    assert_includes %w[PASS INCONCLUSIVE], report[:status]
    refute report.key?(:images)
  end
end
