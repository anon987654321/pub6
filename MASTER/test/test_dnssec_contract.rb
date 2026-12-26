# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "open3"
require "tmpdir"
require_relative "../tools/openbsd/static_dns"
require_relative "../tools/rails/operator/release"

class DnssecContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_active_zones_certificates_and_ownership_agree
    expected = %w[amber.nu brgen.no bsdports.net bsdports.org cardff.uk denvr.us
                  edinbrgh.uk frankfrt.de lndon.uk lsangeles.com oshlo.no stvanger.no
                  trndheim.no wshingtondc.com]
    assert_equal expected.sort, StaticDns.zone_declarations(root: ROOT).map(&:first).sort
    assert_equal expected.sort, StaticDns.certificates(root: ROOT).keys.sort
    assert_empty StaticDns.errors(root: ROOT)
  end

  def test_dormant_domains_remain_outside_production_dns_and_tls
    inventory = YAML.safe_load_file(File.join(ROOT, "RAILS/apps.yml"))
    owned = inventory.fetch("owned_domain_facts").keys
    cities = YAML.safe_load_file(File.join(ROOT, "RAILS/brgen/config/cities.yml")).map { |city| city.fetch("domain") }
    former = inventory.fetch("dormant_domain_history").fetch("former_non_city_domains")
    dormant = cities - owned
    assert_equal 43, cities.size
    assert_equal 32, dormant.size
    assert_equal 13, former.size
    assert_empty former & owned
    assert_empty former & cities
    excluded = dormant + former
    assert_empty excluded & StaticDns.zones(root: ROOT).keys
    assert_empty excluded & StaticDns.certificates(root: ROOT).keys
    assert_empty excluded & StaticDns.zone_declarations(root: ROOT).map(&:first)
    relayd = File.read(File.join(ROOT, "OPENBSD/mirror/etc/relayd.conf"))
    hosts = relayd.scan(/(?:tls keypair|pass request header "Host" value) "([^"]+)"/).flatten
    assert_empty hosts.select { |host| excluded.any? { |domain| host.delete_suffix(":443") == domain || host.delete_suffix(":443").end_with?(".#{domain}") } }
  end

  def test_admitted_zones_restrict_certificate_issuance
    expected = [
      ['@', '0', 'iodef', 'mailto:hostmaster@brgen.no'],
      ['@', '0', 'issue', 'letsencrypt.org'],
      ['@', '0', 'issuewild', ';']
    ]
    StaticDns.zone_paths(root: ROOT).each do |path|
      records = File.read(path).scan(/^\s*(\S+)[ \t]+(?:\d+[ \t]+)?IN[ \t]+CAA[ \t]+(\d+)[ \t]+(\S+)[ \t]+"([^"]*)"/i)
      assert_equal expected, records.sort, File.basename(path)
    end
  end

  def test_temporary_unsigned_policy_requires_independent_ds_absence
    empty = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    authority = ->(*) { { code: "NOERROR", aa: true, answers: [] } }
    assert_equal ["brgen.no"], StaticDns.deployment_unsigned_domains(root: ROOT, domains: %w[brgen.no retired.no], recursive: empty, authority: authority)
    assert_empty StaticDns.deployment_unsigned_domains(root: ROOT, domains: ["brgen.no"], recursive: empty, authority: ->(*) { { code: "SERVFAIL", aa: false, answers: [] } })
    existing = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_empty StaticDns.deployment_unsigned_domains(root: ROOT, domains: ["brgen.no"], recursive: existing, authority: authority)
  end

  def test_unsigned_admission_does_not_bypass_resolution_or_wrong_addresses
    domain = "brgen.no"
    ip = StaticDns.nameserver(root: ROOT)
    query = lambda do |_, _, type|
      records = { "SOA" => [6, ["ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 3600"]],
                  "NS" => [2, %w[ns.brgen.no. ns.hyp.net.]], "DNSKEY" => [48, ["257 3 13 YQ=="]],
                  "DS" => [43, []], "A" => [1, [ip]], "AAAA" => [28, []] }
      code, values = records.fetch(type)
      { "Status" => 0, "AD" => false, "Answer" => values.map { |value| { "type" => code, "data" => value } } }
    end
    assert_empty StaticDns.public_errors(root: ROOT, domains: [domain], query: query, unsigned: [domain])
    refute_empty StaticDns.public_errors(root: ROOT, domains: [domain], query: query)
    assert_empty StaticDns.address_errors(["ai.brgen.no"], root: ROOT, query: query, unsigned: [domain])
    refute_empty StaticDns.address_errors(["ai.brgen.no"], root: ROOT, query: query)
    unavailable = ->(endpoint, host, type) { type == "SOA" ? { "Status" => 2 } : query.call(endpoint, host, type) }
    refute_empty StaticDns.public_errors(root: ROOT, domains: [domain], query: unavailable, unsigned: [domain])
    wrong = ->(endpoint, host, type) { type == "A" ? { "Status" => 0, "AD" => false, "Answer" => [{ "type" => 1, "data" => "192.0.2.9" }] } : query.call(endpoint, host, type) }
    refute_empty StaticDns.address_errors([domain], root: ROOT, query: wrong, unsigned: [domain])
    refute_empty StaticDns.address_errors(["notbrgen.no"], root: ROOT, query: query, unsigned: [domain])
  end

  def test_public_verification_requires_ad_and_ds_at_both_resolvers
    query = lambda do |endpoint, domain, type|
      data = { "SOA" => [6, ["ns.brgen.no. hostmaster.example. 1 2 3 4 5"]],
               "DS" => [43, ["123 13 2 abc"]],
               "DNSKEY" => [48, ["257 3 13 abc"]],
               "NS" => [2, %w[ns.brgen.no. ns.hyp.net.]] }
      code, records = data.fetch(type)
      { "Status" => 0, "AD" => true, "Answer" => records.map { |r| { "type" => code, "data" => r } } }
    end
    assert_empty StaticDns.public_errors(root: ROOT, query: query)
    broken = lambda do |endpoint, domain, type|
      answer = query.call(endpoint, domain, type)
      answer["Answer"] = [] if domain == "amber.nu" && type == "DS"
      answer["AD"] = false if domain == "brgen.no" && type == "SOA" && endpoint.include?("cloudflare")
      answer
    end
    findings = StaticDns.public_errors(root: ROOT, query: broken)
    assert_equal 3, findings.size
    assert_equal 2, findings.count { |line| line.include?("amber.nu") && line.include?("parent DS") }
    assert findings.any? { |line| line.include?("brgen.no") && line.include?("SOA not authenticated") }
  end

  def test_ds_digest_is_bound_to_domain_and_complete_key
    key = "257 3 13 #{Base64.strict_encode64("fixture-public-key")}"
    raw = StaticDns.key_rdata(key)
    sum = raw.bytes.each_with_index.sum { |byte, i| i.even? ? byte << 8 : byte }
    tag = (sum + ((sum >> 16) & 0xffff)) & 0xffff
    owner = "\x05amber\x02nu\x00".b
    ds = "#{tag} 13 2 #{Digest::SHA256.hexdigest(owner + raw)}"
    assert StaticDns.ds_matches?("amber.nu", ds, [key])
    refute StaticDns.ds_matches?("brgen.no", ds, [key])
    refute StaticDns.ds_matches?("amber.nu", ds, ["257 3 13 #{Base64.strict_encode64("other-key")}"])
    refute StaticDns.ds_matches?("amber.nu", ds.sub(" 13 2 ", " 13 1 "), [key])
  end

  def test_soa_contact_repair_only_admits_exact_contact_and_serial_change
    before = "$ORIGIN oshlo.no.\n@ IN SOA ns.brgen.no. hostmaster.oshlo.no. (\n    2026091201 1800 900 604800 86400)\n@ IN MX 0 .\n@ IN A 192.0.2.1\n"
    after = before.sub("hostmaster.oshlo.no.", "hostmaster.brgen.no.").sub("2026091201", "2026121002")
    assert StaticDns.soa_contact_update?("oshlo.no", before, after)
    refute StaticDns.soa_contact_update?("oshlo.no", before, after.sub("192.0.2.1", "192.0.2.2"))
    refute StaticDns.soa_contact_update?("oshlo.no", before, after.sub("2026121002", "2026091201"))
    refute StaticDns.soa_contact_update?("oshlo.no", before, after.sub("hostmaster.brgen.no.", "other.brgen.no."))
    refute StaticDns.soa_contact_update?("oshlo.no", before.sub("@ IN MX 0 .", "@ IN MX 10 mail.oshlo.no."), after)
  end

  def test_zone_source_metadata_repair_preserves_literal_records_and_primary_glue
    before = "$ORIGIN brgen.no.\n$TTL 3600\n@ IN SOA ns.brgen.no. hostmaster.brgen.no. (\n    42 1800 900 604800 86400)\nns IN A 192.0.2.1\n@ IN MX 10 mail.brgen.no.\n@ IN TXT \"v=spf1 -all; fixture\"\n"
    after = "; documented source\n\n" + before.gsub("\n", " \r\n")
    assert StaticDns.soa_contact_update?("brgen.no", before, after)
    refute StaticDns.soa_contact_update?("brgen.no", before, after.sub("192.0.2.1", "192.0.2.2"))
    refute StaticDns.soa_contact_update?("brgen.no", before, after.sub("10 mail", "20 mail"))
    refute StaticDns.soa_contact_update?("brgen.no", before, after.sub("spf1 -all", "spf1 ~all"))
    refute StaticDns.soa_contact_update?("brgen.no", before, after.sub("ns IN A", " ns IN A"))
    refute StaticDns.soa_contact_update?("brgen.no", before, after.sub("42 1800", "41 1800"))
    assert_nil StaticDns.literal_zone_body("@ IN TXT \"multi\n; not a comment\nline\"\n")
    assert_nil StaticDns.literal_zone_body("@ IN TXT \"escaped\\\"quote\"\n")
    assert_nil StaticDns.literal_zone_body("$INCLUDE /tmp/other\n")
    assert_nil StaticDns.literal_zone_body("\xff".b)
  end

  def test_all_active_soa_contacts_use_existing_mail_domain
    StaticDns.zone_paths(root: ROOT).each do |path|
      assert_match(/^@ IN SOA ns\.brgen\.no\. hostmaster\.brgen\.no\. /, File.read(path), path)
    end
    assert_match(/^hostmaster@brgen\.no\s+\S+/, File.read(File.join(ROOT, "OPENBSD/mirror/etc/mail/virtuals")))
  end

  def test_initial_ds_candidates_require_no_existing_parent_ds_and_matching_delegation
    domain = "brgen.no"
    key = "257 3 13 #{Base64.strict_encode64("fixture")}"
    query = lambda do |server, name, type|
      case type
      when "SOA" then ["ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 3600"]
      when "DNSKEY" then [key]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    empty = ->(*) { { code: "NOERROR", aa: true, answers: [] } }
    referral = ->(*) { %w[ns.brgen.no ns.hyp.net] }
    args = { root: ROOT, recursive: unsigned, authority: empty, delegation: referral, query: query }
    candidates = StaticDns.initial_ds_candidates(domain, **args)
    assert_equal 1, candidates.size
    assert_match(/\Abrgen\.no\. IN DS \d+ 13 2 [a-f0-9]{64}\z/, candidates.first)
    existing = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_raises(IOError) { StaticDns.initial_ds_candidates(domain, **args.merge(recursive: existing)) }
    assert_raises(IOError) { StaticDns.initial_ds_candidates(domain, **args.merge(authority: ->(*) { { code: "SERVFAIL", aa: false, answers: [] } })) }
    assert_raises(IOError) { StaticDns.initial_ds_candidates(domain, **args.merge(delegation: ->(*) { ["ns1.hyp.net"] })) }
    assert_raises(IOError) { StaticDns.initial_ds_candidates(domain, **args.merge(query: ->(*) { raise IOError, "secondary unavailable" })) }
  end

  def test_registry_delegation_and_primary_glue_are_independent_of_dnssec
    ip = StaticDns.nameserver(root: ROOT)
    calls = []
    query = lambda do |server, domain|
      calls << [server, domain]
      names = domain == "oshlo.no" ? %w[ns1.hyp.net ns2.hyp.net] : %w[ns.brgen.no ns.hyp.net]
      { names: names, glue: { "A" => [ip], "AAAA" => [] } }
    end
    findings = StaticDns.registry_delegation_errors(root: ROOT, domains: %w[brgen.no oshlo.no amber.nu], query: query)
    assert_equal 6, calls.size
    assert_equal 2, findings.size
    assert findings.all? { |line| line.start_with?("oshlo.no:") && line.include?("ns1.hyp.net") }
    assert_empty StaticDns.registry_delegation_errors(root: ROOT, domains: ["brgen.no"], query: query)
    stale = ->(*) { { names: %w[ns.brgen.no ns.hyp.net], glue: { "A" => ["192.0.2.9"], "AAAA" => [] } } }
    assert_equal 2, StaticDns.registry_delegation_errors(root: ROOT, domains: ["brgen.no"], query: stale).size
    assert_equal 2, StaticDns.registry_delegation_errors(root: ROOT, domains: ["brgen.no"], query: ->(*) { raise IOError, "timeout" }).size
  end

  def test_parent_referral_parser_ignores_unrelated_additional_records
    data = <<~DNS
      brgen.no. 3600 IN NS ns.hyp.net.
      brgen.no. 3600 IN NS NS.BRGEN.NO.
      ns.brgen.no. 3600 IN A 192.0.2.1
      ns.hyp.net. 3600 IN A 192.0.2.2
      ns.brgen.no. 3600 IN AAAA 2001:db8::1
    DNS
    referral = StaticDns.parse_parent_referral(data, "brgen.no")
    assert_equal %w[ns.brgen.no ns.hyp.net], referral.fetch(:names)
    assert_equal({ "A" => ["192.0.2.1"], "AAAA" => ["2001:db8::1"] }, referral.fetch(:glue))
    assert_raises(IOError) { StaticDns.parse_parent_referral("", "brgen.no") }
  end

  def test_primary_glue_must_match_at_both_authorities
    ip = StaticDns.nameserver(root: ROOT)
    query = ->(server, name, type) { type == "A" ? [ip] : [] }
    assert_empty StaticDns.primary_glue_errors(root: ROOT, query: query)
    stale = ->(server, name, type) { type == "A" ? [server == "ns.hyp.net" ? "192.0.2.9" : ip] : [] }
    assert_equal 1, StaticDns.primary_glue_errors(root: ROOT, query: stale).size
  end

  def test_replica_admission_requires_matching_complete_soa_not_only_serial
    domain = "brgen.no"
    key = "257 3 13 #{Base64.strict_encode64("fixture")}"
    query = lambda do |server, _, type|
      case type
      when "SOA"
        contact = server == "ns.hyp.net" ? "stale.brgen.no." : "hostmaster.brgen.no."
        ["ns.brgen.no. #{contact} 42 3600 600 86400 3600"]
      when "DNSKEY" then [key]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    report = StaticDns.authority_findings(root: ROOT, domains: [domain], query: query, recursive: unsigned, unsigned: [domain])
    assert_equal ["#{domain}: authoritative SOA fields differ despite matching serial"], report.fetch(:replication)
    assert_raises(IOError) { StaticDns.ds_records(root: ROOT, domains: [domain], query: query) }
    assert_equal StaticDns.canonical_soa("NS.BRGEN.NO. HOSTMASTER.BRGEN.NO. 42 3600 600 86400 3600"),
                 StaticDns.canonical_soa("ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 3600")
    assert_raises(ArgumentError) { StaticDns.canonical_soa("ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 4294967296") }
  end

  def test_unsigned_replicas_are_not_reported_as_replication_failures
    key = "257 3 13 #{Base64.strict_encode64("fixture")}"
    query = lambda do |server, domain, type|
      case type
      when "SOA" then ["ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 3600"]
      when "DNSKEY" then [key]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    report = StaticDns.authority_findings(root: ROOT, domains: ["brgen.no"], query: query, recursive: unsigned)
    assert_empty report.fetch(:replication)
    assert_equal 2, report.fetch(:dnssec).size
    unavailable = ->(*) { raise IOError, "timeout" }
    report = StaticDns.authority_findings(root: ROOT, domains: ["brgen.no"], query: query, recursive: unavailable)
    assert_empty report.fetch(:replication)
    assert_equal 2, report.fetch(:dnssec).size
  end

  def test_authoritative_disagreement_cannot_pass
    key = "257 3 13 #{Base64.strict_encode64("fixture")}"
    query = lambda do |server, domain, type|
      case type
      when "SOA" then ["ns.brgen.no. hostmaster.example. #{server == "ns.hyp.net" ? 2 : 1} 2 3 4 5"]
      when "DNSKEY" then [key]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    recursive = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [] } }
    findings = StaticDns.authoritative_errors(root: ROOT, query: query, recursive: recursive)
    assert_equal 42, findings.size
    assert findings.include?("amber.nu: authoritative SOA serial mismatch")
    assert_equal 28, findings.count { |row| row.include?("no authenticated SHA-256/SHA-384 DS") }
  end

  # The signer reads the host copy of acme-client.conf. 88c33db3 moved that file to
  # the unquoted man-page form and left this reader on the quoted form, so every
  # zone was refused as not admitted and a DNS release rolled back.
  def test_signer_admits_every_tracked_zone_in_both_acme_forms
    script = File.join(ROOT, "OPENBSD/mirror/usr/local/bin/nsd-resign")
    zones = StaticDns.zone_declarations(root: ROOT).map(&:first).sort
    acme = File.join(ROOT, StaticDns::ACME_CONF)
    nsd = File.join(ROOT, StaticDns::NSD_CONF)
    Dir.mktmpdir do |dir|
      quoted = File.join(dir, "quoted.conf")
      File.write(quoted, File.read(acme).gsub(/^domain[ \t]+([a-z0-9.-]+)[ \t]*\{/) { %(domain "#{$1}" {) })
      [acme, quoted].each do |conf|
        out, status = Open3.capture2e({ "ACME_CONF" => conf, "NSD_CONF" => nsd }, RbConfig.ruby, "-e",
                                      "load ARGV.shift; puts ARGV.select { |z| admitted_zone?(z) }.join(',')", script, *zones)
        assert status.success?, out
        assert_equal zones, out.lines.last.to_s.strip.split(",").sort, "signer refused a tracked zone with #{File.basename(conf)}"
      end
    end
  end

  def test_acme_staging_rejects_unknown_and_duplicate_handles
    release = Deploy::FleetRelease.new(root: ROOT, target: "acme", state_dir: "/tmp", io: StringIO.new)
    bytes = StaticDns.read(StaticDns::ACME_CONF, root: ROOT)
    assert_equal StaticDns.zone_declarations(root: ROOT).map(&:first).sort, release.send(:acme_handles, bytes).sort
    assert_raises(Deploy::RailsRelease::Failure) { release.send(:acme_handles, bytes + "\n" + bytes) }
    assert_raises(Deploy::RailsRelease::Failure) { release.send(:acme_handles, bytes.sub("domain amber.nu", "domain foreign.example")) }
    assert release.send(:mirror_apply_path?, "/etc/acme-client.conf")
    refute release.send(:mirror_apply_path?, "/var/nsd/etc/nsd.conf")
  end

  def test_first_use_requires_authenticated_negative_ds_and_authority
    absent = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [] } }
    refused = ->(*) { { code: "REFUSED", aa: false, answers: [] } }
    assert StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: refused)
    unauthenticated = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: unauthenticated, authority: refused) }
    ds = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: ds, authority: refused) }
    active = ->(*) { { code: "NOERROR", aa: true, answers: ["ns.brgen.no. hostmaster.example. 1 2 3 4 5"] } }
    error = assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: active) }
    assert_includes error.message, "rcode=NOERROR, aa=true, SOA records=1"
    ambiguous = ->(*) { { code: "NOERROR", aa: false, answers: [] } }
    error = assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: ambiguous) }
    assert_includes error.message, "rcode=NOERROR, aa=false, SOA records=0"
    failed = ->(*) { raise IOError, "transport failed" }
    assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: failed) }
  end

  def test_first_use_reports_both_parent_ds_resolvers_without_guessing
    observed = []
    recursive = lambda do |endpoint, domain, type|
      observed << [endpoint, domain, type]
      if endpoint.include?("google")
        { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] }
      else
        { "Status" => 2, "AD" => false }
      end
    end
    error = assert_raises(IOError) do
      StaticDns.first_use!("bsdports.net", root: ROOT, recursive: recursive,
                           authority: ->(*) { flunk("parent DS must be admitted first") })
    end
    assert_equal 2, observed.size
    assert_includes error.message, "dns.google: status=0, AD=true, DS records=1"
    assert_includes error.message, "existing authenticated parent DS: 123 13 2 abc"
    assert_includes error.message, "cloudflare-dns.com: status=2, AD=false, DS records=0"
    assert_includes error.message, "parent DS state unverified"
  end

  def test_unsigned_net_review_requires_direct_registry_evidence
    parent_servers = %w[192.5.6.30 192.33.14.30]
    calls = []
    unsigned, authority = stub_unsigned_registry(parent_servers, calls)
    reviewed = []
    confirm = ->(domain) { reviewed << domain; true }
    assert_raises(IOError) { StaticDns.first_use!("bsdports.net", root: ROOT, recursive: unsigned, authority: authority) }
    assert_empty calls
    assert StaticDns.first_use!("bsdports.net", root: ROOT, recursive: unsigned, authority: authority, confirm_unsigned: confirm)
    assert_equal parent_servers.map { |server| [server, "bsdports.net", "DS"] }, calls.first(2)
    assert_equal ["bsdports.net"], reviewed
    assert StaticDns.parent_ds_compatible!("bsdports.net", [], recursive: unsigned, authority: authority, confirm_unsigned: confirm)
    assert_raises(IOError) { StaticDns.parent_ds_compatible!("bsdports.net", [], recursive: unsigned, authority: authority) }
    reviewed.clear
    assert_unsigned_review_rejections(unsigned, authority, confirm, reviewed)
  end

  def stub_unsigned_registry(parent_servers, calls)
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    authority = lambda do |server, domain, type|
      calls << [server, domain, type]
      if parent_servers.include?(server)
        { code: "NOERROR", aa: true, answers: [] }
      else
        { code: "REFUSED", aa: false, answers: [] }
      end
    end
    [unsigned, authority]
  end

  def assert_unsigned_review_rejections(unsigned, authority, confirm, reviewed)
    existing = ->(*) { { code: "NOERROR", aa: true, answers: ["123 13 2 abc"] } }
    assert_raises(IOError) do
      StaticDns.first_use!("bsdports.net", root: ROOT, recursive: unsigned, authority: existing, confirm_unsigned: confirm)
    end
    assert_empty reviewed
    assert_raises(IOError) do
      StaticDns.first_use!("bsdports.org", root: ROOT, recursive: unsigned, authority: authority, confirm_unsigned: confirm)
    end
    assert_empty reviewed
    assert_raises(IOError) do
      StaticDns.first_use!("bsdports.net", root: ROOT, recursive: unsigned, authority: authority, confirm_unsigned: ->(*) { false })
    end
  end

  def test_every_admitted_suffix_has_registry_checks_for_existing_unsigned_zones
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    domains = StaticDns.zone_declarations(root: ROOT).map(&:first)
    assert_equal %w[com de net no nu org uk us], StaticDns::REGISTRY_AUTHORITIES.keys.sort
    domains.each do |domain|
      calls = []
      authority = lambda do |server, name, type|
        calls << [server, name, type]
        { code: "NOERROR", aa: true, answers: [] }
      end
      assert StaticDns.parent_ds_compatible!(domain, [], recursive: unsigned, authority: authority, preserve_existing: ->(name) { name == domain })
      expected = StaticDns::REGISTRY_AUTHORITIES.fetch(domain.split(".").last)
      assert_equal expected.map { |server| [server, domain, "DS"] }, calls
      assert_raises(IOError) do
        StaticDns.parent_ds_compatible!(domain, [], recursive: unsigned, authority: authority, preserve_existing: ->(*) { false })
      end
    end
  end

  def test_unsigned_org_preserves_existing_zone_only_with_registry_and_continuity
    unsigned = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    calls = []
    authority = lambda do |server, domain, type|
      calls << [server, domain, type]
      { code: "NOERROR", aa: true, answers: [] }
    end
    preserve = ->(domain) { domain == "bsdports.org" }
    assert StaticDns.parent_ds_compatible!("bsdports.org", [], recursive: unsigned, authority: authority, preserve_existing: preserve)
    assert_equal %w[199.19.56.1 199.19.54.1].map { |server| [server, "bsdports.org", "DS"] }, calls
    assert_raises(IOError) do
      StaticDns.parent_ds_compatible!("bsdports.org", [], recursive: unsigned, authority: authority, preserve_existing: ->(*) { false })
    end
    ds = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_raises(IOError) do
      StaticDns.parent_ds_compatible!("bsdports.org", [], recursive: ds, authority: ->(*) { flunk("existing DS cannot be bypassed") }, preserve_existing: preserve)
    end
    assert_raises(IOError) do
      StaticDns.first_use!("bsdports.org", root: ROOT, recursive: unsigned, authority: authority, confirm_unsigned: preserve)
    end
  end

  def test_first_transfer_review_is_limited_to_secondary_servfail
    absent = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [] } }
    refused = { code: "REFUSED", aa: false, answers: [] }
    pending = { code: "SERVFAIL", aa: false, answers: [] }
    secondary = ->(server, *) { server == "ns.hyp.net" ? pending : refused }
    calls = []
    approve = ->(domain, detail) { calls << [domain, detail]; true }
    assert_raises(IOError) { StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: secondary) }
    assert StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: secondary, confirm_secondary: approve)
    assert_equal 1, calls.size
    assert_equal "amber.nu", calls.first.first
    assert_raises(IOError) do
      StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: secondary, confirm_secondary: ->(*) { false })
    end
    calls.clear
    assert_raises(IOError) do
      StaticDns.first_use!("amber.nu", root: ROOT, recursive: absent, authority: ->(*) { pending }, confirm_secondary: approve)
    end
    assert_empty calls
    ds = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_raises(IOError) do
      StaticDns.first_use!("amber.nu", root: ROOT, recursive: ds, authority: secondary, confirm_secondary: approve)
    end
    assert_empty calls
  end

  def test_ds_export_requires_matching_authorities_and_uses_ksk
    ksk = "257 3 13 #{Base64.strict_encode64("test-key")}"
    zsk = "256 3 13 #{Base64.strict_encode64("other-key")}"
    query = lambda do |server, domain, type|
      case type
      when "SOA" then ["ns.brgen.no. hostmaster.example. 1 2 3 4 5"]
      when "DNSKEY" then server == "ns.hyp.net" ? [ksk, zsk] : [zsk, ksk]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    ds = StaticDns.ds_records(root: ROOT, query: query, domains: ["amber.nu"])
    assert_equal 1, ds.size
    assert StaticDns.ds_matches?("amber.nu", ds.first.split(" DS ").last, [ksk])
    broken = ->(server, domain, type) { type == "DNSKEY" && server == "ns.hyp.net" ? [zsk] : query.call(server, domain, type) }
    assert_raises(IOError) { StaticDns.ds_records(root: ROOT, query: broken, domains: ["amber.nu"]) }
    absent = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [] } }
    assert StaticDns.parent_ds_compatible!("amber.nu", [ksk], recursive: absent)
    foreign = ->(*) { { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 43, "data" => "123 13 2 abc" }] } }
    assert_raises(IOError) { StaticDns.parent_ds_compatible!("amber.nu", [ksk], recursive: foreign) }
  end

  def test_topology_scope_is_explicit_and_excludes_signed_files
    release = Deploy::FleetRelease.new(root: ROOT, target: "dns-topology", state_dir: "/tmp", io: StringIO.new)
    assert release.send(:mirror_apply_path?, "/var/nsd/etc/nsd.conf")
    refute release.send(:mirror_apply_path?, "/var/nsd/zones/master/amber.nu.zone")
    refute release.send(:mirror_apply_path?, "/var/nsd/zones/master/amber.nu.zone.signed")
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:verify_mirror_source!, { source: "OPENBSD/mirror/var/nsd/etc/nsd.conf", bytes: "include: /etc/foreign.conf\n" })
    end
  end

  def test_dns_scope_refuses_topology_and_signed_material
    release = Deploy::FleetRelease.new(root: ROOT, target: "dns", state_dir: "/tmp", io: StringIO.new)
    path = "/var/nsd/zones/master/amber.nu.zone"
    assert release.send(:mirror_apply_path?, path)
    refute release.send(:mirror_apply_path?, "#{path}.signed")
    refute release.send(:mirror_apply_path?, "/var/nsd/etc/nsd.conf")
    assert_raises(Deploy::RailsRelease::Failure) { release.send(:prepare_dns_update!, [path, path.sub("amber.nu", "brgen.no")]) }
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:verify_mirror_source!, { source: "OPENBSD/mirror#{path}", bytes: "$INCLUDE /etc/passwd\n" })
    end
  end

  def test_dns_worker_uses_same_staged_signer_for_rollback_and_activation
    scripts = []
    release, path, before, after = stub_dns_worker_release(scripts)
    release.send(:apply_mirror_files!, { path => { bytes: "new", hash: after, mode: "644" } }, { path => before }, { path => after })
    worker = Shellwords.split(scripts.find { |script| script.include?("/worker;") }).fetch(4)
    assert_equal 2, worker.scan("OPENBSD_APPLY_PARENT_PID=$$").size
    assert_equal 2, worker.scan("dns-signer --resign 'amber.nu'").size
    assert_includes worker, "nsd-control reload 'amber.nu'\nnsd-control notify 'amber.nu'"
    assert_includes worker, "rollback-incomplete"
    refute_match(/cp[^\n]*\.signed/, worker)
    assert_includes worker, "ldns-verify-zone '#{path}.signed'"
  end

  def stub_dns_worker_release(scripts)
    release = Deploy::FleetRelease.new(root: ROOT, target: "dns", state_dir: "/tmp", io: StringIO.new)
    release.instance_variable_set(:@sha, "a" * 40)
    release.instance_variable_set(:@lock_owner, "release dns #{"a" * 40} #{"b" * 32}")
    stage = "/var/tmp/pub6-mirror.fixture"
    release.define_singleton_method(:root_script) do |script|
      scripts << script
      stage if script.include?("mktemp -d")
    end
    release.define_singleton_method(:pinned_mirror_bytes) { |_| "# fixture signer\n" }
    release.define_singleton_method(:await_mirror_state!) { |*| nil }
    release.define_singleton_method(:verify_host) {}
    release.define_singleton_method(:assert_revision!) {}
    release.define_singleton_method(:verify_dns_update!) { |_| nil }
    path = "/var/nsd/zones/master/amber.nu.zone"
    before = Digest::SHA256.hexdigest("old")
    after = Digest::SHA256.hexdigest("new")
    release.define_singleton_method(:mirror_hashes) { |_| { path => after } }
    [release, path, before, after]
  end

  def test_acme_addresses_refuse_unexpected_ipv6_or_unvalidated_dns
    query = lambda do |_, _, type|
      { "Status" => 0, "AD" => true, "Answer" => type == "A" ? [{ "type" => 1, "data" => StaticDns.nameserver(root: ROOT) }] : [] }
    end
    assert_empty StaticDns.address_errors(["amber.nu"], root: ROOT, query: query)
    wrong = ->(endpoint, domain, type) { type == "AAAA" ? { "Status" => 0, "AD" => true, "Answer" => [{ "type" => 28, "data" => "2001:db8::1" }] } : query.call(endpoint, domain, type) }
    assert_equal 2, StaticDns.address_errors(["amber.nu"], root: ROOT, query: wrong).size
    insecure = ->(*) { { "Status" => 0, "AD" => false, "Answer" => [] } }
    assert_equal 2, StaticDns.address_errors(["amber.nu"], root: ROOT, query: insecure).size
    unsigned_match = ->(endpoint, domain, type) { query.call(endpoint, domain, type).merge("AD" => false) }
    assert StaticDns.address_errors(["amber.nu"], root: ROOT, query: unsigned_match).all? { |message| message.include?("address matches but is not authenticated") }
    unavailable = ->(*) { { "Status" => 2, "AD" => false, "Answer" => [] } }
    assert StaticDns.address_errors(["amber.nu"], root: ROOT, query: unavailable, pause: ->(_) {}).all? { |message| message.include?("query unavailable") }
    # A SERVFAIL from one secondary is asked again; the healthy answer passes.
    failures = 0
    flaky = ->(endpoint, domain, type) { type == "A" && (failures += 1) <= 2 ? { "Status" => 2 } : query.call(endpoint, domain, type) }
    assert_empty StaticDns.address_errors(["amber.nu"], root: ROOT, query: flaky, pause: ->(_) {})
    assert StaticDns.address_errors(["amber.nu"], root: ROOT, query: wrong).all? { |message| message.include?("address differs") }
  end

  # A timed-out public query is asked again; a resolver that never answers
  # still fails, so an unreachable resolver cannot pass as an answer.
  def test_public_query_retries_timeouts_but_not_forever
    calls = 0
    flaky = lambda do |*|
      calls += 1
      raise Net::OpenTimeout if calls < 3

      { "Status" => 0 }
    end
    StaticDns.singleton_class.alias_method(:original_query_public_once, :query_public_once)
    StaticDns.define_singleton_method(:query_public_once, &flaky)
    StaticDns.define_singleton_method(:sleep) { |_| nil }
    assert_equal({ "Status" => 0 }, StaticDns.query_public("https://dns.google/resolve", "brgen.no", "DS"))
    assert_equal 3, calls
    calls = -10
    assert_raises(Net::OpenTimeout) { StaticDns.query_public("https://dns.google/resolve", "brgen.no", "DS") }
  ensure
    StaticDns.singleton_class.alias_method(:query_public_once, :original_query_public_once)
    StaticDns.singleton_class.remove_method(:sleep)
  end

  def test_acme_rejects_noncanonical_private_key_paths
    release = Deploy::FleetRelease.new(root: ROOT, target: "certificates", state_dir: "/tmp", io: StringIO.new)
    bytes = StaticDns.read(StaticDns::ACME_CONF, root: ROOT)
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:acme_handles, bytes.sub("/etc/ssl/private/amber.nu.key", "/etc/foreign.key"))
    end
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:verify_certificate_chain!, "amber.nu", ["amber.nu"], "")
    end
  end

  def test_certificate_admission_requires_trusted_chain_and_every_san
    now = Time.now
    ca, factory, ca_key = fixture_ca_certificate(now)
    leaf = fixture_leaf_certificate(ca, factory, ca_key, now)
    store = OpenSSL::X509::Store.new
    store.add_cert(ca)
    release = Deploy::FleetRelease.new(root: ROOT, target: "certificates", state_dir: "/tmp", io: StringIO.new)
    pem = leaf.to_pem + ca.to_pem
    assert release.send(:verify_certificate_chain!, "amber.nu", %w[amber.nu www.amber.nu], pem, store: store, now: now)
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:verify_certificate_chain!, "amber.nu", ["foreign.example"], pem, store: store, now: now)
    end
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:verify_certificate_chain!, "amber.nu", ["amber.nu"], pem, store: OpenSSL::X509::Store.new, now: now)
    end
  end

  def fixture_ca_certificate(now)
    ca_key = OpenSSL::PKey::EC.generate("prime256v1")
    ca = OpenSSL::X509::Certificate.new
    ca.version = 2
    ca.serial = 1
    ca.subject = ca.issuer = OpenSSL::X509::Name.parse("/CN=Fixture CA")
    ca.public_key = ca_key
    ca.not_before = now - 3600
    ca.not_after = now + 86400 * 90
    factory = OpenSSL::X509::ExtensionFactory.new
    factory.subject_certificate = factory.issuer_certificate = ca
    ca.add_extension(factory.create_extension("basicConstraints", "CA:TRUE", true))
    ca.add_extension(factory.create_extension("keyUsage", "keyCertSign,cRLSign", true))
    ca.sign(ca_key, OpenSSL::Digest::SHA256.new)
    [ca, factory, ca_key]
  end

  def fixture_leaf_certificate(ca, factory, ca_key, now)
    leaf = OpenSSL::X509::Certificate.new
    leaf.version = 2
    leaf.serial = 2
    leaf.subject = OpenSSL::X509::Name.parse("/CN=amber.nu")
    leaf.issuer = ca.subject
    leaf.public_key = OpenSSL::PKey::EC.generate("prime256v1")
    leaf.not_before = now - 3600
    leaf.not_after = now + 86400 * 30
    factory.subject_certificate = leaf
    leaf.add_extension(factory.create_extension("subjectAltName", "DNS:amber.nu,DNS:www.amber.nu"))
    leaf.sign(ca_key, OpenSSL::Digest::SHA256.new)
    leaf
  end

  def test_full_release_stops_at_first_use_before_external_checks_or_mutation
    out = StringIO.new
    release = Deploy::FleetRelease.new(root: ROOT, target: "all", state_dir: "/tmp", io: out)
    paths = release.send(:admitted_dns_paths)
    entries = paths.to_h { |path| [path, { source: "OPENBSD/mirror#{path}", hash: "a" * 64 }] }
    %w[/var/nsd/etc/nsd.conf /etc/acme-client.conf /etc/relayd.conf].each do |path|
      entries[path] = { source: "OPENBSD/mirror#{path}", hash: "a" * 64 }
    end
    actual = entries.transform_values { |entry| entry[:hash] }.merge(paths.to_h { |path| ["#{path}.signed", "b" * 64] })
    actual["/var/nsd/zones/master/amber.nu.zone.signed"] = "missing"
    actual["/var/nsd/etc/nsd.conf"] = "b" * 64
    release.define_singleton_method(:mirror_entries) { |_| entries }
    release.define_singleton_method(:mirror_hashes) { |_| actual }
    release.define_singleton_method(:root_script) { |_| flunk("readiness must not mutate the host") }
    assert_raises(Deploy::RailsRelease::Failure) { release.send(:fleet_readiness!, nil) }
    assert_includes out.string, "BLOCKED missing signed sources: amber.nu"
    assert_includes out.string, "BLOCKED NSD topology differs; retirement requires review"
  end

  def test_full_release_sequences_existing_dns_updates_and_restores_scope
    release = Deploy::FleetRelease.new(root: ROOT, target: "all", state_dir: "/tmp", io: StringIO.new)
    calls = []
    release.define_singleton_method(:assert_revision!) {}
    release.define_singleton_method(:release_mirror!) { |dns_path:| calls << [@name, dns_path] }
    paths = %w[/var/nsd/zones/master/brgen.no.zone /var/nsd/zones/master/oshlo.no.zone]
    release.send(:release_dns_updates!, paths)
    assert_equal paths.map { |path| ["dns", path] }, calls
    assert_equal "all", release.instance_variable_get(:@name)
    release.define_singleton_method(:release_mirror!) { |**| raise Deploy::RailsRelease::Failure, "fixture" }
    assert_raises(Deploy::RailsRelease::Failure) { release.send(:release_dns_updates!, paths) }
    assert_equal "all", release.instance_variable_get(:@name)
  end

  # sh -e ignores a failure before the last &&, so the guard must exit itself.
  def test_ownership_repair_stops_at_a_symlink
    release = Deploy::FleetRelease.new(root: ROOT, target: "all", state_dir: "/tmp", io: StringIO.new)
    Dir.mktmpdir do |dir|
      File.write("#{dir}/zone", "")
      File.symlink("#{dir}/zone", "#{dir}/link")
      # A root-owned answer takes the loop's "nothing to repair" path.
      stat = 'stat() { case "$2" in %u) echo 0;; %l) echo 1;; *) echo 640;; esac; }'
      exits = %w[zone link].map do |name|
        script = "#{stat}\n#{release.send(:dns_ownership_repair_loop, "#{dir}/#{name}", "owner")}"
        Open3.capture2e("/bin/sh", "-ec", script).last.exitstatus
      end
      assert_equal [0, 1], exits
    end
  end

  def test_ingress_preflight_probes_only_changed_routes_once_per_owner_and_backend
    release = Deploy::FleetRelease.new(root: ROOT, target: "all", state_dir: "/tmp", io: StringIO.new)
    previous = %(pass request header "Host" value "brgen.no" forward to <brgen>\n)
    current = previous + <<~CONF
      pass request header "Host" value "amber.nu" forward to <amber>
      pass request header "Host" value "www.amber.nu" forward to <amber>
      pass request header "Host" value "radio.lsangeles.com" forward to <brgen>
      pass request header "Host" value "lsangeles.com" forward to <brgen>
      pass request header "Host" value "ai.brgen.no" forward to <master>
    CONF
    assert_equal [["amber.nu", "amber"], ["lsangeles.com", "brgen"], ["ai.brgen.no", "master"]],
                 release.send(:ingress_probe_routes, current, previous: previous)
    assert_empty release.send(:ingress_probe_routes, current, previous: current)
    # The installed relayd.conf routes with "match"; the same host and backend
    # is an existing route, so MASTER does not join an Amber cutover.
    assert_empty release.send(:ingress_probe_routes, current, previous: current.gsub("pass request", "match request"))
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:ingress_probe_routes, current + %(pass request header "Host" value "foreign.example" forward to <brgen>\n), previous: previous)
    end
  end

  def test_cutover_worker_keeps_unique_backups_and_rejects_foreign_plan
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    release.instance_variable_set(:@sha, "b" * 40)
    plan = { name: "amber", previous: "a" * 40, services: %w[amber amber_jobs], domain: "amber.nu", port: 61_352 }
    preflight, activation, rollback = release.send(:cutover_steps, "/var/tmp/pub6-mirror.fixture", [plan])
    assert_includes preflight, "release.new/app/REVISION"
    assert_includes preflight, "dir_id '/home/amber/app'"
    assert_operator activation.index("rcctl stop 'amber_jobs'"), :<, activation.index("mv '/home/amber/app'")
    assert_includes activation, "app.pub6-fixture.old"
    assert_includes rollback, "app.pub6-fixture.failed"
    assert_includes rollback, "dir_id"
    assert_includes rollback, "restore_amber || failed=1"
    refute_match(/rm -rf/, activation + rollback)
    assert_raises(Deploy::RailsRelease::Failure) do
      release.send(:cutover_steps, "/var/tmp/pub6-mirror.fixture", [plan.merge(services: %w[amber sshd])])
    end
  end

  # Execute the real rename/restore snippets on disposable directories. Only
  # OpenBSD stat and rcctl are shimmed; mv and directory identity are real.
  def cutover_fixture(scenario)
    Dir.mktmpdir("cutover-fixture-") do |root|
      home, stage = cutover_fixture_tree(root)
      preflight, activation, restore = cutover_fixture_scripts(home, stage)
      script = cutover_fixture_command(scenario, home, preflight, activation, restore)
      output, status = Open3.capture2e("/bin/sh", "-e", "-c", script)
      unless scenario == :foreign
        refute File.symlink?("#{home}/app/storage")
        assert_equal "rows", File.read("#{home}/app/storage/live.sqlite3"), "the database follows the live release"
      end
      [status.exitstatus, File.read("#{home}/app/REVISION"), File.read("#{home}/__shared/marker"),
       File.exist?("#{home}/app.pub6-fixture.old"), output]
    end
  end

  def cutover_fixture_tree(root)
    home = File.join(root, "amber")
    stage = File.join(root, "transaction")
    FileUtils.mkdir_p([stage, "#{home}/app/storage", "#{home}/__shared", "#{home}/release.new/app", "#{home}/release.new/__shared"])
    # One storage directory: the stage links to it and the swap moves it.
    File.write("#{home}/app/storage/live.sqlite3", "rows")
    File.symlink("#{home}/app/storage", "#{home}/release.new/app/storage")
    File.write("#{home}/app/REVISION", "a" * 40)
    File.write("#{home}/release.new/app/REVISION", "b" * 40)
    File.write("#{home}/__shared/marker", "old")
    File.write("#{home}/release.new/__shared/marker", "new")
    [home, stage]
  end

  def cutover_fixture_scripts(home, stage)
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    release.instance_variable_set(:@sha, "b" * 40)
    plan = { name: "amber", previous: "a" * 40, services: %w[amber amber_jobs], domain: "amber.nu", port: 61_352 }
    preflight, activation, restore = release.send(:cutover_steps, "/var/tmp/pub6-mirror.fixture", [plan]).map do |script|
      script.gsub("/home/amber", home).gsub("/var/tmp/pub6-mirror.fixture", stage).gsub("/usr/sbin/rcctl", "rcctl")
    end
    [preflight, activation, restore].each do |script|
      refute_includes script, "/home/amber"
      refute_includes script, "/var/tmp/pub6-mirror.fixture"
    end
    [preflight, activation, restore]
  end

  def cutover_fixture_shims
    <<~SH
      dir_id() {
        test -d "$1" && test ! -L "$1" || return 1
        #{Shellwords.escape(RbConfig.ruby)} -e 'puts File.stat(ARGV.fetch(0)).ino' "$1"
      }
      rcctl() { :; }
      answers() { echo "answers $1 $2"; }
    SH
  end

  def cutover_fixture_after(scenario, home)
    case scenario
    when :commit then ":"
    when :foreign
      "mv '#{home}/app' '#{home}/foreign-saved'; mkdir '#{home}/app'; printf foreign > '#{home}/app/REVISION'; exit 7"
    else "exit 7"
    end
  end

  def cutover_fixture_command(scenario, home, preflight, activation, restore)
    activation = activation.sub(/^mv '[^']+\/release\.new\/app' '[^']+\/app'$/, "exit 7") if scenario == :partial
    after = cutover_fixture_after(scenario, home)
    <<~SH
      #{cutover_fixture_shims}
      finish() {
        result=$?
        trap - 0
        if [ "$result" -ne 0 ]; then
          failed=0
          #{restore}
          test "$failed" -eq 0 || exit 99
        fi
        exit "$result"
      }
      trap finish 0
      #{preflight}
      #{activation}
      #{after}
    SH
  end

  def test_cutover_real_renames_and_compensates_partial_swap
    assert_equal [0, "b" * 40, "new", true], cutover_fixture(:commit).first(4)
    assert_equal [7, "a" * 40, "old", false], cutover_fixture(:rollback).first(4)
    assert_equal [7, "a" * 40, "old", false], cutover_fixture(:partial).first(4)
  end

  def test_cutover_waits_for_the_new_app_and_for_the_restored_one
    assert_equal "answers 61352 amber.nu\n", cutover_fixture(:commit).last
    assert_equal "answers 61352 amber.nu\nanswers 61352 127.0.0.1\n", cutover_fixture(:rollback).last
    assert_equal "answers 61352 127.0.0.1\n", cutover_fixture(:partial).last
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    [[0, "amber.nu"], ["61352", "amber.nu"], [61_352, "amber.nu'; id"]].each do |port, domain|
      assert_raises(Deploy::RailsRelease::Failure) { release.send(:validate_cutover_probe!, port, domain) }
    end
  end

  # The real function, with curl and sleep shimmed: an app that starts late
  # passes, and one that never serves fails instead of waiting forever.
  def test_answers_polls_until_up_and_gives_up
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    Dir.mktmpdir do |dir|
      shims = "sleep() { :; }\ncurl() { echo x >> #{dir}/n; test \"$(wc -l < #{dir}/n)\" -ge \"$up_after\" && printf 200 || printf 000; }\n"
      run = lambda do |up_after|
        FileUtils.rm_f("#{dir}/n")
        _, status = Open3.capture2e("/bin/sh", "-e", "-c", "#{release.send(:mirror_worker_probe)}#{shims}up_after=#{up_after}\nanswers 61352 amber.nu\n")
        [status.success?, File.readlines("#{dir}/n").size]
      end
      assert_equal [true, 4], run.call(4)
      assert_equal [false, 60], run.call(1000)
    end
  end

  def test_settled_retries_lost_connections_within_one_budget
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    waits = []
    release.instance_variable_set(:@sleep, ->(seconds) { waits << seconds })
    losses = 2
    assert_equal :up, release.send(:settled) { (losses -= 1) >= 0 ? raise(EOFError) : :up }
    assert_equal [5, 5], waits
    assert_raises(EOFError) { release.send(:settled) { raise EOFError } }
    assert_equal 12, waits.size
  end

  # relayd's config_setrelay (7.8) dups each cert and key per worker before it
  # flushes any. vm23 at rest holds 12 files in the parent.
  def test_relayd_keypairs_fit_the_parent_file_limit
    conf = File.read(File.join(ROOT, "OPENBSD/mirror/etc/relayd.conf"))
    daemon = File.read(File.join(ROOT, "OPENBSD/mirror/etc/login.conf"))[/^daemon:.*?tc=default:/m]
    limit = Integer(daemon[/openfiles-cur=(\d+)/, 1])
    keypairs = conf.scan(/^\s*tls keypair /).size
    workers = Integer(conf[/^prefork (\d+)/, 1] || 3)
    needed = ->(workers) { 12 + (2 * keypairs) + (2 * keypairs * workers) }
    assert_operator needed.call(workers), :<, limit - 10
    assert_operator needed.call(3), :>, limit, "the default would fit again; drop the prefork line"
  end

  def test_cutover_homes_follow_the_boot_check_redirect_rule
    release = Deploy::FleetRelease.new(root: ROOT, target: "cutover", state_dir: "/tmp", io: StringIO.new)
    release.instance_variable_set(:@sha, "b" * 40)
    release.instance_variable_set(:@cutover_routes, { "brgen" => %w[mail.brgen.no] })
    release.define_singleton_method(:remote) { |_| "#{"b" * 40}\n" }
    page = Class.new(Struct.new(:code, :location, :body)) { def [](_) = location }
    home = page.new("200", nil, '<link href="/assets/application-1.css">')
    verify = lambda do |code, location|
      release.define_singleton_method(:cutover_get) { |host, _| host == "mail.brgen.no" ? page.new(code, location, "") : home }
      release.send(:verify_cutover_apps!, [{ name: "brgen", domain: "brgen.no" }])
    end
    verify.call("301", "https://brgen.no/")
    [["301", "https://foreign.example/"], ["302", "https://brgen.no/"], ["404", nil]].each do |code, location|
      assert_raises(Deploy::RailsRelease::Failure) { verify.call(code, location) }
    end
  end

  def test_cutover_foreign_directory_is_not_overwritten
    assert_equal [99, "foreign", "old", true], cutover_fixture(:foreign).first(4)
  end

  def test_redeployment_health_covers_city_apex_and_vertical
    release = Deploy::FleetRelease.new(root: ROOT, target: "openbsd", state_dir: "/tmp", io: StringIO.new)
    hosts = release.send(:web_hostnames)
    %w[amber.nu bsdports.net brgen.no ai.brgen.no lsangeles.com radio.lsangeles.com marketplace.lsangeles.com].each do |host|
      assert_includes hosts, host
    end
    refute_includes hosts, "amberapp.art"
    refute_includes hosts, "amstrdam.nl"
  end
end
