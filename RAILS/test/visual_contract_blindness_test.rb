# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "../../MASTER/checks/visual_contract"

# visual_contract is the one check in this tree that cannot be wrong about the
# pixels and can be wrong about everything else: it captures a screenshot per
# cell, and a cell that fetched the wrong page still produces a screenshot.
#
# The blindness itself — two routes, one image — is owned by
# visual_capture_distinctness_test.rb, which pins identical_captures and the
# fragment cases. What this file owns is the other half: without --capture this
# check navigates nothing, and it said "ok" under a runner line announcing that
# Chrome was present and the check could measure.
class VisualContractBlindnessTest < Minitest::Test
  CHECK = File.expand_path("../../MASTER/checks/visual_contract.rb", __dir__)
  RUNNER = File.expand_path("../../MASTER/checks/runner.rb", __dir__)

  def cell(state:, route:, sha:, viewport: :mobile)
    { app: :bsdports, state: state, viewport: viewport, route: route, status: 200,
      screenshot_sha256: sha, accessibility_violations: [], console_errors: [] }
  end

  def test_distinct_documents_ignores_everything_after_the_fragment
    rows = [cell(state: :detail, route: "/ports/1", sha: "c" * 64),
            cell(state: :advisory, route: "/ports/1#cves", sha: "c" * 64)]

    assert_equal 1, VisualContractCheck.distinct_documents(rows)
  end

  # THE assertion for this check. A default run captures nothing; it may not
  # report that as a pass.
  def test_a_run_that_captures_nothing_exits_inconclusive_rather_than_ok
    out, status = Open3.capture2e(RbConfig.ruby, CHECK)

    assert_equal 3, status.exitstatus, out
    assert_includes out, "nothing measured, so nothing is claimed"
    refute_match(/^ok\b/, out, "an uncaptured run printed an ok line as if pixels were measured")
  end

  def with_routes(routes)
    original = VisualContractCheck::ROUTES
    VisualContractCheck.send(:remove_const, :ROUTES)
    VisualContractCheck.const_set(:ROUTES, routes.freeze)
    yield
  ensure
    VisualContractCheck.send(:remove_const, :ROUTES)
    VisualContractCheck.const_set(:ROUTES, original)
  end

  # A malformed matrix is still a verdict about the tree, and still blocks.
  # Exit 3 for "captured nothing" must not have swallowed the check that runs
  # on every invocation.
  def test_a_matrix_missing_its_failure_states_still_raises
    error = assert_raises(RuntimeError) do
      with_routes(brgen: { public: "/", sign_in: "/session/new" }) { VisualContractCheck.validate! }
    end

    assert_match(%r{empty/error/offline}, error.message)
  end

  def test_a_matrix_that_declares_every_failure_state_validates
    with_routes(brgen: { public: "/", empty: "/?q=x", error: "/404", offline: "/offline" }) do
      assert_equal 12, VisualContractCheck.validate!.length
    end
  end

  # The runner is where the exit code becomes a word people read. 3 must reach
  # the summary as INCONCLUSIVE and must not be added to the pass count. The
  # run exits 3 too: not 0, which claims a measured pass, and not 1, which
  # blocks. CheckChain reads it as skipped and /fix's proof as no failure.
  def test_the_runner_reports_the_uncaptured_run_as_inconclusive
    Dir.mktmpdir("visual-contract-runner") do |dir|
      out, status = Open3.capture2e(
        { "CHECK_LEDGER" => File.join(dir, "ledger.jsonl") },
        RbConfig.ruby, RUNNER, "visual_contract"
      )

      assert_match(/^checks0 at rails: visual_contract inconclusive, gap: /, out)
      assert_match(
        /^checks0 at rails: 0 pass, 0 fail, 0 skip, 1 inconclusive, 0 error .*; inconclusive=visual_contract$/, out
      )
      assert_equal 3, status.exitstatus, "an unmeasured check is the third state, neither pass nor block:\n#{out}"
    end
  end
end
