# frozen_string_literal: true

require "rbconfig"
require_relative "production_host"

module Master
  # Read-only probe. Provisioning belongs to the authorized sandbox owner.
  module Sandbox
    module_function

    # Pinned toolchain versions (script/bootstrap-toolchain). Qualification
    # reports drift against these pins without attempting builds.
    PINNED_RUBY = "3.4.13"
    PINNED_TLS = "LibreSSL 4.4.1"
    PINNED_VIPS = "8.19.0"

    def inspect_host(images: false)
      report = {
        os: RbConfig::CONFIG.fetch("host_os"),
        ruby: RUBY_DESCRIPTION,
        ruby_version: RUBY_VERSION,
        ruby_pinned: PINNED_RUBY,
        zsh: executable?("zsh") ? "available" : "missing",
        tls: tls_library,
        tls_pinned: PINNED_TLS,
        production: production?
      }
      report[:images] = report[:production] ? "not run on production" : image_probe if images
      report[:deviations] = deviations(report)
      report[:status] = report[:deviations].empty? ? "PASS" : "INCONCLUSIVE"
      report
    end

    def production? = ProductionHost.detected?

    def compliant?(report) = deviations(report).empty?

    def deviations(report)
      gaps = []
      gaps << { rule: "SANDBOX_BOOTSTRAP", observed: report.fetch(:os), expected: "OpenBSD, Linux or Darwin" } unless report.fetch(:os).match?(/openbsd|linux|darwin/i)
      gaps << { rule: "SANDBOX_BOOTSTRAP", observed: "production host", expected: "development host" } if report[:production]
      gaps << { rule: "STRICT_SHELL", observed: report.fetch(:zsh), expected: "zsh available" } unless report.fetch(:zsh) == "available"
      gaps << { rule: "LIBRESSL_FIRST", observed: report.fetch(:tls), expected: "LibreSSL" } unless report.fetch(:tls).start_with?("LibreSSL ")
      if report.key?(:ruby_version) && report.fetch(:ruby_version) != PINNED_RUBY
        gaps << { rule: "TOOL_PIN", observed: "ruby #{report.fetch(:ruby_version)}", expected: "ruby #{PINNED_RUBY}" }
      end
      if report.key?(:tls) && report.fetch(:tls) != PINNED_TLS
        gaps << { rule: "TOOL_PIN", observed: report.fetch(:tls), expected: PINNED_TLS }
      end
      if report.key?(:images)
        images = report.fetch(:images)
        unless images.start_with?("libvips ")
          gaps << { rule: "VIPS_FIRST", observed: images, expected: "libvips image probe" }
        end
        if images.start_with?("libvips ") && !images.start_with?("libvips #{PINNED_VIPS}")
          gaps << { rule: "TOOL_PIN", observed: images, expected: "libvips #{PINNED_VIPS}" }
        end
      end
      gaps
    end

    def executable?(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |dir|
        next false if dir.empty?

        path = File.join(dir, name)
        File.file?(path) && File.executable?(path)
      end
    end

    def tls_library
      require "openssl"
      OpenSSL::OPENSSL_LIBRARY_VERSION
    rescue LoadError, NameError => e
      "unavailable: #{e.class}"
    end

    def image_probe
      require "vips"
      image = Vips::Image.black(2, 2)
      return "failed: unexpected image dimensions" unless [image.width, image.height] == [2, 2]

      "libvips #{Vips.version_string}; 2x2 image created"
    rescue LoadError, StandardError => e
      "unavailable: #{e.class}: #{e.message}"
    end
  end
end
