# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

# The public-delegation check (dns_zones) was retired. The surviving guard is
# the population the domain-alignment check reads: a missing or empty app
# inventory makes it pass having measured nothing. This contract pins that
# population and the static DNS source, not a network lookup.
class DnsInventoryTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  INVENTORY = File.join(ROOT, "apps.yml")
  CHECK = File.join(ROOT, "..", "MASTER", "checks", "lib", "source", "domain_alignment.rb")
  STATIC_DNS = File.join(ROOT, "..", "MASTER", "tools", "openbsd", "static_dns.rb")

  def apps
    @apps ||= YAML.safe_load_file(INVENTORY, aliases: false).fetch("apps")
  end

  def test_the_inventory_is_where_the_check_looks
    assert File.exist?(INVENTORY), "apps.yml moved; the domain-alignment check reads []"
    refute_empty apps, "no apps in the inventory — the check would pass having measured nothing"
    source = File.read(CHECK)
    assert_includes source, "apps.yml", "the check no longer reads the app inventory"
    assert_includes source, "StaticDns", "the check no longer reads the static DNS source"
  end

  def test_every_app_declares_a_domain
    undeclared = apps.reject { |_name, app| app["domain"].to_s.include?(".") }

    assert_empty undeclared.keys,
                 "an app with no domain is skipped by the check and cannot be found dark"
  end

  def test_every_owned_app_is_covered
    assert_equal %w[amber brgen bsdports master], apps.keys.sort,
                 "the app set changed; the check covers whatever is here, so confirm that is intended"
  end

  def test_the_static_dns_source_keeps_public_resolvers
    source = File.read(STATIC_DNS)

    assert_match(/PUBLIC_RESOLVERS\s*=/, source, "the static DNS source has no public resolver constant")
    assert_includes source, "module StaticDns", "the static DNS module is gone"
  end
end
