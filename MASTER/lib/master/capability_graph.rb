# frozen_string_literal: true

module Master
  # Capability ownership graph: maps each runtime capability to its
  # authoritative owner module, the execution boundary (local/shared/native),
  # and any production restriction. Read-only introspection; never grants
  # or revokes anything.
  module CapabilityGraph
    module_function

    # Every capability the runtime exposes, with its owner and boundary.
    def capabilities
      read_capabilities.merge(write_capabilities).merge(inspect_capabilities)
        .merge(external_capabilities).merge(off_host_capabilities)
        .merge(native_capabilities).merge(shared_capabilities).freeze
    end

    def read_capabilities
      {
        "read" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "grep" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "affected" => { owner: "Master::RepoTools", boundary: :local, production: :refused },
        "law" => { owner: "Master::Constitution", boundary: :local, production: :refused },
        "check" => { owner: "Master::Scan", boundary: :local, production: :refused },
        "receipts" => { owner: "Master::Ledger", boundary: :local, production: :refused },
        "event-replay" => { owner: "Master::Ledger", boundary: :local, production: :refused },
        "task-outcome" => { owner: "Master::TaskOutcome", boundary: :local, production: :refused },
        "council-admit" => { owner: "Master::Council", boundary: :local, production: :refused },
      }.freeze
    end

    def write_capabilities
      {
        "edit" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "remove" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "run" => { owner: "Master::CLI#shell_escape", boundary: :local, production: :refused },
        "fix" => { owner: "Master::Fix", boundary: :local, production: :refused },
        "sandbox" => { owner: "Master::CLI#sandbox", boundary: :local, production: :refused },
      }.freeze
    end

    def inspect_capabilities
      {
        "probe" => { owner: "Master::Probe", boundary: :local, production: :refused },
        "capture" => { owner: "Master::Capture", boundary: :local, production: :refused },
        "voice" => { owner: "Master::Voice", boundary: :local, production: :restricted },
        "browser" => { owner: "Master::Browser", boundary: :shared, production: :refused },
      }.freeze
    end

    def external_capabilities
      {
        "ext-tracked" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-read" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-grep" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
        "ext-changed" => { owner: "Master::ExternalRoot", boundary: :external, production: :refused },
      }.freeze
    end

    def off_host_capabilities
      {
        "deploy" => { owner: "Master::CLI#deploy", boundary: :off_host, production: :restricted },
        "dnssec" => { owner: "Master::CLI#dnssec", boundary: :off_host, production: :restricted },
      }.freeze
    end

    def native_capabilities
      {
        "ask" => { owner: "Master::PublicCompute", boundary: :native, production: :restricted },
        "work" => { owner: "Master::CLI#workspace_request", boundary: :native, production: :restricted },
        "auth" => { owner: "Master::PublicCompute", boundary: :native, production: :restricted },
      }.freeze
    end

    def shared_capabilities
      {
        "council" => { owner: "Master::Council", boundary: :shared, production: :refused },
        "status" => { owner: "Master::CLI#terminal_status", boundary: :shared, production: :restricted },
        "help" => { owner: "Master::CLI#show_prompt", boundary: :shared, production: :restricted },
      }.freeze
    end

    # Capabilities owned by a given module.
    def owned_by(module_name)
      capabilities.select { |_, meta| meta[:owner].to_s.include?(module_name) }
    end

    # Capabilities at a given boundary.
    def at_boundary(boundary)
      capabilities.select { |_, meta| meta[:boundary] == boundary }
    end

    # Is a capability refused on production hosts?
    def refused_on_production?(capability)
      meta = capabilities[capability.to_s]
      return false unless meta
      meta[:production] == :refused
    end

    # One-line dmesg summary of the graph.
    def summary
      caps = capabilities
      local = caps.count { |_, m| m[:boundary] == :local }
      shared = caps.count { |_, m| m[:boundary] == :shared }
      native = caps.count { |_, m| m[:boundary] == :native }
      external = caps.count { |_, m| m[:boundary] == :external }
      off_host = caps.count { |_, m| m[:boundary] == :off_host }
      refused = caps.count { |_, m| m[:production] == :refused }
      restricted = caps.count { |_, m| m[:production] == :restricted }
      "capability0: #{caps.size} capabilities; local:#{local} shared:#{shared} native:#{native} external:#{external} off_host:#{off_host}; refused_on_production:#{refused} restricted_on_production:#{restricted}"
    end
  end
end
