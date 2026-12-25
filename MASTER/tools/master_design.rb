# frozen_string_literal: true

require "yaml"

module Operator
  # MASTER/data/design.yml, as the block map that checks and lints read. One
  # reader, so a shape change in design.yml is one edit.
  #
  # It lives here rather than under checks/ because shared/ is what each app
  # vendors onto the VPS: rhythm_lint runs there, checks do not.
  module MasterDesign
    module_function

    # Read the owning checkout first. A deployed copy may explicitly name
    # its pub6 Rails tree, but must not borrow tokens from a pub5 checkout.
    def tokens_path
      source = File.expand_path("../data/design.yml", __dir__)
      return source if File.file?(File.expand_path("../constitution.yml", __dir__)) || File.readable?(source)

      configured = ENV["PUB6_RAILS_ROOT"].to_s.strip
      configured = ENV["PUB5_RAILS_ROOT"].to_s.strip if configured.empty?
      return if configured.empty?

      master = File.expand_path("../MASTER", configured)
      return unless File.file?(File.join(master, "constitution.yml"))

      File.join(master, "data", "design.yml")
    end

    def document(path = tokens_path)
      return {} unless path && File.file?(path)

      YAML.safe_load_file(path, aliases: true) || {}
    end

    def tokens(path = tokens_path) = document(path)["tokens"] || {}

    def dig(*keys, path: tokens_path) = tokens(path).dig(*keys.map(&:to_s))
  end
end
