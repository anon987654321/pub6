# frozen_string_literal: true

require "socket"

module Master
  module ProductionHost
    # The service hostname can differ from the hypervisor's VM identifier.
    def self.detected?(hostname: Socket.gethostname, env: ENV)
      ENV["MASTER_PRODUCTION"] == "1" || env["MASTER_PRODUCTION"] == "1" ||
        %w[vm23 brgen].include?(hostname.to_s.downcase.split(".").first)
    end
  end
end
