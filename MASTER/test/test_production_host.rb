# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/master/production_host"

class TestProductionHost < Minitest::Test
  def detected?(hostname: "workstation", env: {}, marker: ->(_) { false })
    Master::ProductionHost.detected?(hostname:, env:, marker:)
  end

  def test_production_hostnames_include_service_alias
    %w[vm23 VM23.example.org brgen brgen.no].each do |hostname|
      assert detected?(hostname:), hostname
    end
    refute detected?(hostname: "brgen-dev")
  end

  def test_explicit_and_legacy_environment_markers
    %w[MASTER_PRODUCTION PUB5_CI_GUARD].each do |key|
      assert detected?(env: { key => "1" })
    end
    refute detected?(env: { "MASTER_PRODUCTION" => "0", "PUB5_CI_GUARD" => "0" })
  end

  def test_legacy_files_refuse_even_with_an_unrecognized_hostname
    %w[/var/db/pub4_vps /var/db/pub5_vps].each do |path|
      assert detected?(marker: ->(candidate) { candidate == path }), path
    end
    refute detected?
  end

  def test_injected_environment_cannot_override_real_production_flag
    previous = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    assert detected?(env: { "MASTER_PRODUCTION" => "0" })
  ensure
    ENV["MASTER_PRODUCTION"] = previous
  end
end
