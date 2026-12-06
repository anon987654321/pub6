# frozen_string_literal: true

require "yaml"

module Operator
  # MASTER/data/tokens.yml, as the block map that checks
  # and lints read.
  #
  # Five checks and one lint each opened that file and dug `["design_rules"]`
  # themselves, and each resolved the path its own way. When the design blocks
  # became rules -- `tier: design`, the old section under `config` -- that was
  # six edits for one shape change, and the next shape change would be six
  # again.
  #
  # It lives here rather than under checks/ because shared/ is what each app
  # vendors onto the VPS: rhythm_lint runs there, checks do not.
  module MasterDesign
    module_function

    # Read the owning checkout first. A deployed copy may explicitly name
    # its pub6 Rails tree, but must not borrow tokens from a pub5 checkout.
    def tokens_path
      source = File.expand_path("../data/tokens.yml", __dir__)
      return source if File.file?(File.expand_path("../constitution.yml", __dir__)) || File.readable?(source)

      configured = ENV["PUB6_RAILS_ROOT"].to_s.strip
      configured = ENV["PUB5_RAILS_ROOT"].to_s.strip if configured.empty?
      return if configured.empty?

      master = File.expand_path("../MASTER", configured)
      return unless File.file?(File.join(master, "constitution.yml"))

      File.join(master, "data", "tokens.yml")
    end

    def document(path = tokens_path)
      return {} unless path && File.file?(path)

      YAML.safe_load_file(path, aliases: true) || {}
    end

    def blocks(path = tokens_path) = document(path)["tokens"] || {}

    def tokens(path = tokens_path) = document(path)["tokens"] || {}

    # Compatibility name retained at the canonical reader: design_system is the token map.
    def design_system(path = tokens_path) = tokens(path)

    def dig(*keys, path: tokens_path) = blocks(path).dig(*keys.map(&:to_s))
  end
end
