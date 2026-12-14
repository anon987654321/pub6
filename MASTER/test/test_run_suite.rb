# frozen_string_literal: true

require_relative "helper"
load File.expand_path("../script/run-suite", __dir__)

module Master
  class TestSuiteRun < Minitest::Test
    def setup
      @out = StringIO.new
    end

    def test_naming_convention_maps_lib_sources_to_suites
      assert_includes SuiteRun.affected(["lib/master/fix.rb"]), "test/test_fix.rb"
      assert_includes SuiteRun.affected(["lib/master/repair_journal.rb"]), "test/test_repair_journal.rb"
    end

    def test_explicit_map_covers_convention_breakers
      assert_equal ["test/test_dnssec_contract.rb", "test/test_rails_release.rb"],
                   SuiteRun.affected(["tools/openbsd/dns.rb"])
      assert_includes SuiteRun.affected(["tools/rails/operator/release.rb"]), "test/test_rails_release.rb"
      assert_includes SuiteRun.affected(["tools/rails/operator/release/mirror.rb"]), "test/test_rails_release.rb"
    end

    def test_unmapped_source_is_marked_not_silently_dropped
      assert_equal ["?tools/openbsd/nonexistent.rb"], SuiteRun.affected(["tools/openbsd/nonexistent.rb"])
    end

    def test_parse_extracts_summary_and_failing_identities
      output = <<~OUTPUT
        1 runs, 1 assertions, 0 failures, 0 errors, 0 skips
        1) Failure:
        TestFix#test_perceptual_scope [test/test_fix.rb:835]:
        87 runs, 765 assertions, 16 failures, 0 errors, 0 skips
      OUTPUT
      parsed = SuiteRun.parse(output)
      assert_equal "87 runs, 765 assertions, 16 failures, 0 errors, 0 skips", parsed[:summary]
      assert_includes parsed[:failures], "TestFix#test_perceptual_scope"
      refute parsed[:crashed]
    end

    def test_output_without_summary_line_is_a_crash_not_a_pass
      assert SuiteRun.parse("LoadError: minitest").fetch(:crashed)
    end

    def test_attribution_splits_inherited_from_introduced
      baseline = Set["TestFix#test_a", "TestFix#test_b", "TestLaws#test_c"]
      current = Set["TestFix#test_b", "TestFix#test_new", "TestLaws#test_c"]
      verdict = SuiteRun.attribute(baseline, current)
      assert_equal ["TestFix#test_b", "TestLaws#test_c"], verdict[:inherited]
      assert_equal ["TestFix#test_new"], verdict[:introduced]
    end

    def test_introduced_failures_fail_the_landing_gate
      baseline = Set["TestFix#test_a"]
      verdict = SuiteRun.attribute(baseline, Set["TestFix#test_a", "TestFix#test_new"])
      refute verdict[:introduced].empty?
    end
  end
end
