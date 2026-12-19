# frozen_string_literal: true

require "json"
require "minitest/autorun"
require_relative "../__shared/lib/shared/mobile_app_registry"
require_relative "../__shared/lib/shared/mobile_ios_project"

class MobileAppRegistryTest < Minitest::Test
  REGISTRY = Shared::MobileAppRegistry

  def test_registry_preserves_legacy_vertical_identities
    keys = REGISTRY.all.map(&:key)

    assert_includes keys, :brgen
    assert_includes keys, :playlist
    assert_includes keys, :dating
    assert_includes keys, :tv
    assert_includes keys, :takeaway
    assert_includes keys, :marketplace
    assert_includes keys, :maps
    assert_includes keys, :messenger
    assert_includes keys, :amber
  end

  def test_vertical_hosts_are_distinct_store_origins
    hosts = REGISTRY.all.map(&:host)

    assert_equal hosts.uniq.size, hosts.size
    assert_equal "brgen.no", REGISTRY.fetch(:brgen).host
    assert_equal "playlist.brgen.no", REGISTRY.fetch(:playlist).host
    assert_equal "markedsplass.brgen.no", REGISTRY.fetch(:marketplace).host
    assert_equal "amber.nu", REGISTRY.fetch(:amber).host
  end

  def test_host_lookup_ignores_port_and_trailing_dot
    assert_equal :brgen, REGISTRY.for_host("BRGEN.NO:443").key
    assert_equal :amber, REGISTRY.for_host("amber.nu.").key
  end

  def test_registry_covers_existing_native_identities
    assert_equal %i[brgen playlist dating tv takeaway marketplace maps messenger amber],
                 REGISTRY.all.map(&:key)
  end

  def test_only_brgen_and_amber_are_admitted_to_stores
    assert_equal %i[brgen amber], REGISTRY.store_apps.map(&:key)
  end

  def test_store_hosts_cover_owned_cities_without_wildcards
    hosts = REGISTRY.store_hosts(REGISTRY.fetch(:brgen))
    %w[brgen.no oshlo.no playlist.oshlo.no markedsplass.oshlo.no playlist.brgen.no].each do |host|
      assert_includes hosts, host
    end
    %w[ai.brgen.no amstrdam.nl amber.nu evil.brgen.no brgen.no.example.com].each do |host|
      refute_includes hosts, host
    end
    assert_equal ["amber.nu"], REGISTRY.store_hosts(REGISTRY.fetch(:amber))
  end

  def test_brgen_associations_cover_city_verticals_and_exclude_unowned_hosts
    previous = ENV["BRGEN_ANDROID_CERT_SHA256"]
    ENV["BRGEN_ANDROID_CERT_SHA256"] = "AA:BB"
    team = ENV["APPLE_TEAM_ID"]
    ENV["APPLE_TEAM_ID"] = "TEAM123"

    assert_equal "no.brgen.brgen", JSON.parse(REGISTRY.assetlinks_json("playlist.oshlo.no")).first.fetch("target").fetch("package_name")
    assert_equal "TEAM123.no.brgen.brgen", JSON.parse(REGISTRY.apple_app_site_association("playlist.oshlo.no")).fetch("applinks").fetch("details").first.fetch("appID")
    assert_equal [], JSON.parse(REGISTRY.assetlinks_json("ai.brgen.no"))
    assert_equal [], JSON.parse(REGISTRY.assetlinks_json("playlist.amstrdam.nl"))
  ensure
    ENV["BRGEN_ANDROID_CERT_SHA256"] = previous
    ENV["APPLE_TEAM_ID"] = team
  end

  def test_ios_project_spec_is_generated_from_the_registry
    spec = Shared::MobileIosProject.spec

    assert_equal %w[Brgen Amber], spec.fetch("configs").keys
    assert_equal %w[Brgen Amber], spec.fetch("schemes").keys
    native = File.expand_path("../../MASTER/tools/rails/native", __dir__)
    assert_equal [{ "path" => File.join(native, "Pub5MobileApp.swift") }],
                 spec.fetch("targets").fetch("Pub5Mobile").fetch("sources")
    settings = spec.fetch("targets").fetch("Pub5Mobile").fetch("settings").fetch("base")
    assert_equal File.join(native, "Info.plist"), settings.fetch("INFOPLIST_FILE")
    assert_equal File.join(native, "Pub5Mobile.entitlements"), settings.fetch("CODE_SIGN_ENTITLEMENTS")
    [
      File.join(native, "Pub5MobileApp.swift"),
      settings.fetch("INFOPLIST_FILE"),
      settings.fetch("CODE_SIGN_ENTITLEMENTS"),
    ].each { |path| assert File.file?(path), "missing native project input: #{path}" }

    REGISTRY.store_apps.each do |app|
      config = spec.fetch("targets").fetch("Pub5Mobile").fetch("settings").fetch("configs").fetch(
        app.key.to_s.split("_").map(&:capitalize).join
      )

      assert_equal app.ios_bundle_id, config.fetch("PRODUCT_BUNDLE_IDENTIFIER")
      assert_equal app.url, config.fetch("MOBILE_APP_URL")
      assert_equal app.host, config.fetch("MOBILE_APP_HOST")
      assert_equal app.name, config.fetch("MOBILE_APP_NAME")
      assert_equal REGISTRY.store_hosts(app), config.fetch("MOBILE_APP_HOSTS").split(" ")
    end
  end
  # The entitlement and Info.plist both read the APNs gateway from one setting.
  def test_each_product_has_a_web_origin_android_package_and_ios_bundle
    REGISTRY.all.each do |app|
      assert_match(%r{\Ahttps://}, app.url)
      refute_empty app.android_package
      refute_empty app.ios_bundle_id
      refute_equal app.host, app.android_package
      refute_equal app.host, app.ios_bundle_id
    end
  end

  def test_assetlinks_is_empty_until_a_real_signing_fingerprint_exists
    previous = ENV.delete("BRGEN_ANDROID_CERT_SHA256")

    begin
      assert_equal "[]\n", REGISTRY.assetlinks_json("brgen.no")
    ensure
      ENV["BRGEN_ANDROID_CERT_SHA256"] = previous if previous
    end
  end

  def test_assetlinks_uses_the_exact_package_and_configured_fingerprint
    previous = ENV["BRGEN_ANDROID_CERT_SHA256"]
    ENV["BRGEN_ANDROID_CERT_SHA256"] = "AA:BB,CC:DD"

    begin
      body = JSON.parse(REGISTRY.assetlinks_json("brgen.no"))

      assert_equal ["delegate_permission/common.handle_all_urls"], body.fetch(0).fetch("relation")
      target = body.fetch(0).fetch("target")
      assert_equal "android_app", target.fetch("namespace")
      assert_equal "no.brgen.brgen", target.fetch("package_name")
      assert_equal ["AA:BB", "CC:DD"], target.fetch("sha256_cert_fingerprints")
    ensure
      ENV["BRGEN_ANDROID_CERT_SHA256"] = previous if previous
    end
  end

  def test_apple_association_is_empty_until_the_team_id_exists
    previous = ENV.delete("APPLE_TEAM_ID")

    begin
      body = JSON.parse(REGISTRY.apple_app_site_association("amber.nu"))

      assert_equal [], body.fetch("applinks").fetch("details")
    ensure
      ENV["APPLE_TEAM_ID"] = previous if previous
    end
  end

  def test_apple_association_uses_the_exact_team_and_bundle_id
    previous = ENV["APPLE_TEAM_ID"]
    ENV["APPLE_TEAM_ID"] = "TEAM123"

    begin
      body = JSON.parse(REGISTRY.apple_app_site_association("amber.nu"))
      detail = body.fetch("applinks").fetch("details").fetch(0)

      assert_equal "TEAM123.fashion.amber.app", detail.fetch("appID")
      assert_equal ["*"], detail.fetch("paths")
    ensure
      ENV["APPLE_TEAM_ID"] = previous
    end
  end
end
