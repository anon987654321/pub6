# frozen_string_literal: true

require_relative "helper"

class TestFindingSeverity < Minitest::Test
  def test_finding_severity_follows_principle_and_law_shape
    high = Master::Law::Finding.new("ruby_unsafe_call", "UNSAFE_CALLS", "a.rb", 1, "eval")
    assert_equal 3, high.severity

    low = Master::Law::Finding.new("ruby_debugger", "LINT_BEAUTIFY", "a.rb", 2, "debugger call left in source")
    assert_equal 1, low.severity

    mid = Master::Law::Finding.new("rails_tenant_scoping", "RAILS_QUERY_ECONOMY", "a.rb", 3, "tenanted enumeration")
    assert_equal 2, mid.severity
  end

  def test_fingerprint_is_stable_and_distinct
    a = Master::Law::Finding.new("ruby_silent_rescue", "NO_SILENT_RESCUE", "x.rb", 4, "empty rescue")
    b = Master::Law::Finding.new("ruby_silent_rescue", "NO_SILENT_RESCUE", "x.rb", 4, "empty rescue")
    c = Master::Law::Finding.new("ruby_silent_rescue", "NO_SILENT_RESCUE", "x.rb", 5, "empty rescue")
    assert_equal a.fingerprint, b.fingerprint
    refute_equal a.fingerprint, c.fingerprint
    assert_equal 16, a.fingerprint.length
  end

  def test_convergence_uses_structured_severity
    high = Master::Law::Finding.new("ruby_unsafe_call", "UNSAFE_CALLS", "a.rb", 1, "eval")
    low = Master::Law::Finding.new("ruby_debugger", "LINT_BEAUTIFY", "a.rb", 2, "debugger")
    assert_equal 3, Master::Convergence.severity(high)
    assert_equal 1, Master::Convergence.severity(low)
    assert_equal 4, Master::Convergence.severity_weight([high, low])
  end

  def test_to_h_includes_severity_and_fingerprint
    f = Master::Law::Finding.new("html_img_alt", "STRUCTURE", "v.html", 9, "image without alt")
    h = f.to_h
    assert_equal "html_img_alt", h[:law]
    assert_equal 9, h[:line]
    assert h.key?(:severity)
    assert h.key?(:fingerprint)
  end
end
