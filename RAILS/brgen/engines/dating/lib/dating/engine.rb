# frozen_string_literal: true

require "shared/vertical_engine"

module Dating
  # brgen's dating vertical as a mountable engine. The boot shape is
  # Shared::VerticalEngine; brgen/README.md carries that recipe and the two
  # gotchas (require:, top-level mount) that live outside this class.
  class Engine < ::Rails::Engine
    isolate_namespace Dating
    include Shared::VerticalEngine
  end
end
