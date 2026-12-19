# frozen_string_literal: true

require "pathname"
require "yaml"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../support/check_result"
require_relative "../../../tools/openbsd/static_dns"
require_relative "../../../lib/master/production_host"

module Deploy
  class DomainAlignmentCheck
    ROOT = Pathname.new(File.expand_path("../../../..", __dir__))
    REGISTRY = ROOT.join("RAILS", "brgen", "lib", "brgen", "domain_registry.rb")
    CITY_CATALOGUE = ROOT.join("RAILS", "brgen", "config", "cities.yml")
    RELAYD = ROOT.join("OPENBSD", "mirror", "etc", "relayd.conf")
    COMMON_SUBAPPS = %w[radio dating tv takeaway maps messenger].freeze
    MASTER_ONLY_SUBAPPS = %w[ai].freeze

    def self.run
      new.run
    end

    def run
      result = CheckResult.new
      # Read actual address records from the static mirror.
      openbsd = StaticDns.city_zones
      registry = parse_registry_entries
      routes = parse_registry_subdomains

      owned = YAML.safe_load_file(ROOT.join("RAILS", "apps.yml"), aliases: false).fetch("owned_domain_facts").keys
      check_domains(result, registry.slice(*owned), openbsd)
      StaticDns.errors.each { |error| result.fail(error) }
      check_route_labels(result, routes)
      Inventory.new(root: ROOT.to_s).mirror_errors.each { |error| result.fail(error) }
      relayd_keys = parse_relayd_keypairs
      check_certificate_inventory(result)
      check_live_certificate_routes(result, relayd_keys)
      result.checked!(registry.size)

      # Derived, for the same reason the port table above it is. A literal list
      # of the four app apexes stood here -- the last hardcoded fleet list
      # inside the check whose whole purpose is proving the fleet agrees.
      # A fourth app would have shipped with no keypair assertion and the check would
      # have passed, which is exactly how relayd.conf drifted unnoticed for ports.
      live_apexes.each do |dom|
        result.fail("relayd.conf missing tls keypair for #{dom}") unless relayd_keys.include?(dom)
      end

      live_domains_check(result, registry.keys, relayd_keys)

      result
    end

    private

    def check_certificate_inventory(result)
      owned = YAML.safe_load_file(ROOT.join("RAILS", "apps.yml"), aliases: false).fetch("owned_domain_facts").keys
      check_certificate_ownership(result, owned, StaticDns.certificates.keys, StaticDns.zones)
    end

    def check_certificate_ownership(result, owned, configured, zones)
      (configured - owned).each { |domain| result.fail("ACME: #{domain} absent from owned domain inventory") }
      (owned - configured).each do |domain|
        if zones.fetch(domain, []).include?("@")
          result.fail("ACME: owned #{domain} has DNS source but no certificate declaration")
        else
          result.incomplete!("ACME: owned #{domain} has no verified zone or certificate declaration")
        end
      end
      result.checked!(owned.size)
    end

    def check_live_certificate_routes(result, keypairs, certificates = StaticDns.certificates, text = RELAYD.read)
      routes = text.scan(/^\s*pass request header "Host" value "([^"]+)" forward to <([^>]+)>\s*$/)
      result.fail("relayd: unmatched requests must be blocked") unless text.match?(/^\s*block request\s*$/) &&
        !text.match?(/^\s*pass\s*$/)
      owners = Inventory.new(root: ROOT.to_s).apps.to_h { |app| [app.domain, app.name] }
      (certificates.keys - keypairs).each { |domain| result.fail("relayd: missing configured keypair #{domain}") }
      certificates.slice(*keypairs).each do |domain, names|
        ([domain] + names).each do |host|
          backend = owners.fetch(host) { owners.fetch(domain) { domain == "bsdports.net" ? "bsdports" : "brgen" } }
          [host, "#{host}:443"].each do |name|
            result.fail("relayd: #{name} must route only to #{backend}") unless
              routes.select { |value, _| value == name }.map(&:last) == [backend]
          end
        end
      end
    end

    def check_domains(result, registry, openbsd)
      missing_dns = registry.keys - openbsd.keys
      result.fail("domain set mismatch: missing DNS #{missing_dns.sort.join(', ')}") if missing_dns.any?

      registry.each do |domain, marketplace_subdomain|
        expected = expected_subdomains_for(domain, marketplace_subdomain)
        actual = openbsd.fetch(domain, [])
        missing = expected - actual
        extra = actual - expected
        result.fail("#{domain}: DNS missing #{missing.join(', ')}") if missing.any?
        result.fail("#{domain}: DNS extra #{extra.join(', ')}") if extra.any?
      end
    end

    def check_route_labels(result, routes)
      %w[tv dating takeaway maps messenger].each do |subapp|
        routes.fetch(subapp.to_sym).each do |label|
          next if COMMON_SUBAPPS.include?(label) || MASTER_ONLY_SUBAPPS.include?(label)

          result.fail("routes #{subapp} lists unknown label #{label}")
        end
      end

      # The key stays :playlist — that is the engine, and the engine keeps its
      # name. The labels are the hosts: radio since 2026-09-12, playlist again
      # since 2026-11-19 as the engine's second host.
      routes.fetch(:playlist).each do |label|
        next if %w[radio playlist].include?(label)

        result.fail("routes radio lists unknown label #{label}")
      end
    end

    # LIVE_DOMAINS must be exactly the city apexes relayd holds a keypair for.
    #
    # It is the list the layout iterates to draw the city network, so it decides
    # what a visitor can click. Both directions of drift are real and both have
    # happened:
    #
    #   too many  a domain in the list that relayd will not serve is a link to a
    #             TLS handshake failure, which a browser reports as an attack.
    #   too few   a domain relayd serves and the list omits is a city nobody can
    #             reach from the site.
    #
    # Source, not network. relayd.conf is tracked and is what gets installed, so
    # this holds off the deploy host and in CI — and a check that needed DNS to run
    # would be the kind that passes having measured nothing.
    def live_domains_check(result, registry_domains, relayd_keys)
      declared = extract_constant(REGISTRY.read, "LIVE_DOMAINS")

      certified = registry_domains & relayd_keys

      unknown = declared - registry_domains
      result.fail("LIVE_DOMAINS names #{unknown.join(', ')}, absent from ENTRIES") if unknown.any?

      missing = certified - declared
      extra = declared - certified - unknown

      if missing.any?
        result.fail("LIVE_DOMAINS omits #{missing.sort.join(', ')} - relayd.conf has a tls keypair " \
                    "for each, so they serve and nothing links them")
      end
      if extra.any?
        result.fail("LIVE_DOMAINS names #{extra.sort.join(', ')} with no tls keypair in relayd.conf - " \
                    "the city network links a hostname that refuses TLS")
      end

      result.checked!(declared.size)
    end

    # Every domain that terminates TLS on vm23: one per app in apps.yml, master's
    # ai.brgen.no among them.
    def live_apexes
      Inventory.new(root: ROOT.to_s).apps.map(&:domain).compact.uniq
    rescue StandardError => e
      raise "domain_alignment: inventory unreadable: #{e.class}: #{e.message}"
    end

    def parse_registry_entries
      # ENTRIES derives from CITY_RECORDS, which loads this catalogue, so the
      # catalogue is the registry's source of truth.
      records = YAML.safe_load_file(CITY_CATALOGUE, aliases: false)
      records.to_h { |record| [record.fetch("domain"), record.fetch("marketplace_subdomain")] }
    end

    def parse_registry_subdomains
      text = REGISTRY.read

      {
        tv: extract_constant(text, "TV_SUBDOMAINS"),
        dating: extract_constant(text, "DATING_SUBDOMAINS"),
        playlist: extract_constant(text, "PLAYLIST_SUBDOMAINS"),
        takeaway: extract_constant(text, "TAKEAWAY_SUBDOMAINS"),
        maps: extract_constant(text, "MAPS_SUBDOMAINS"),
        messenger: extract_constant(text, "MESSENGER_SUBDOMAINS"),
      }
    end

    def extract_constant(text, name)
      match = text.match(/#{name}\s*=\s*%w\[([^\]]+)\]/)
      raise "missing #{name} in domain_registry.rb" unless match

      # reject(&:empty?), because a %w[] wrapped across lines starts with a
      # newline and split leaves an empty first element — which then compares
      # unequal against every real list and fails the check on formatting.
      match[1].split(/\s+/).reject(&:empty?)
    end

    def expected_subdomains_for(domain, marketplace_subdomain)
      # The marketplace subdomain is the only translated one — it comes from the
      # registry row (markedsplass, marknadsplats, marktplatz, mercato, ...).
      # Everything else is the same word in every city.
      subs = [marketplace_subdomain, *COMMON_SUBAPPS]
      if domain == "brgen.no"
        subs << "ai"
        # playlist.brgen.no: the radio engine's second host, restored 2026-11-19.
        # brgen.no only — the other cities keep radio.<city> alone.
        subs << "playlist"
      end
      subs.uniq
    end

    # A keypair line behind a hash mark is a certificate relayd does not load,
    # and counting it would call a city live that refuses TLS.
    def parse_relayd_keypairs(text = RELAYD.exist? ? RELAYD.read : "")
      text.each_line.flat_map { |line| line.sub(/#.*/, "").scan(/tls keypair "([^"]+)"/) }.flatten
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "domain_alignment: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::DomainAlignmentCheck.run
  exit result.render_exit_code("domain_alignment: source checks passed")
end
