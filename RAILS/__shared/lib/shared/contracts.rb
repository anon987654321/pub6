# frozen_string_literal: true

module Shared
  # Locates the repository checkout from the source tree and from the deploy
  # copy-tree, where __shared sits beside app/ under /home/<app>. PUB5_ROOT
  # (exported by rc.d and the CI scripts) names the checkout. A task started as
  # the app user without it (db:prepare during a deploy) falls back to the
  # repository four levels above this file, then the box's own checkout; the
  # first that holds RAILS/__shared wins.
  module Contracts
    CHECKOUT_ON_BOX = "/home/dev/pub5"

    module_function

    def root
      candidates = [ENV["PUB5_ROOT"].to_s.strip, File.expand_path("../../../..", __dir__), CHECKOUT_ON_BOX].reject(&:empty?)
      candidates.find { |path| File.directory?(File.join(path, "RAILS", "__shared")) } || candidates.first
    end

    # Adapters RAILS uses to reach other trees (STUDIO, the MASTER web app).
    def dir = File.expand_path("contracts", __dir__)

    # Plain-Ruby tools the shared test examples run.
    def tool_path(name) = File.expand_path("../../tools/#{name}", __dir__)

    def require_contract(name)
      require File.join(dir, name.to_s)
    end
  end
end
