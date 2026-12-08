# frozen_string_literal: true

pin "application"
pin_all_from "app/javascript/controllers", under: "controllers"
draw Shared::Engine.root.join("config/importmap_baseline.rb").realpath
