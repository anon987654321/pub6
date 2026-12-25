# frozen_string_literal: true

require_relative "helper"

class TestConvergence < Minitest::Test
  def measure(findings, bytes: 100, identities: [["a.rb", "x"]], architecture: { files: 1 })
    { findings: findings, bytes: bytes, identities: identities, architecture: architecture }
  end

  def rescue_finding(path = "a.rb", line = 1)
    "#{path}:#{line}: ruby_silent_rescue (NO_SILENT_RESCUE) empty rescue block swallows the error"
  end

  def lint_finding(path = "b.rb")
    "#{path}:2: ruby_long_method (BOUNDED_LOAD) method has 40 code lines"
  end

  def test_line_shift_is_not_a_semantic_change
    before = measure([rescue_finding("a.rb", 1)])
    after = measure([rescue_finding("a.rb", 9)])

    assert_equal Master::Convergence.semantic(before), Master::Convergence.semantic(after)
    assert_equal :plateau, Master::Convergence.report(before, after).status
  end

  def test_resolving_a_finding_is_improvement
    before = measure([rescue_finding])
    after = measure([])

    report = Master::Convergence.report(before, after)
    assert_equal :improved, report.status
    assert_equal 1, report.resolved.size
    assert_equal 3, report.severity_before
    assert_equal 0, report.severity_after
  end

  def test_a_report_answers_whether_it_regressed
    worse = Master::Convergence.report(measure([lint_finding]), measure([lint_finding, rescue_finding]))
    same = Master::Convergence.report(measure([rescue_finding]), measure([rescue_finding]))

    assert worse.regressed?, "a heavier severity weight is a regression"
    refute same.regressed?, "an unchanged weight is not a regression"
  end

  def test_perceptual_delta_counts_fewer_failures_and_needs_both_sides
    before = { "rendered" => { status: "FAIL" }, "audio" => { status: "FAIL" } }
    after = { "rendered" => { status: "PASS" }, "audio" => { status: "FAIL" } }

    assert_equal 1, Master::Convergence.perceptual_delta(before, after)
    assert_equal(-1, Master::Convergence.perceptual_delta(after, before))
    assert_nil Master::Convergence.perceptual_delta(nil, after)
    assert_nil Master::Convergence.perceptual_delta(before, nil)
  end

  def test_introducing_a_security_finding_is_a_regression
    before = measure([lint_finding])
    after = measure([lint_finding, "#{rescue_finding} plus more"])

    report = Master::Convergence.report(before, after)
    assert_equal :regressed, report.status
    assert_equal 1, report.introduced.size
  end

  def test_the_same_defect_on_another_path_is_relocation
    before = measure([rescue_finding("a.rb")])
    after = measure([rescue_finding("b.rb")], identities: [["b.rb", "y"]])

    report = Master::Convergence.report(before, after)
    assert_equal :relocated, report.status
    assert_equal 1, report.relocated.size
    assert_equal ["a.rb"], report.relocated.first.fetch(:from)
  end

  def test_severity_follows_the_principle_not_the_message
    assert_equal 3, Master::Convergence.severity(rescue_finding)
    assert_equal 1, Master::Convergence.severity(lint_finding)
  end

  def test_findings_are_reported_worst_first
    sorted = Master::Convergence.sorted_by_severity([lint_finding, rescue_finding])
    assert_equal rescue_finding, sorted.first
  end

  def test_best_retains_the_smallest_severity_then_findings_then_bytes
    best = Master::Convergence.best([measure([rescue_finding], bytes: 10),
                                     measure([lint_finding], bytes: 99),
                                     measure([lint_finding], bytes: 50)])
    assert_equal 1, best[:findings].size
    assert_equal 50, best[:bytes]
  end

  def test_oscillation_fingerprints_differ_between_revisions
    a = measure([rescue_finding], identities: [["a.rb", "one"]])
    b = measure([rescue_finding], identities: [["a.rb", "two"]])
    refute_equal Master::Convergence.fingerprint(a), Master::Convergence.fingerprint(b)
  end
end

class TestRefinementDiscovery < Minitest::Test
  DIMENSIONS = %w[correctness simplicity intelligence usability aesthetics performance craftsmanship].freeze

  def test_every_pass_surveys_the_seven_dimensions
    DIMENSIONS.each { |dimension| assert_includes Master::Fix::EXHAUSTIVE, dimension }
    assert_includes Master::Fix::EXHAUSTIVE, "source location"
    assert_includes Master::Fix::EXHAUSTIVE, "acceptance criterion"
    # The operator's brief of 2026-12-25: judge goals and features, measured, not
    # chunks of files; an ultra-minimal, ultra-perfectionist interface bar.
    goals = Master::Fix::EXHAUSTIVE[/Goals and features come first.*?FOR EVERY FILE/m]
    refute_nil goals
    ["name the goals", "measurement, not by file", "evidence gap, never a pass", "aggressive and brutal",
     "ultra-minimal, ultra-perfectionist", "within ten percent", "minimum target size",
     "prove each claim with a computed", "reduced-motion", "44 pixels"].each do |phrase|
      assert_includes goals, phrase
    end
    assert_includes Master::Fix::EXHAUSTIVE, "measured plateau"
  end

  # The operator's brief of 2026-12-25: every pass looks for subtraction, with one
  # owner per capability, merges along functional boundaries and parity proved.
  def test_every_pass_looks_for_subtraction
    lens = Master::Fix::EXHAUSTIVE[/Look for subtraction in every pass.*?FOR EVERY FILE/m]
    refute_nil lens
    ["Count the inventory first", "one owner", "functional boundaries, never to reach a file count",
     "one constant per file", "framework's own facility", "historical boundary",
     "applied migrations", "behavioral parity", "evidence gap", "A count may fall", "never rise"].each do |phrase|
      assert_includes lens, phrase
    end
  end

  def test_the_finishing_pass_uses_the_same_dimensions
    DIMENSIONS.each { |dimension| assert_includes Master::Fix::COSMETIC, dimension }
  end

  def test_an_unmeasurable_aesthetic_claim_is_an_evidence_gap
    assert_includes Master::Fix::EXHAUSTIVE, "unmeasurable aesthetic claim is an evidence gap"
  end
end
