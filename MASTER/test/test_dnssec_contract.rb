# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../tools/openbsd/dns"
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
