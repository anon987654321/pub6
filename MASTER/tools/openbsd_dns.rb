#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../lib/master/production_host"

# Inspect the native files, never generate or change them.
# This checks relationships in our literal source format, not DNS grammar.
module StaticDns
  ROOT = File.expand_path("../..", __dir__)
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

  # Infrastructure and the restaurant demo are not Brgen verticals.
  def city_zones(root: ROOT)
    zones(root: root).slice(*certificates(root: root).keys).to_h do |domain, labels|
      other = %w[@ www mail ns]
      other << "mrd" if domain == "brgen.no"
      [domain, labels - other]
    end
  end

  def errors(root: ROOT)
    nameserver(root: root)
    declared = zone_declarations(root: root)
    files = zones(root: root)
    errors = declaration_errors(root, declared, files)
    errors.concat(zone_record_errors(root))
    errors.concat(certificate_errors(root, files))
    errors
  end

  # nsd.conf must name every zone file exactly once with the signed name.
  def declaration_errors(root, declared, files)
    names = declared.map(&:first)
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

  # Every zone file declares its own origin, one SOA, two apex
  # nameservers, one apex SPF record and one DMARC record.
  def zone_record_errors(root)
    zone_paths(root: root).filter_map do |path|
      domain = File.basename(path, ".zone")
      body = File.read(path, encoding: "UTF-8")
      issues = []
      issues << "#{domain}: origin mismatch" unless body[/^\$ORIGIN\s+(\S+)/, 1] == "#{domain}."
      issues << "#{domain}: expected one apex SOA" unless body.scan(/^@\s+IN\s+SOA\s+/).size == 1
      issues << "#{domain}: expected two distinct apex nameservers" unless body.scan(/^@\s+IN\s+NS\s+(\S+)/).flatten.uniq.size == 2
      issues << "#{domain}: expected one apex SPF record" unless body.scan(/^@\s+IN\s+TXT\s+"v=spf1\b/).size == 1
      issues << "#{domain}: expected one DMARC record" unless body.scan(/^_dmarc\s+IN\s+TXT\b/).size == 1
      issues
    end.flatten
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

  def run(argv)
    if Master::ProductionHost.detected?
      warn "dns0: REFUSED on production"
      return 1
    end
    unless argv == ["--check"]
      warn "usage: ruby MASTER/tools/openbsd_dns.rb --check"
      return 1
    end

    findings = errors
    findings.each { |finding| warn "dns0: #{finding}" }
    puts "dns0: #{findings.empty? ? 'PASS' : 'FAIL'} static relationships; native syntax and live DNS unverified"
    findings.empty? ? 0 : 1
  rescue ArgumentError, SystemCallError => e
    warn "dns0: #{e.message}"
    1
  end
end

exit StaticDns.run(ARGV) if $PROGRAM_NAME == __FILE__
