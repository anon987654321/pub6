# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "../tools/openbsd/weekly_health"

class WeeklyHealthTest < Minitest::Test
  def test_inventory_includes_every_public_app_and_live_city_once
    hosts = WeeklyHealth.targets
    assert_equal hosts.uniq, hosts
    assert_empty (Brgen::DomainRegistry.live_network_domains - hosts)
    %w[brgen.no amber.nu bsdports.org ai.brgen.no].each { |host| assert_includes hosts, host }
  end

  def test_reports_every_host_even_after_a_failed_connection
    output = StringIO.new
    check = lambda do |host|
      raise EOFError if host == "first"

      200
    end
    refute WeeklyHealth.run(%w[first second], output:, check:)
    assert_equal ["EOFError", 200], output.string.lines.map { |line| JSON.parse(line).fetch("status") }
    assert WeeklyHealth.run(["second"], output:, check:)
    refute WeeklyHealth.run(["second"], output:, check: ->(_) { 503 })
  end
end
