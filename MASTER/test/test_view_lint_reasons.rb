# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/adhoc_empty_lint"
require_relative "../tools/empty_state_lint"
require_relative "../tools/chrome_i18n_lint"
require_relative "../tools/rails/operator/fallback_drift_lint"

# A lint that cannot measure must say so; a bare exit 1 reads as a finding.
class ViewLintReasonsTest < Minitest::Test
  LINTS = {
    "adhoc_empty0" => Operator::AdhocEmptyLint,
    "empty_state0" => Operator::EmptyStateLint,
    "chrome_i18n0" => Operator::ChromeI18nLint
  }.freeze

  def test_missing_views_fail_with_a_stated_reason
    EngineRoots.stub(:app_view_paths, []) do
      LINTS.each do |unit, lint|
        _, err = capture_io { refute lint.run, unit }
        assert_includes err, "#{unit}: no Rails views found; measurement unavailable"
      end
    end
  end

  def test_missing_stylesheets_fail_with_a_stated_reason
    Operator::FallbackDriftLint.stub(:scss_files, []) do
      _, err = capture_io { refute Operator::FallbackDriftLint.run }
      assert_includes err, "fallback_drift0: no stylesheets or tokens found; measurement unavailable"
    end
  end
end
