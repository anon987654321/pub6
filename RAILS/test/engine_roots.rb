# frozen_string_literal: true

# In a checkout (or complete mirror), use its own Rails inventory. A deployed
# brgen test copy instead resolves the checkout through Shared::Contracts.
inventory = File.expand_path("../operator/brgen_vertical_surfaces.rb", __dir__)
unless File.file?(inventory)
  require_relative "../__shared/lib/shared/contracts"
  inventory = File.join(Shared::Contracts.root, "MASTER/tools/rails/operator/brgen_vertical_surfaces.rb")
end
require inventory
