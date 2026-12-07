# frozen_string_literal: true

module Operator
  # The ratchet contract the *_lint tools share: count findings per declared
  # kind and report each count above its BASELINES entry, which may fall and
  # never rise. Extended, not included: the lints are module_function modules,
  # so the pair arrives as singleton methods; BASELINES and scan resolve on the
  # extending module.
  module BaselineRatchet
    def counts(findings = scan)
      self::BASELINES.keys.to_h { |kind| [ kind, findings.count { |f| f.kind == kind } ] }
    end

    def over_baseline(findings = scan)
      counts(findings).filter_map do |kind, count|
        baseline = self::BASELINES.fetch(kind)
        "#{kind}: #{count} (baseline #{baseline}, +#{count - baseline})" if count > baseline
      end
    end
  end
end
