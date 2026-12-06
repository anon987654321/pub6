# frozen_string_literal: true

require "rbconfig"
require "socket"

module Master
  # Read-only probe. Provisioning belongs to the authorized sandbox owner.
  module Sandbox
    module_function

    def inspect_host(images: false)
      report = {
        os: RbConfig::CONFIG.fetch("host_os"),
        ruby: RUBY_DESCRIPTION,
        ruby_version: RUBY_VERSION,
        zsh: executable?("zsh") ? "available" : "missing",
        tls: tls_library,
        production: production?
      }
      report[:images] = report[:production] ? "not run on production" : image_probe if images
      report[:deviations] = deviations(report)
      report[:status] = report[:deviations].empty? ? "PASS" : "INCONCLUSIVE"
      report
    end

    def production?
      ENV["MASTER_PRODUCTION"] == "1" || Socket.gethostname.split(".").first.downcase == "vm23"
    end

    def compliant?(report) = deviations(report).empty?

    def deviations(report)
      gaps = []
      gaps << { rule: "SANDBOX_BOOTSTRAP", observed: report.fetch(:os), expected: "OpenBSD, Linux or Darwin" } unless report.fetch(:os).match?(/openbsd|linux|darwin/i)
      gaps << { rule: "SANDBOX_BOOTSTRAP", observed: "production host", expected: "development host" } if report[:production]
      gaps << { rule: "STRICT_SHELL", observed: report.fetch(:zsh), expected: "zsh available" } unless report.fetch(:zsh) == "available"
      gaps << { rule: "LIBRESSL_FIRST", observed: report.fetch(:tls), expected: "LibreSSL" } unless report.fetch(:tls).start_with?("LibreSSL ")
      if report.key?(:images) && !report.fetch(:images).start_with?("libvips ")
        gaps << { rule: "VIPS_FIRST", observed: report.fetch(:images), expected: "libvips image probe" }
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
