# frozen_string_literal: true

# A container lane has no user namespaces, so Chrome's own sandbox cannot
# start a renderer and every session dies as "Chrome instance exited" before
# the first page. The way out is the browser's --no-sandbox, which is only
# defensible on a machine that is already network-isolated: both switches have
# to be set, and this raises before a browser starts if only one is.
module SharedChromeOptions
  def self.apply(options)
    return unless ENV["CHROME_NO_SANDBOX"] == "1"

    unless ENV["MASTER_BROWSER_ISOLATED"] == "1"
      raise ArgumentError, "unsandboxed system tests require network isolation"
    end

    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage")
  end
end
