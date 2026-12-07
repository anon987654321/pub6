# frozen_string_literal: true

require "socket"

module Master
  module ProductionHost
    # The service hostname can differ from the hypervisor's VM identifier.
    def self.detected?(hostname: Socket.gethostname, env: ENV, marker: File.method(:exist?))
      [ENV, env].any? { |source| source["MASTER_PRODUCTION"] == "1" || source["PUB5_CI_GUARD"] == "1" } ||
        %w[vm23 brgen].include?(hostname.to_s.downcase.split(".").first) ||
        %w[/var/db/pub4_vps /var/db/pub5_vps].any? { |path| marker.call(path) }
    end
  end
end
