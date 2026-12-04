# frozen_string_literal: true

# MASTER runtime: the constitution plus the smallest machinery that makes
# its absolute rules observable. constitution.yml stays valid without it.
module Master
  ROOT = File.expand_path("..", __dir__)
  STATUSES = %w[PASS FAIL INCONCLUSIVE REFUSED].freeze
  EXIT_CODES = { "PASS" => 0, "FAIL" => 1, "INCONCLUSIVE" => 2, "REFUSED" => 3 }.freeze

  Result = Struct.new(:status, :reason, :reply, keyword_init: true)
end

require_relative "minimal_master"
require_relative "master/log"
require_relative "master/constitution"
require_relative "master/receipts"
require_relative "master/verdict"
require_relative "master/tools"
require_relative "master/provider"
require_relative "master/agent"
require_relative "master/law"
require_relative "master/scan"
require_relative "master/fix"
require_relative "master/voice"
require_relative "master/cli"
