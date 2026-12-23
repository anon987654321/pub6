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
    refute WeeklyHealth.run(%w[first second], output:, check:, state: -> { fleet_state })
    statuses = output.string.lines.map { |line| JSON.parse(line) }.select { |row| row.key?("host") }
                      .map { |row| row.fetch("status") }
    assert_equal ["EOFError", 200], statuses
    assert WeeklyHealth.run(["second"], output:, check:, state: -> { fleet_state })
    refute WeeklyHealth.run(["second"], output:, check: ->(_) { 503 }, state: -> { fleet_state })
  end

  BOX_PS = <<~PS
    15360 puma: master -C /var/www/brgen/current/config/puma.rb
     8192 puma: worker 0 -C /var/www/amber.nu/current/config/puma.rb
     4096 ruby /var/www/bsdports.org/current/bin/rails
     2048 httpd: parent /usr/sbin/httpd
  PS

  def test_box_state_makes_the_shared_box_siblings_visible
    box = WeeklyHealth.box_state(run: -> { ["0.42 0.31 0.22 /1/2/3", 1_073_741_824, BOX_PS] })
    assert box.fetch(:visible)
    assert_equal({ processes: 1, rss_kb: 15_360 }, box.dig(:siblings, "brgen"))
    assert_equal({ processes: 1, rss_kb: 8_192 }, box.dig(:siblings, "amber"))
    assert_equal({ processes: 1, rss_kb: 4_096 }, box.dig(:siblings, "bsdports"))
    assert_equal 29_696, box.fetch(:rss_total_kb)
  end

  def fleet_state(amber_processes: 1, rss_total_kb: 25_600)
    { kind: "box", visible: true, loadavg: "0.42 0.31 0.22 /1/2/3", usermem_bytes: 1_073_741_824,
      rss_total_kb:, at: Time.now.utc.to_s,
      siblings: { "brgen" => { processes: 1, rss_kb: 15_360 },
                  "amber" => { processes: amber_processes, rss_kb: amber_processes.zero? ? 0 : 8_192 },
                  "bsdports" => { processes: 1, rss_kb: 4_096 } } }
  end

  def test_box_visibility_fails_the_week_when_a_sibling_vanishes
    output = StringIO.new
    refute WeeklyHealth.run(["ok.example"], output:, check: ->(_) { 200 }, state: -> { fleet_state(amber_processes: 0) })
    box = JSON.parse(output.string.lines.last)
    assert_equal "box", box.fetch("kind")
    assert_equal 0, box.dig("siblings", "amber", "processes")

    output = StringIO.new
    assert WeeklyHealth.run(["ok.example"], output:, check: ->(_) { 200 }, state: -> { fleet_state })

    output = StringIO.new
    refute WeeklyHealth.run(["ok.example"], output:, check: ->(_) { 200 }, state: -> { fleet_state(rss_total_kb: 1_000_000) })
  end

  def test_unavailable_box_state_stays_observational
    invisible = { kind: "box", visible: false, loadavg: "", usermem_bytes: 0, rss_total_kb: 0,
                  at: Time.now.utc.to_s,
                  siblings: { "brgen" => { processes: 0, rss_kb: 0 }, "amber" => { processes: 0, rss_kb: 0 },
                              "bsdports" => { processes: 0, rss_kb: 0 } } }
    output = StringIO.new
    assert WeeklyHealth.run(["ok.example"], output:, check: ->(_) { 200 }, state: -> { invisible })
    assert_equal false, JSON.parse(output.string.lines.last).fetch("visible")
  end
end
