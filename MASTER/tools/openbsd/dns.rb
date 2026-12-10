#!/usr/bin/env ruby
# frozen_string_literal: true

require "yaml"
require "json"
require "net/http"
require_relative "../../lib/master/production_host"

# Inspect the native files, never generate or change them.
# This checks relationships in our literal source format, not DNS grammar.
module StaticDns
  ROOT = File.expand_path("../../..", __dir__)
  NSD_CONF = "OPENBSD/mirror/var/nsd/etc/nsd.conf"
  ZONES_DIR = "OPENBSD/mirror/var/nsd/zones/master"
  ACME_CONF = "OPENBSD/mirror/etc/acme-client.conf"
  # Independent recursive resolvers for public delegation checks.
  PUBLIC_RESOLVERS = %w[1.1.1.1 9.9.9.9].freeze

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
    read(ACME_CONF, root: root).scan(/^domain\s+"([^"]+)"\s*\{(.*?)^\}/m).to_h do |domain, body|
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

  def zone_file_errors(root)
    zone_paths(root: root).flat_map do |path|
      domain = File.basename(path, ".zone")
      body = File.read(path, encoding: "UTF-8")
      errors = []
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
    owned = YAML.safe_load_file(File.join(root, "RAILS/apps.yml"), aliases: false).fetch("owned_domain_facts").keys
    certs = certificates(root: root).keys
    (owned - declared).map { |d| "#{d}: owned Slave-DNS zone missing" } +
      (declared - owned).map { |d| "#{d}: zone outside Slave-DNS inventory" } +
      (owned - certs).map { |d| "#{d}: certificate declaration missing" } +
      (certs - owned).map { |d| "#{d}: certificate outside Slave-DNS inventory" }
  end

  # Two validating recursive resolvers report AD; native authoritative checks
  # and the registrar remain separate. Never infer security from DNSKEY alone.
  DOH = ["https://dns.google/resolve", "https://cloudflare-dns.com/dns-query"].freeze

  def query_public(endpoint, domain, type)
    uri = URI(endpoint)
    uri.query = URI.encode_www_form(name: domain, type: type, do: "1", cd: "0")
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 4, read_timeout: 5, max_retries: 0) do |http|
      http.get(uri.request_uri, "Accept" => "application/dns-json")
    end
    raise IOError, "DNS HTTPS status #{response.code}" unless response.code == "200"

    JSON.parse(response.body)
  end

  def records(answer, type)
    Array(answer.fetch("Answer", [])).select { |rr| rr["type"] == type }.map { |rr| rr.fetch("data") }
  end

  def public_errors(root: ROOT, query: method(:query_public))
    zone_declarations(root: root).flat_map do |domain, _|
      DOH.flat_map do |endpoint|
        begin
          soa = query.call(endpoint, domain, "SOA")
          ds = query.call(endpoint, domain, "DS")
          keys = query.call(endpoint, domain, "DNSKEY")
          ns = query.call(endpoint, domain, "NS")
          errors = []
          errors << "SOA not authenticated" unless soa["Status"] == 0 && soa["AD"] == true && records(soa, 6).one?
          errors << "parent DS not authenticated" unless ds["Status"] == 0 && ds["AD"] == true && records(ds, 43).any?
          errors << "DNSKEY not authenticated" unless keys["Status"] == 0 && keys["AD"] == true && records(keys, 48).any?
          errors << "delegation differs" unless ns["Status"] == 0 && ns["AD"] == true && records(ns, 2).map { |n| n.downcase.delete_suffix(".") }.sort == %w[ns.brgen.no ns.hyp.net]
          errors.map { |message| "#{domain} #{URI(endpoint).host}: #{message}" }
        rescue IOError, SystemCallError, SocketError, Timeout::Error, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
          ["#{domain} #{URI(endpoint).host}: query failed (#{error.class})"]
        end
      end
    end
  end

  def run(argv)
    if Master::ProductionHost.detected?
      warn "dns0: REFUSED on production"
      return 1
    end
    unless [["--check"], ["--public"]].include?(argv)
      warn "usage: ruby MASTER/tools/openbsd/dns.rb --check | --public"
      return 1
    end

    findings = errors
    findings += public_errors if argv == ["--public"] && findings.empty?
    findings.each { |finding| warn "dns0: #{finding}" }
    scope = argv == ["--public"] ? "static and public recursive DNSSEC checks; authoritative serials unverified" : "static relationships; native syntax and live DNS unverified"
    puts "dns0: #{findings.empty? ? 'PASS' : 'FAIL'} #{scope}"
    findings.empty? ? 0 : 1
  rescue ArgumentError, SystemCallError => e
    warn "dns0: #{e.message}"
    1
  end
end

exit StaticDns.run(ARGV) if $PROGRAM_NAME == __FILE__
