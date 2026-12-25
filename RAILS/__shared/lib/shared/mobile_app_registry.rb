# frozen_string_literal: true

require "json"
require "yaml"

module Shared
  module MobileAppRegistry
    App = Data.define(
      :key,
      :name,
      :host,
      :url,
      :kind,
      :vertical,
      :android_package,
      :android_certificate_env,
      :ios_bundle_id,
      :ios_team_id_env,
      :store
    )

    ROOT = File.expand_path("../../..", __dir__)
    CONFIG = File.join(ROOT, "apps.yml")

    module_function

    def all
      @all ||= YAML.safe_load_file(CONFIG, aliases: false).fetch("apps").flat_map do |app_key, app|
        Array(app["mobile"]).map do |key, raw|
          host = raw.fetch("host", app.fetch("domain"))
          App.new(
            key.to_sym,
            raw.fetch("name", app.fetch("title")),
            host,
            raw.fetch("url", "https://#{host}/"),
            raw.fetch("kind", app_key == "brgen" ? "core" : "standalone").to_sym,
            raw["vertical"]&.to_sym,
            raw.fetch("android").fetch("package"),
            raw.fetch("android").fetch("certificate_env"),
            raw.fetch("ios").fetch("bundle_id"),
            raw.fetch("ios").fetch("team_id_env"),
            raw.fetch("store", false) == true
          )
        end
      end.freeze
    end

    def store_apps = all.select(&:store)

    # The deployed shared engine sits beside app/; the checkout sits beside brgen/.
    def city_catalogue
      [File.join(ROOT, "brgen/config/cities.yml"), File.join(ROOT, "app/config/cities.yml")]
        .find { |path| File.file?(path) }
    end

    def store_hosts(app)
      return [app.host] unless app.key == :brgen

      @brgen_hosts ||= begin
        path = city_catalogue
        owned = YAML.safe_load_file(CONFIG, aliases: false).fetch("owned_domain_facts").keys
        cities = path ? YAML.safe_load_file(path, aliases: false) : []
        verticals = all.select(&:vertical)
        hosts = cities.select { |city| owned.include?(city.fetch("domain")) }.flat_map do |city|
          domain = city.fetch("domain")
          [domain, *verticals.map { |vertical| vertical_host(vertical, city) }]
        end
        hosts << "playlist.brgen.no" if owned.include?("brgen.no") && path
        [app.host, *hosts].uniq.sort.freeze
      end
    end

    def vertical_host(app, city)
      subdomain = app.key == :marketplace ? city.fetch("marketplace_subdomain") : app.host.split(".").first
      "#{subdomain}.#{city.fetch('domain')}"
    end

    def associated_apps(host)
      normalized = host.to_s.downcase.split(":", 2).first.to_s.delete_suffix(".")
      exact = for_host(normalized)
      admitted = store_apps.select { |app| store_hosts(app).include?(normalized) }
      [*admitted, exact].compact.uniq
    end

    def for_host(host)
      normalized = host.to_s.downcase.split(":", 2).first.to_s.delete_suffix(".")
      all.find { |app| app.host == normalized }
    end

    def fetch(key)
      all.find { |app| app.key == key.to_sym } || raise(KeyError, "unknown mobile app: #{key}")
    end

    def assetlinks_json(host)
      statements = associated_apps(host).filter_map do |app|
        fingerprints = ENV.fetch(app.android_certificate_env, "").split(",").map(&:strip).reject(&:empty?)
        next if fingerprints.empty?

        {
          "relation" => ["delegate_permission/common.handle_all_urls"],
          "target" => {
            "namespace" => "android_app",
            "package_name" => app.android_package,
            "sha256_cert_fingerprints" => fingerprints,
          },
        }
      end
      statements.empty? ? "[]\n" : JSON.pretty_generate(statements) + "\n"
    end

    def apple_app_site_association(host)
      details = associated_apps(host).filter_map do |app|
        team_id = ENV.fetch(app.ios_team_id_env, "").strip
        next if team_id.empty?

        { "appID" => "#{team_id}.#{app.ios_bundle_id}", "paths" => ["*"] }
      end
      return empty_apple_association if details.empty?

      JSON.pretty_generate("applinks" => { "apps" => [], "details" => details }) + "\n"
    end

    def empty_apple_association
      '{"applinks":{"apps":[],"details":[]}}' + "\n"
    end
  end
end

require "yaml"

module Shared
  module MobileIosProject
    module_function

    def spec(entitlements_dir: nil)
      apps = MobileAppRegistry.store_apps
      {
        "name" => "Pub5Mobile",
        "options" => {
          "deploymentTarget" => { "iOS" => "16.0" },
          "developmentLanguage" => "en",
          "xcodeVersion" => "26.0",
          "minimumXcodeGenVersion" => "2.46.0",
        },
        "configs" => apps.to_h { |app| [ config_name(app), "release" ] },
        "targets" => { "Pub5Mobile" => target(apps, entitlements_dir: entitlements_dir) },
        "schemes" => apps.to_h { |app| [ config_name(app), scheme(config_name(app)) ] },
      }
    end

    # One application target; each registry app is a build configuration of it.
    def target(apps, entitlements_dir: nil)
      native = File.expand_path("../../../../MASTER/tools/rails/native", __dir__)
      sources = [{ "path" => File.join(native, "Pub5MobileApp.swift") }]
      assets = File.join(entitlements_dir, "StoreIcons.xcassets") if entitlements_dir
      sources << { "path" => assets } if assets && File.directory?(assets)
      {
        "type" => "application",
        "platform" => "iOS",
        "sources" => sources,
        "settings" => {
          "base" => {
            "SWIFT_VERSION" => "5.0",
            "GENERATE_INFOPLIST_FILE" => "NO",
            "INFOPLIST_FILE" => File.join(native, "Info.plist"),
            "CODE_SIGN_ENTITLEMENTS" => File.join(native, "Pub5Mobile.entitlements"),
            "CODE_SIGN_STYLE" => "Automatic",
            # Run and archive share one configuration, so the APNs gateway is a
            # setting, not #if DEBUG; set it to development for a device build.
            "APS_ENVIRONMENT" => "production",
            "MARKETING_VERSION" => "1.0.3",
            "CURRENT_PROJECT_VERSION" => "1",
          },
          "configs" => apps.to_h { |app| [ config_name(app), app_settings(app, entitlements_dir: entitlements_dir) ] }
        },
      }
    end

    def app_settings(app, entitlements_dir: nil)
      settings = {
        "PRODUCT_BUNDLE_IDENTIFIER" => app.ios_bundle_id,
        "MOBILE_APP_URL" => app.url,
        "MOBILE_APP_HOST" => app.host,
        "MOBILE_APP_NAME" => app.name,
        "MOBILE_APP_HOSTS" => MobileAppRegistry.store_hosts(app).join(" "),
      }
      if entitlements_dir
        settings["CODE_SIGN_ENTITLEMENTS"] = File.join(entitlements_dir, "#{app.key}.entitlements")
        assets = File.join(entitlements_dir, "StoreIcons.xcassets", "#{config_name(app)}.appiconset")
        settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = config_name(app) if File.directory?(assets)
      end
      settings
    end

    def scheme(name)
      {
        "build" => { "targets" => { "Pub5Mobile" => "all" } },
        "run" => { "config" => name },
        "archive" => { "config" => name },
      }
    end

    def config_name(app)
      app.key.to_s.split("_").map(&:capitalize).join
    end

    def write(path)
      File.write(path, YAML.dump(spec))
    end
  end
end
