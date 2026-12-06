# frozen_string_literal: true
# sprawl: deliberate - a tree-boundary adapter; lib/ may not require OPENBSD/lib.

# MASTER's one entry into OPENBSD's implementation, as Contracts::Rails is for
# RAILS: the deploy inventory and the log secret redaction OPENBSD owns, which
# MASTER's host, canary, operator-intent and log-publication code reads.
# Runtime code under MASTER/lib requires this adapter, never OPENBSD/lib.
module Contracts
  module Openbsd
    ROOT = File.expand_path("../../OPENBSD", __dir__).freeze
    LIBRARIES = %w[deploy_inventory secret_redaction].freeze

    LIBRARIES.each { |name| require File.join(ROOT, "lib", name) }
  end
end
