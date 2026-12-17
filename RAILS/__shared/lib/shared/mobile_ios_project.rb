# frozen_string_literal: true

require "yaml"
require_relative "mobile_app_registry"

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
