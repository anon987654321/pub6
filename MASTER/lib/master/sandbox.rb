# frozen_string_literal: true

require "rbconfig"

module Master
  # Read-only probe. Provisioning belongs to the authorized sandbox owner.
  module Sandbox
    module_function

    def inspect_host(images: false)
      report = {
        os: RbConfig::CONFIG.fetch("host_os"),
        ruby: RUBY_DESCRIPTION,
        zsh: executable?("zsh") ? "available" : "missing",
        tls: tls_library
      }
      report[:images] = image_probe if images
      report[:status] = compliant?(report) ? "PASS" : "INCONCLUSIVE"
      report
    end

    def compliant?(report)
      report.fetch(:os).match?(/openbsd|linux|darwin/i) &&
        report.fetch(:zsh) == "available" &&
        report.fetch(:tls).start_with?("LibreSSL ") &&
        (!report.key?(:images) || report.fetch(:images).start_with?("libvips "))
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
