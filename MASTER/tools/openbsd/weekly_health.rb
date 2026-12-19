# frozen_string_literal: true

require "net/http"
require "json"
require "openssl"
require_relative "../../../RAILS/brgen/lib/brgen/domain_registry"

module WeeklyHealth
  def self.targets
    apps = YAML.safe_load_file(File.expand_path("../../../RAILS/apps.yml", __dir__)).fetch("apps")
    apps.values.map { |app| app.fetch("domain") } | Brgen::DomainRegistry.live_network_domains
  end

  def self.probe(host)
    raise ArgumentError, "invalid domain" unless host.match?(/\A[a-z0-9.-]+\z/)

    Net::HTTP.start(host, 443, nil, use_ssl: true, open_timeout: 6, read_timeout: 20) do |http|
      http.max_retries = 0
      http.get("/up").code.to_i
    end
  end

  def self.run(hosts = targets, output: $stdout, check: method(:probe))
    raise ArgumentError, "empty inventory" if hosts.empty?

    failures = 0
    hosts.each do |host|
      status = begin
        check.call(host)
      rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError => error
        error.class.name
      end
      failures += 1 unless status == 200
      output.puts JSON.generate(host:, status:, at: Time.now.utc.to_s)
    end
    failures.zero?
  end
end

exit(WeeklyHealth.run ? 0 : 1) if $PROGRAM_NAME == __FILE__
