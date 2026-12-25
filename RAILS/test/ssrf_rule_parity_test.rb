# frozen_string_literal: true

require "minitest/autorun"
require "ipaddr"
require_relative "../__shared/app/services/shared/outbound_http"
require_relative "../../MASTER/lib/outbound/ssrf_guard"

# Two SSRF rules guard this repo: MASTER::Outbound::SsrfGuard for the operator
# tools, Shared::OutboundHttp for the apps. They are separate files by need —
# the operator tools run without Rails — so the only defence against drift is a
# test that makes them answer the same for the same address.
class SsrfRuleParityTest < Minitest::Test
  MASTER = Master::Outbound::SsrfGuard
  APPS = Shared::OutboundHttp

  SAMPLE_PUBLIC = %w[8.8.8.8 1.1.1.1 93.184.216.34 2001:4860:4860::8888 2a00:1450:4001:80f::200e].freeze

  def samples_from(list)
    list.map { |cidr| IPAddr.new(cidr).to_s }
  end

  def master_ranges
    samples_from(MASTER::RESERVED_RANGES.map(&:to_s))
  end

  def app_ranges
    samples_from(APPS::UNSAFE_NETS.map(&:to_s))
  end

  def verdicts(address)
    ip = IPAddr.new(address)
    [MASTER.blocked_ip?(ip), APPS.unsafe_ip?(ip)]
  end

  def test_both_rules_reject_every_range_either_one_lists
    (master_ranges + app_ranges).uniq.each do |address|
      master, app = verdicts(address)
      assert master, "MASTER allows #{address}, which one of the two lists reserves"
      assert app, "apps allow #{address}, which one of the two lists reserves"
    end
  end

  def test_both_rules_allow_public_addresses
    SAMPLE_PUBLIC.each do |address|
      master, app = verdicts(address)
      refute master, "MASTER rejects public #{address}"
      refute app, "apps reject public #{address}"
    end
  end

  def test_rules_agree_on_mapped_and_edge_literals
    %w[::ffff:127.0.0.1 ::ffff:10.0.0.1 0.0.0.0 255.255.255.255 :: 2002:7f00:1::1].each do |address|
      master, app = verdicts(address)
      assert_equal master, app, "rules disagree on #{address}: MASTER=#{master} apps=#{app}"
    end
  end

  def test_dns_name_syntax_rule_is_the_same_in_both
    corpus = ["example.com", "sub.example.co.uk", "a" * 63 + ".com", "a" * 64 + ".com",
              "-bad.example.com", "example", "example..com", "127.0.0.1", "[::1]", "example.com."]
    corpus.each do |host|
      assert_equal MASTER.valid_resolver_host?(host), APPS.valid_resolver_host?(host),
                   "rules disagree on host #{host.inspect}"
    end
  end
end
