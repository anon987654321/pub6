# frozen_string_literal: true
# sprawl: deliberate - bin/master reads this before any gem loads; agent_cli.rb cannot be that file.

# The agent tier's commands and the file that answers each. bin/master asks
# this table whether the tier owns a command before loading agent_cli.rb,
# whose json, date and yaml requires would activate Ruby's default gems ahead
# of the bundle's pinned ones: `bin/master core` then died in Bundler on
# "already activated date 3.6.0, but your Gemfile requires date 3.5.1".

module Master
  module Agent
    module Commands
      TABLE = {
        # Reading the tree and the Laws.
        "scan" => "bare_scan",
        "laws" => "law_index",
        "status" => "status_view",
        "owns" => "owns",
        "orient" => "orient",
        "export" => "export_kit",

        # Proof, hooks and coverage.
        "receipt" => "receipts",
        "hooks" => "hooks",
        "selfcheck" => "fast_gate",
        "openbsd-tier" => "openbsd_tier",
        "coverage" => "coverage_map",

        # Judgement and the operator's ledgers.
        "predict" => "predict",
        "falsify" => "falsify",
        "taste" => "taste",
        "reconcile" => "reconcile",

        # Precedent, trust and what the tier has learned.
        "precedent" => "precedent",
        "trust" => "trust",
        "court" => "court",
        "scars" => "scars",
        "pedagogy" => "pedagogy",

        # The tier's own lifecycle.
        "prune" => "prune",
        "capability" => "capability",
        "sunset" => "sunset",
        "kinds" => "kinds_registry",
      }.freeze
    end
  end
end
