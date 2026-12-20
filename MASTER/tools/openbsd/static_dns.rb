#!/usr/bin/env ruby
# frozen_string_literal: true

require "yaml"
require "json"
require "net/http"
require "open3"
require "base64"
require "digest"
require_relative "../../lib/master/production_host"

# Inspect the native files, never generate or change them.
# This checks relationships in our literal source format, not DNS grammar.
#
# Two modules own the word "dns" here. This one reads the native sources and
# validates what they say, and writes nothing. The other is
# tools/rails/operator/release/dns.rb, which reopens Deploy::FleetRelease to
# write those zones and cut them over during a release. Neither is the other's
# helper, and a change to one is not a change to the other.
module StaticDns
  ROOT = File.expand_path("../../..", __dir__)
  NSD_CONF = "OPENBSD/mirror/var/nsd/etc/nsd.conf"
  ZONES_DIR = "OPENBSD/mirror/var/nsd/zones/master"
  ACME_CONF = "OPENBSD/mirror/etc/acme-client.conf"

  module_function

  def read(path, root: ROOT)
    File.read(File.join(root, path), encoding: "UTF-8")
  end

  def zone_paths(root: ROOT)
    Dir.glob(File.join(root, ZONES_DIR, "*.zone")).sort
  end

  def nameserver(root: ROOT)
    nameserver_address(read(NSD_CONF, root: root))
  end

  def nameserver_address(text)
    text[/^\s*ip-address:\s*"?([^"\s]+)"?/, 1] or
      raise ArgumentError, "nsd.conf has no ip-address"
  end

  def zone_declarations(root: ROOT)
    read(NSD_CONF, root: root).split(/^zone:\s*$/).drop(1).map do |block|
      [block[/^\s*name:\s*"?([^"\s]+)"?/, 1],
       block[/^\s*zonefile:\s*"?([^"\s]+)"?/, 1]]
    end
  end

  def hosts(body)
    body.scan(/^([a-z0-9_.-]+|@)\s+(?:\d+\s+)?IN\s+(?:A|AAAA|CNAME)\s+/i).flatten.uniq
  end

  def zones(root: ROOT)
    zone_paths(root: root).to_h do |path|
      domain = File.basename(path, ".zone")
      [domain, hosts(File.read(path, encoding: "UTF-8"))]
    end
  end

  def certificates(root: ROOT)
    read(ACME_CONF, root: root).scan(/^domain\s+"?([a-z0-9][a-z0-9.-]*[a-z0-9])"?\s*\{(.*?)^\}/m).to_h do |domain, body|
      names = body[/alternative names\s*\{([^}]*)\}/m, 1].to_s.scan(/"([^"]+)"/).flatten
      [domain, names]
    end
  end

  # The mirror contains admitted domains only; the product city catalogue is separate.
  # Infrastructure and mail are not Brgen verticals.
  def city_zones(root: ROOT)
    zones(root: root).to_h do |domain, labels|
      other = %w[@ www mail ns]
      other << "mrd" if domain == "brgen.no"
      [domain, labels - other]
    end
  end

  def errors(root: ROOT)
    nameserver(root: root)
    declared = zone_declarations(root: root)
    files = zones(root: root)
    names = declared.map(&:first)
    declaration_errors(names, files, declared) +
      zone_file_errors(root) +
      certificate_errors(root, files) + ownership_errors(root, names)
  end

  def declaration_errors(names, files, declared)
    errors = []
    errors << "no zone source files" if files.empty?
    errors << "nsd.conf has no zones" if names.empty?
    errors << "nsd.conf has unnamed or duplicate zones" if names.any?(&:nil?) || names.uniq != names
    (files.keys - names).each { |domain| errors << "nsd.conf has no zone block for #{domain}" }
    (names.compact - files.keys).each { |domain| errors << "nsd.conf declares #{domain} with no zone file" }
    declared.each do |domain, file|
      errors << "#{domain}: expected #{domain}.zone.signed" unless file == "#{domain}.zone.signed"
    end
    errors
  end

  # A contact-only repair may precede public admission because it cannot
  # change delegation, addresses, mail routing or signing keys. Require exact
  # equality of all other source bytes and an advancing source SOA serial.
  # Compare literal DNS source lines, not arbitrary zone syntax. Whole-line
  # comments, empty lines, CRLF and unescaped trailing whitespace are harmless.
  # Keep record order, indentation (implicit owner), inline text and quoted
  # strings intact. Escapes or multiline quoted strings require ordinary review.
  def literal_zone_body(source)
    body = source.dup.force_encoding(Encoding::UTF_8)
    return unless body.valid_encoding?

    body = body.gsub("\r\n", "\n")
    return if body.match?(/[\x00-\x08\x0b-\x1f\x7f]/)

    lines = body.lines.reject { |line| line.strip.empty? || line.lstrip.start_with?(";") }
    return if lines.any? { |line| line.include?("\\") || line.count('"').odd? || line.match?(/^\s*\$(?:INCLUDE|GENERATE)\b/i) }

    lines.map { |line| line.sub(/[ \t]+(?=\n?\z)/, "") }.join
  end

  def soa_contact_update?(domain, before, after)
    return false if before == after

    old_body = literal_zone_body(before)
    new_body = literal_zone_body(after)
    return false unless old_body && new_body

    pattern = /^(?<prefix>@\s+IN\s+SOA\s+ns\.brgen\.no\.\s+)(?<contact>hostmaster\.(?:#{Regexp.escape(domain)}|brgen\.no)\.)(?<space>\s*\(\s*)(?<serial>\d+)\b/
    old = old_body.match(pattern)
    updated = new_body.match(pattern)
    return false unless old && updated && updated[:contact] == "hostmaster.brgen.no."
    return false unless old_body.scan(/^@\s+IN\s+SOA\s+/).one? && new_body.scan(/^@\s+IN\s+SOA\s+/).one?

    contact_changed = old[:contact] != updated[:contact]
    return false if contact_changed && (domain == "brgen.no" || !old_body.match?(/^@\s+IN\s+MX\s+0\s+\.\s*$/))

    serial = Integer(updated[:serial])
    previous = Integer(old[:serial])
    return false unless [serial, previous].all? { |value| value.between?(0, 0xffffffff) }

    delta = (serial - previous) % (1 << 32)
    return false unless delta.between?(contact_changed ? 1 : 0, (1 << 31) - 1)

    old_body.sub(pattern, "#{old[:prefix]}hostmaster.brgen.no.#{old[:space]}#{serial}") == new_body
  end

  def zone_file_errors(root)
    zone_paths(root: root).flat_map do |path|
      domain = File.basename(path, ".zone")
      body = File.read(path, encoding: "UTF-8")
      errors = []
      errors << "#{domain}: external or generated records are not literal zone source" if body.match?(/^\s*\$(?:INCLUDE|GENERATE)\b/i)
      errors << "#{domain}: origin mismatch" unless body[/^\$ORIGIN\s+(\S+)/, 1] == "#{domain}."
      errors << "#{domain}: expected one apex SOA" unless body.scan(/^@\s+IN\s+SOA\s+/).size == 1
      errors << "#{domain}: expected two distinct apex nameservers" unless body.scan(/^@\s+IN\s+NS\s+(\S+)/).flatten.uniq.size == 2
      errors << "#{domain}: expected one apex SPF record" unless body.scan(/^@\s+IN\s+TXT\s+"v=spf1\b/).size == 1
      errors << "#{domain}: expected one DMARC record" unless body.scan(/^_dmarc\s+IN\s+TXT\b/).size == 1
      errors
    end
  end

  def certificate_errors(root, files)
    certs = certificates(root: root)
    errors = []
    errors << "acme-client.conf has no certificate declarations" if certs.empty?
    certs.each do |domain, sans|
      labels = files.fetch(domain, [])
      errors << "#{domain}: certificate apex has no address record" unless labels.include?("@")
      errors << "#{domain}: duplicate certificate names" unless sans.uniq == sans && !sans.include?(domain)
      sans.each do |host|
        label = host.delete_suffix(".#{domain}")
        errors << "#{domain}: certificate name #{host} has no address record" unless label != host && labels.include?(label)
      end
    end
    errors
  end

  def ownership_errors(root, declared)
    inventory = YAML.safe_load_file(File.join(root, "RAILS/apps.yml"), aliases: false)
    owned = inventory.fetch("owned_domain_facts").keys
    former = inventory.fetch("dormant_domain_history", {}).fetch("former_non_city_domains", [])
    certs = certificates(root: root).keys
    (owned & former).map { |d| "#{d}: both owned and dormant; reconcile registrar inventory" } +
      (owned - declared).map { |d| "#{d}: owned Slave-DNS zone missing" } +
      (declared - owned).map { |d| "#{d}: zone outside Slave-DNS inventory" } +
      (owned - certs).map { |d| "#{d}: certificate declaration missing" } +
      (certs - owned).map { |d| "#{d}: certificate outside Slave-DNS inventory" }
  end

  # Two validating recursive resolvers report AD; native authoritative checks
  # and the registrar remain separate. Never infer security from DNSKEY alone.
  PUBLIC_RESOLVERS = ["https://dns.google/resolve", "https://cloudflare-dns.com/dns-query"].freeze

  # One lost packet to a public resolver must not decide a release: a check
  # that times out is asked again, twice, before the timeout counts.
  def query_public(endpoint, domain, type, attempts: 3)
    query_public_once(endpoint, domain, type)
  rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET
    raise if (attempts -= 1).zero?

    sleep 1
    retry
  end

  def query_public_once(endpoint, domain, type)
    uri = URI(endpoint)
    uri.query = URI.encode_www_form(name: domain, type: type, do: "1", cd: "0")
    # Bootstrap independently of the workstation's potentially broken DNS.
    # Keep the original hostname for HTTP Host, TLS SNI and peer verification.
    address = { "dns.google" => "8.8.8.8", "cloudflare-dns.com" => "1.1.1.1" }.fetch(uri.host)
    http = Net::HTTP.new(uri.host, uri.port, nil)
    http.ipaddr = address
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.verify_hostname = true
    http.open_timeout = 4
    http.read_timeout = 5
    http.max_retries = 0
    response = http.start do |connection|
      connection.get(uri.request_uri, "Accept" => "application/dns-json")
    end
    raise IOError, "DNS HTTPS status #{response.code}" unless response.code == "200"

    JSON.parse(response.body)
  end

  def records(answer, type)
    Array(answer.fetch("Answer", [])).select { |rr| rr["type"] == type }.map { |rr| rr.fetch("data") }
  end

  def public_errors(root: ROOT, query: method(:query_public), domains: zone_declarations(root: root).map(&:first), unsigned: [])
    domains.flat_map do |domain|
      PUBLIC_RESOLVERS.flat_map { |endpoint| public_zone_errors(domain, endpoint, query: query, unsigned: unsigned) }
    end
  end

  # SOA, DS, DNSKEY and NS must answer consistently at every public resolver;
  # an unsigned domain is admitted only while it stays visibly insecure.
  def public_zone_errors(domain, endpoint, query:, unsigned:)
    soa = query.call(endpoint, domain, "SOA")
    ds = query.call(endpoint, domain, "DS")
    keys = query.call(endpoint, domain, "DNSKEY")
    ns = query.call(endpoint, domain, "NS")
    errors = []
    insecure = unsigned.include?(domain) && ds["Status"] == 0 && [true, false].include?(ds["AD"]) && records(ds, 43).empty?
    if soa["Status"] != 0 || !records(soa, 6).one?
      errors << "SOA unavailable"
    elsif !insecure && soa["AD"] != true
      errors << "SOA not authenticated"
    end
    unless insecure || (ds["Status"] == 0 && ds["AD"] == true && records(ds, 43).any?)
      observed = records(ds, 43)
      errors << "parent DS not authenticated (status=#{ds['Status'].inspect}, AD=#{ds['AD'].inspect}, DS=#{observed.empty? ? 'none' : observed.join('; ')})"
    end
    errors << "DNSKEY not authenticated" unless keys["Status"] == 0 && (insecure || keys["AD"] == true) && records(keys, 48).any?
    errors.concat(ns_delegation_errors(ns, insecure:))
    errors.map { |message| "#{domain} #{URI(endpoint).host}: #{message}" }
  rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
    ["#{domain} #{URI(endpoint).host}: query failed (#{error.class})"]
  end

  def ns_delegation_errors(ns, insecure:)
    if ns["Status"] != 0 || records(ns, 2).empty?
      ["NS unavailable (status=#{ns['Status'].inspect})"]
    elsif records(ns, 2).map { |n| n.downcase.delete_suffix(".") }.sort != %w[ns.brgen.no ns.hyp.net]
      ["NS answer differs from expected delegation"]
    elsif !insecure && ns["AD"] != true
      ["NS answer matches but is not authenticated"]
    else
      []
    end
  end

  # A recursive resolver passes on SERVFAIL when it happens to ask a broken
  # secondary; asking again usually reaches a healthy one. Only a correct
  # answer passes, so the retries never weaken the check.
  def settled_answer(query, endpoint, host, type, pause)
    3.times do |attempt|
      answer = query.call(endpoint, host, type)
      return answer unless answer["Status"] == 2 && attempt < 2

      pause.call(attempt + 1)
    end
  end

  # Every ACME SAN must resolve to this IPv4-only ingress. An unexpected
  # AAAA record would direct the CA to a different HTTP-01 server.
  def address_errors(hosts, root: ROOT, query: method(:query_public), unsigned: [], pause: ->(seconds) { sleep seconds })
    ip = nameserver(root: root)
    hosts.uniq.flat_map do |host|
      PUBLIC_RESOLVERS.flat_map do |endpoint|
        a = settled_answer(query, endpoint, host, "A", pause)
        aaaa = settled_answer(query, endpoint, host, "AAAA", pause)
        prefix = "#{host}: #{URI(endpoint).host}"
        if [a, aaaa].any? { |answer| answer["Status"] != 0 }
          ["#{prefix} ingress query unavailable (A status=#{a['Status'].inspect}, AAAA status=#{aaaa['Status'].inspect})"]
        elsif records(a, 1).uniq != [ip] || records(aaaa, 28).any?
          ["#{prefix} ingress address differs (A=#{records(a, 1).join(',')}, AAAA=#{records(aaaa, 28).join(',')}; expected #{ip}, no AAAA)"]
        elsif !unsigned.any? { |domain| host == domain || host.end_with?(".#{domain}") } && [a, aaaa].any? { |answer| answer["AD"] != true }
          ["#{prefix} ingress address matches but is not authenticated"]
        else
          []
        end
      rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
        ["#{host}: #{URI(endpoint).host} address query failed (#{error.class})"]
      end
    end
  end

  # Query the primary directly by its configured IP, and the independent
  # secondary by name. Require authoritative answers, never cached replies.
  def authority_response(server, domain, type)
    out, err, status = Open3.capture3("dig", "@#{server}", "#{domain}.", type,
                                     "+norecurse", "+dnssec", "+tcp", "+time=3", "+tries=1",
                                     "+noall", "+comments", "+answer")
    code = out[/status: ([A-Z]+),/, 1]
    unless status.success? && code
      detail = [err.strip, out.lines.grep(/^;;.*(?:failed|timed out|no servers|unreachable|refused|communications error|couldn't)/i).map(&:strip).join("; ")].reject(&:empty?).join("; ")
      detail = "dig exit #{status.exitstatus || 'signal'}; no DNS response" if detail.empty?
      raise IOError, "authority #{server} #{type} unavailable: #{detail}"
    end

    answers = out.lines.filter_map do |line|
      name, _ttl, klass, rrtype, data = line.strip.split(/\s+/, 5)
      data if name&.casecmp?("#{domain}.") && klass == "IN" && rrtype == type
    end
    { code: code, aa: out.match?(/^;; flags: [^;]*\baa\b/), answers: answers }
  end

  # A parent referral carries the delegated NS set in the authority section.
  # It is normally not AA; do not confuse it with a child apex NS answer.
  def parent_referral(server, domain)
    out, err, status = Open3.capture3("dig", "@#{server}", "#{domain}.", "NS",
                                     "+norecurse", "+tcp", "+time=3", "+tries=1",
                                     "+noall", "+comments", "+authority", "+answer", "+additional")
    code = out[/status: ([A-Z]+),/, 1]
    raise IOError, "registry #{server} NS unavailable: #{code || err.strip}" unless status.success? && code == "NOERROR"

    parse_parent_referral(out, domain)
  end

  def parse_parent_referral(output, domain)
    names = []
    glue = { "A" => [], "AAAA" => [] }
    output.each_line do |line|
      owner, _ttl, klass, type, target = line.strip.split(/\s+/, 5)
      next unless klass == "IN" && target

      if owner&.casecmp?("#{domain}.") && type == "NS"
        names << target.downcase.delete_suffix(".")
      elsif domain == "brgen.no" && owner&.casecmp?("ns.brgen.no.") && glue.key?(type)
        glue.fetch(type) << target
      end
    end
    raise IOError, "registry returned no delegation for #{domain}" if names.empty?

    { names: names.uniq.sort, glue: glue.transform_values { |addresses| addresses.uniq.sort } }
  end

  def parent_nameservers(server, domain)
    parent_referral(server, domain).fetch(:names)
  end

  # Check the actual registry delegation, not recursive child apex answers.
  # Norid additionally requires in-bailiwick glue to match the authoritative
  # address records; every fleet domain depends on this single primary name.
  def registry_delegation_errors(root: ROOT, domains: zone_declarations(root: root).map(&:first), query: method(:parent_referral))
    ip = nameserver(root: root)
    domains.flat_map do |domain|
      tld = domain.split(".").last
      servers = REGISTRY_AUTHORITIES[tld]
      next ["#{domain}: registry endpoints not configured"] unless servers

      servers.flat_map do |server|
        referral = query.call(server, domain)
        errors = []
        actual = referral.fetch(:names)
        errors << "#{domain}: registry #{server} delegates to #{actual.join(', ')}; expected ns.brgen.no, ns.hyp.net" unless actual == %w[ns.brgen.no ns.hyp.net]
        if domain == "brgen.no"
          glue = referral.fetch(:glue)
          unless glue.fetch("A") == [ip] && glue.fetch("AAAA").empty?
            errors << "#{domain}: registry #{server} primary glue A=#{glue.fetch('A').join(',')}, AAAA=#{glue.fetch('AAAA').join(',')}; expected #{ip}, no AAAA"
          end
        end
        errors
      rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError, KeyError => error
        ["#{domain}: registry #{server} delegation unverified: #{error.message}"]
      end
    end
  end

  def primary_glue_errors(root: ROOT, query: method(:query_authority))
    ip = nameserver(root: root)
    [ip, "ns.hyp.net"].flat_map do |server|
      a = query.call(server, "ns.brgen.no", "A").uniq.sort
      aaaa = query.call(server, "ns.brgen.no", "AAAA")
      if a == [ip] && aaaa.empty?
        []
      else
        ["brgen.no: #{server} authoritative ns.brgen.no A=#{a.join(',')}, AAAA=#{aaaa.join(',')}; expected #{ip}, no AAAA"]
      end
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      ["brgen.no: #{server} authoritative primary glue unverified: #{error.message}"]
    end
  end

  def query_authority(server, domain, type)
    result = authority_response(server, domain, type)
    raise IOError, "authoritative #{server} #{type} unavailable: #{result[:code]}" unless result[:code] == "NOERROR" && result[:aa]

    result[:answers]
  end

  def first_use!(domain, root: ROOT, recursive: method(:query_public), authority: method(:authority_response), confirm_secondary: nil, confirm_unsigned: nil)
    findings, observed = first_use_findings(domain, recursive: recursive)
    unless findings.empty? || reviewed_unsigned_net?(domain, observed, authority:, confirm: confirm_unsigned)
      raise IOError, "#{domain}: authenticated absence of parent DS not established:\n#{findings.map { |finding| "dns0: #{domain}: #{finding}" }.join("\n")}"
    end
    first_use_absence!(domain, root: root, authority:, confirm_secondary:)
    true
  end

  def first_use_findings(domain, recursive:)
    observed = []
    findings = PUBLIC_RESOLVERS.filter_map do |endpoint|
      answer = recursive.call(endpoint, domain, "DS")
      observed << answer
      ds = records(answer, 43)
      next if [0, 3].include?(answer["Status"]) && answer["AD"] == true && ds.empty?

      reason = if answer["Status"] == 0 && answer["AD"] == true && ds.any?
                 "existing authenticated parent DS: #{ds.join('; ')}; recover matching keys before considering registrar changes"
               else
                 "parent DS state unverified; retry when validating DNS is available"
               end
      "#{URI(endpoint).host}: status=#{answer['Status'].inspect}, AD=#{answer['AD'].inspect}, DS records=#{ds.size}; #{reason}"
    rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
      "#{URI(endpoint).host}: DS query failed (#{error.class}); parent DS state unverified"
    end
    [findings, observed]
  end

  def first_use_absence!(domain, root: ROOT, authority:, confirm_secondary:)
    [nameserver(root: root), "ns.hyp.net"].each do |server|
      result = authority.call(server, domain, "SOA")
      absent = %w[REFUSED NOTAUTH].include?(result[:code]) || (result[:code] == "NXDOMAIN" && result[:aa])
      next if absent && result[:answers].empty?

      # Report the observed response rather than treating every refusal to
      # establish absence as an existing zone. Never re-key on ambiguity.
      detail = "rcode=#{result.fetch(:code)}, aa=#{result.fetch(:aa)}, SOA records=#{result.fetch(:answers).size}"
      # A configured secondary may SERVFAIL before its first transfer.
      # Only the operator can establish that this domain has no old zone
      # to recover; the primary and both validating resolvers must agree.
      if server == "ns.hyp.net" && result[:code] == "SERVFAIL" && result[:aa] == false && result[:answers].empty? &&
         confirm_secondary && confirm_secondary.call(domain, detail)
        next
      end
      raise IOError, "#{domain}: #{server} first-use absence unproved (#{detail}); inspect existing DNS authority and keys"
    end
  end

  # RFC 5155 §9.2: an Opt-Out denial can legitimately omit AD. Do not
  # call it authenticated absence. Require both recursive observations and
  # direct negative DS responses from two IANA-listed registry authorities.
  # No fallback for errors or an existing DS.
  # IANA root zone database, reviewed 2026-12-10. Every admitted apex
  # suffix has a pair of independent registry endpoints.
  REGISTRY_AUTHORITIES = {
    "com" => %w[192.5.6.30 192.33.14.30].freeze,
    "de" => %w[194.0.0.53 194.146.107.6].freeze,
    "net" => %w[192.5.6.30 192.33.14.30].freeze,
    "no" => %w[194.146.106.6 128.39.8.40].freeze,
    "nu" => %w[192.36.144.108 192.36.133.108].freeze,
    "org" => %w[199.19.56.1 199.19.54.1].freeze,
    "uk" => %w[213.248.216.1 103.49.80.1].freeze,
    "us" => %w[156.154.125.70 209.173.58.70].freeze
  }.freeze

  def reviewed_unsigned_delegation?(domain, answers, authority:, confirm:, tlds:)
    tld = domain[/\A[a-z0-9-]+\.([a-z]+)\z/, 1]
    return false unless confirm && tlds.include?(tld) && answers.size == PUBLIC_RESOLVERS.size &&
                        answers.all? { |a| a["Status"] == 0 && [true, false].include?(a["AD"]) && records(a, 43).empty? }

    REGISTRY_AUTHORITIES.fetch(tld).all? do |server|
      result = authority.call(server, domain, "DS")
      result[:code] == "NOERROR" && result[:aa] == true && result[:answers] == []
    end && confirm.call(domain)
  end

  # Explicit temporary policy in the canonical deployment inventory. No DS
  # removal, key removal or DNSSEC downgrade is performed by this check.
  # A domain qualifies only when both recursive and both registry views
  # independently establish the absence of parent DS records.
  def deployment_unsigned_domains(root: ROOT, domains: zone_declarations(root: root).map(&:first),
                                  recursive: method(:query_public), authority: method(:authority_response))
    inventory = YAML.safe_load_file(File.join(root, "RAILS/apps.yml"), aliases: false)
    allowed = inventory.fetch("temporary_unsigned_delegations", [])
    owned = inventory.fetch("owned_domain_facts").keys
    (domains & allowed & owned).select do |domain|
      answers = PUBLIC_RESOLVERS.map { |endpoint| recursive.call(endpoint, domain, "DS") }
      reviewed_unsigned_delegation?(domain, answers, authority:, confirm: ->(_) { true }, tlds: REGISTRY_AUTHORITIES.keys)
    rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, ArgumentError, OpenSSL::SSL::SSLError
      false
    end
  end

  def reviewed_unsigned_net?(domain, answers, authority:, confirm:)
    reviewed_unsigned_delegation?(domain, answers, authority:, confirm:, tlds: ["net"])
  end

  def key_rdata(record)
    flags, protocol, algorithm, key = record.split(/\s+/, 4)
    raise ArgumentError, "malformed DNSKEY" unless flags && protocol == "3" && algorithm && key

    numbers = [Integer(flags), Integer(protocol), Integer(algorithm)]
    raise ArgumentError, "invalid DNSKEY fields" unless numbers[0].between?(0, 65_535) && numbers[2].between?(0, 255)

    numbers.pack("nCC") + Base64.strict_decode64(key.gsub(/\s+/, ""))
  end

  def canonical_keys(keys)
    keys.map { |key| key_rdata(key) }.uniq.sort
  end

  def key_tag(rdata)
    sum = rdata.bytes.each_with_index.sum { |byte, i| i.even? ? byte << 8 : byte }
    (sum + ((sum >> 16) & 0xffff)) & 0xffff
  end

  def owner_wire(domain)
    domain.downcase.split(".").map { |label| [label.bytesize].pack("C") + label }.join.b + "\0"
  end

  def parent_ds_compatible!(domain, keys, recursive: method(:query_public), authority: method(:authority_response), confirm_unsigned: nil, preserve_existing: nil)
    answers = PUBLIC_RESOLVERS.map { |endpoint| recursive.call(endpoint, domain, "DS") }
    compatible = answers.all? do |answer|
      ds = records(answer, 43)
      [0, 3].include?(answer["Status"]) && answer["AD"] == true &&
        (ds.empty? || (answer["Status"] == 0 && ds.any? { |record| ds_matches?(domain, record, keys) }))
    end
    return true if compatible
    return true if reviewed_unsigned_net?(domain, answers, authority:, confirm: confirm_unsigned)
    # Existing-zone preservation is not permission to bootstrap or re-key.
    return true if reviewed_unsigned_delegation?(domain, answers, authority:, confirm: preserve_existing, tlds: REGISTRY_AUTHORITIES.keys)

    detail = PUBLIC_RESOLVERS.zip(answers).map do |endpoint, answer|
      ds = records(answer, 43)
      "#{URI(endpoint).host}: status=#{answer['Status'].inspect}, AD=#{answer['AD'].inspect}, DS=#{ds.empty? ? 'none' : ds.join('; ')}"
    end
    raise IOError, "#{domain}: parent DS conflicts with the signed source or is unverified; #{detail.join(' | ')}"
  end

  # A suggested addition is not a key rollover. Never instruct the operator
  # to publish a DS when an existing parent record or ambiguous answer may
  # require recovery instead. Verify the actual registry referral as well.
  def initial_ds_candidates(domain, root: ROOT, recursive: method(:query_public),
                            authority: method(:authority_response), delegation: method(:parent_nameservers),
                            query: method(:query_authority))
    candidates = ds_records(root:, query:, domains: [domain])
    answers = PUBLIC_RESOLVERS.map { |endpoint| recursive.call(endpoint, domain, "DS") }
    unless answers.all? { |answer| answer["Status"] == 0 && [true, false].include?(answer["AD"]) && records(answer, 43).empty? }
      raise IOError, "#{domain}: parent DS exists or is unverified; preserve current registrar records"
    end

    absent = reviewed_unsigned_delegation?(domain, answers, authority:, confirm: ->(_) { true }, tlds: REGISTRY_AUTHORITIES.keys)
    raise IOError, "#{domain}: registry DS absence unproved; preserve current registrar records" unless absent

    servers = REGISTRY_AUTHORITIES.fetch(domain.split(".").last)
    unless servers.all? { |server| delegation.call(server, domain) == %w[ns.brgen.no ns.hyp.net] }
      raise IOError, "#{domain}: registry delegation differs; correct nameservers before DS publication"
    end

    candidates
  end

  # SOA names are case insensitive; all five numeric fields are unsigned
  # 32-bit values. Matching serials alone cannot prove matching SOAs.
  def canonical_soa(record)
    primary, contact, *numbers = record.split
    unless primary && contact && numbers.size == 5 && numbers.all? { |value| value.match?(/\A\d+\z/) && Integer(value, 10).between?(0, 0xffffffff) }
      raise ArgumentError, "invalid authoritative SOA"
    end

    [primary.downcase.delete_suffix("."), contact.downcase.delete_suffix("."), *numbers.map { |value| Integer(value, 10) }]
  end

  # Export only public KSKs confirmed by both authorities. These are proposals
  # for registrar publication, not evidence of an already complete chain.
  def ds_records(root: ROOT, query: method(:query_authority), domains: zone_declarations(root: root).map(&:first))
    servers = [nameserver(root: root), "ns.hyp.net"]
    domains.flat_map do |domain|
      snapshots = servers.map do |server|
        soa = query.call(server, domain, "SOA")
        keys = query.call(server, domain, "DNSKEY")
        ns = query.call(server, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
        raise IOError, "#{domain}: #{server} incomplete authoritative response" unless soa.one? && keys.any? && ns == %w[ns.brgen.no ns.hyp.net]

        [canonical_soa(soa.first), canonical_keys(keys)]
      end
      raise IOError, "#{domain}: authorities disagree on SOA or DNSKEY" unless snapshots.uniq.one?

      keys = snapshots.first.last.select { |key| key.unpack1("n") == 257 && key.getbyte(3) != 1 }
      raise IOError, "#{domain}: no exportable KSK" if keys.empty?

      keys.map { |key| "#{domain}. IN DS #{key_tag(key)} #{key.getbyte(3)} 2 #{Digest::SHA256.hexdigest(owner_wire(domain) + key)}" }
    end
  end

  # RFC 4034: DS hashes the canonical owner name followed by DNSKEY RDATA.
  # Compare the whole digest, not just the collision-prone key tag.
  def ds_matches?(domain, ds, keys)
    tag, algorithm, kind, digest = ds.split(/\s+/, 4)
    return false unless digest && %w[2 4].include?(kind)

    owner = owner_wire(domain)
    keys.any? do |key|
      rdata = key_rdata(key)
      next false unless rdata.unpack1("n") & 256 != 0 && rdata.getbyte(3) == Integer(algorithm)
      next false if rdata.getbyte(3) == 1 # obsolete RSA/MD5 has a different tag rule

      keytag = key_tag(rdata)
      hash = kind == "2" ? Digest::SHA256 : Digest::SHA384
      keytag == Integer(tag) && hash.hexdigest(owner + rdata).casecmp?(digest.delete(" "))
    end
  end

  def authority_findings(root: ROOT, query: method(:query_authority), recursive: method(:query_public), domains: zone_declarations(root: root).map(&:first), unsigned: [])
    report = { replication: [], dnssec: [] }
    servers = [nameserver(root: root), "ns.hyp.net"]
    domains.each do |domain|
      snapshots = authority_zone_snapshots(domain, servers, query: query, report: report)
      verify_delegated_ds(domain, snapshots:, recursive:, unsigned:, report: report)
    rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, ArgumentError, OpenSSL::SSL::SSLError => error
      report[:replication] << "#{domain}: authoritative check failed: #{error.message}"
    end
    report
  end

  # Fetch SOA, DNSKEY and NS from every authority and record replication
  # drift; returns the snapshots for the delegated DS verification.
  def authority_zone_snapshots(domain, servers, query:, report:)
    snapshots = servers.map do |server|
      soa = query.call(server, domain, "SOA")
      keys = query.call(server, domain, "DNSKEY")
      ns = query.call(server, domain, "NS").map { |n| n.downcase.delete_suffix(".") }.sort
      serial = soa.one? && soa.first.split.fetch(2, "")
      raise IOError, "#{server}: missing authoritative SOA or DNSKEY" unless serial && serial.match?(/\A\d+\z/) && Integer(serial).between?(0, 0xffffffff) && keys.any?
      serial = Integer(serial)
      raise IOError, "#{server}: unexpected authoritative NS set" unless ns == %w[ns.brgen.no ns.hyp.net]

      [serial, keys.map { |key| key_rdata(key) }.uniq.sort, keys, canonical_soa(soa.first)]
    end
    if !snapshots.map(&:first).uniq.one?
      report[:replication] << "#{domain}: authoritative SOA serial mismatch"
    elsif !snapshots.map(&:last).uniq.one?
      report[:replication] << "#{domain}: authoritative SOA fields differ despite matching serial"
    end
    report[:replication] << "#{domain}: authoritative DNSKEY mismatch" unless snapshots.map { |row| row[1] }.uniq.one?
    snapshots
  end

  def verify_delegated_ds(domain, snapshots:, recursive:, unsigned:, report:)
    PUBLIC_RESOLVERS.each do |endpoint|
      answer = recursive.call(endpoint, domain, "DS")
      ds = records(answer, 43)
      next if unsigned.include?(domain) && answer["Status"] == 0 && [true, false].include?(answer["AD"]) && ds.empty?

      unless answer["Status"] == 0 && answer["AD"] == true &&
             snapshots.all? { |row| ds.any? { |record| ds_matches?(domain, record, row[2]) } }
        report[:dnssec] << "#{domain}: #{URI(endpoint).host}: no authenticated SHA-256/SHA-384 DS matches both authoritative key sets"
      end
    rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, ArgumentError, OpenSSL::SSL::SSLError => error
      report[:dnssec] << "#{domain}: #{URI(endpoint).host}: DS verification unavailable: #{error.message}"
    end
  end

  def authoritative_errors(**options)
    authority_findings(**options).values.flatten
  end

  def run(argv)
    if Master::ProductionHost.detected?
      warn "dns0: REFUSED on production"
      return 1
    end
    unless [["--check"], ["--public"]].include?(argv)
      warn "usage: ruby MASTER/tools/openbsd/static_dns.rb --check | --public"
      return 1
    end

    findings = errors
    if argv == ["--public"] && findings.empty?
      findings += registry_delegation_errors
      findings += primary_glue_errors
      findings += public_errors
      findings += authoritative_errors
    end
    findings.each { |finding| warn "dns0: #{finding}" }
    scope = argv == ["--public"] ? "static, recursive and authoritative DNSSEC checks" : "static relationships; native syntax and live DNS unverified"
    puts "dns0: #{findings.empty? ? 'PASS' : 'FAIL'} #{scope}"
    findings.empty? ? 0 : 1
  rescue ArgumentError, SystemCallError => e
    warn "dns0: #{e.message}"
    1
  end
end

exit StaticDns.run(ARGV) if $PROGRAM_NAME == __FILE__
