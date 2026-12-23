# frozen_string_literal: true

require "net/http"
require "json"
require "openssl"
require "yaml"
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

  # The three sibling apps share the 1 GB box with this container; the HTTP
  # probes see their endpoints but not their processes. One host-wide ps
  # makes the whole fleet visible: a sibling with no visible process, or a
  # box whose tracked processes exhaust memory, fails the weekly check.
  # Unavailable state stays observational so another platform never
  # invents failures.
  SIBLINGS = %w[brgen amber bsdports].freeze

  def self.host_state
    [`sysctl -n vm.loadavg 2>/dev/null`.to_s.strip, `sysctl -n hw.usermem 2>/dev/null`.to_s.strip.to_i,
     `ps -Ao rss=,args= 2>/dev/null`.to_s]
  end

  def self.box_state(run: nil)
    loadavg, usermem, ps = run ? run.call : host_state
    visible = !loadavg.empty? && !ps.empty?
    siblings = SIBLINGS.to_h do |name|
      rows = ps.lines.select { |line| line.include?(name) }
      [name, { processes: rows.size, rss_kb: rows.sum { |line| line.strip.split.first.to_i } }]
    end
    { kind: "box", visible:, loadavg:, usermem_bytes: usermem,
      rss_total_kb: ps.lines.sum { |line| line.strip.split.first.to_i }, siblings:, at: Time.now.utc.to_s }
  end

  def self.box_failures(box)
    return 0 unless box[:visible]

    missing = box[:siblings].values.count { |info| info[:processes].zero? }
    exhausted = box[:usermem_bytes].positive? && box[:rss_total_kb] * 1024 > box[:usermem_bytes] * 0.9
    missing.zero? && !exhausted ? 0 : 1
  end

  def self.run(hosts = targets, output: $stdout, check: method(:probe), state: method(:box_state))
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
    box = state.call
    output.puts JSON.generate(box)
    failures += 1 unless box_failures(box).zero?
    failures.zero?
  end
end

exit(WeeklyHealth.run ? 0 : 1) if $PROGRAM_NAME == __FILE__
