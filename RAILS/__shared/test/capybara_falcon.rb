# frozen_string_literal: true

# System tests serve the app with Falcon, the server vm23 runs. Puma is not a
# dependency of any pub5 app: Capybara's default server would otherwise be it.
require "capybara"
require "async"
require "async/http/endpoint"
require "falcon/server"

Capybara.register_server :falcon do |app, port, host|
  endpoint = Async::HTTP::Endpoint.parse("http://#{host}:#{port}")
  Sync do
    Falcon::Server.new(Falcon::Server.middleware(app), endpoint).run.each(&:wait)
  end
end

Capybara.server = :falcon

# Optional MASTER feedback, captured only from an asserted test page.
module MasterScreenshotEvidence
  def self.capture(page)
    dir = ENV["MASTER_REVIEW_DIR"]
    return if dir.to_s.empty?

    unless dir.start_with?("/") && File.realpath(dir) == dir && File.directory?(dir) &&
           (File.stat(dir).mode & 0o077).zero?
      raise ArgumentError, "MASTER review directory must be private"
    end

    browser = page.driver.browser
    [[1280, 800], [390, 844]].each do |width, height|
      browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                          width: width, height: height, deviceScaleFactor: 1, mobile: false)
      page.save_screenshot(File.join(dir, "home-#{width}.png"))
    end
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
