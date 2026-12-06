# frozen_string_literal: true

module Shared
  # A checkout owns its contracts. A deployed copy may name its checkout
  # explicitly, but must never borrow code from a different repository.
  module Contracts
    module_function

    def root
      checkout = File.expand_path("../../../..", __dir__)
      return checkout if File.file?(File.join(checkout, "MASTER", "constitution.yml"))

      configured = ENV["PUB6_ROOT"].to_s.strip
      configured = ENV["PUB5_ROOT"].to_s.strip if configured.empty?
      if !configured.empty? && File.file?(File.join(configured, "MASTER", "constitution.yml"))
        return File.realpath(configured)
      end

      raise LoadError, "pub6 checkout not found; configure PUB6_ROOT for a deployed copy"
    end

    def dir = File.join(root, "MASTER", "contracts")

    def tool_path(name) = File.join(root, "MASTER", "tools", name.to_s)

    def require_contract(name)
      require File.join(dir, name.to_s)
    end
  end
end
