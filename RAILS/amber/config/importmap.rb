# frozen_string_literal: true

enable_integrity!

pin "application"
pin_all_from "app/javascript/controllers", under: "controllers"

# Shared pins live in the engine. The path is this app's own tree, never input,
# and instance_eval keeps the mapper as self exactly as Rails draws this file.
instance_eval(Shared::Engine.root.join("config/importmap_baseline.rb").read,
              "config/importmap_baseline.rb")

# stimulus_boot_social.js (shared with brgen, not bsdports) and
# stimulus_boot_amber.js (amber only). Pinned per app rather than in
# importmap_baseline.rb, which bsdports also evaluates – bsdports imports
# neither, so its importmap carries no pin for them.
pin "pub5/stimulus_boot_social", to: "stimulus_boot_social.js"
pin "pub5/stimulus_boot_amber", to: "stimulus_boot_amber.js"
