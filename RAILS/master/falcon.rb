# frozen_string_literal: true

require_relative "../../MASTER/lib/master/production_host"

raise ArgumentError, "Falcon rehearsal prohibited on production" if Master::ProductionHost.detected?
raise ArgumentError, "run Falcon rehearsal as an unprivileged user" if Process.euid.zero?

port = Integer(ENV.fetch("MASTER_WEB_PORT"))
raise ArgumentError, "Falcon rehearsal requires port 53188" unless port == 53188

require "falcon/environment/rack"

# Staging only. TLS remains the responsibility of the eventual relayd frontend.
service "master" do
  include Falcon::Environment::Rack

  count 1
  cache false

  endpoint do
    Async::HTTP::Endpoint.parse("http://127.0.0.1:#{port}")
                         .with(protocol: Async::HTTP::Protocol::HTTP11)
  end
end
