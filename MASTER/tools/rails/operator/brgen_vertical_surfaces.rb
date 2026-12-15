# frozen_string_literal: true

# One Brgen app owns every mounted engine. Keep the canonical paths here so
# source checks, page inventories and test discovery share the deploy layout.
module EngineRoots
  GLOB = "brgen/engines/**"

  # Paths are relative to RAILS/ and identify mountable engine roots.
  PATHS = {
    "marketplace" => "brgen/engines/marketplace",
    "dating" => "brgen/engines/dating",
    "maps" => "brgen/engines/maps",
    "tv" => "brgen/engines/radio/tv",
    "playlist" => "brgen/engines/radio/playlist",
    "takeaway" => "brgen/engines/marketplace/engines/takeaway",
  }.freeze

  # Messenger routes stay in brgen; its Stimulus controllers ship in an engine.
  ASSET_PATHS = PATHS.merge("messenger" => "brgen/engines/messenger").freeze

  # rest, globbed under every engine app hosts. brgen hosts them all; amber and bsdports none.
  def self.glob(rails_root, app, rest)
    return [] unless app == "brgen"

    Dir.glob(File.join(rails_root, GLOB, rest))
  end

  # Engines nest at any depth (takeaway sits under marketplace/engines/); a
  # ** followed by a path segment recurses. Keep every traversal here.
  def self.app_stylesheet_paths(rails_root, css: false)
    extension = css ? "{scss,css}" : "scss"
    Dir.glob(File.join(rails_root, "*/{app,engines/**/app}/assets/stylesheets/**/*.#{extension}"))
      .reject { |path| path.delete_prefix("#{rails_root}/").match?(%r{(?:\A|/)(?:vendor|node_modules|builds)/}) }
      .sort
  end

  def self.app_view_paths(rails_root)
    Dir.glob(File.join(rails_root, "*/app/views/**/*.erb")) +
      Dir.glob(File.join(rails_root, "*/engines/**/app/views/**/*.erb"))
  end

  def self.app_controller_paths(rails_root)
    Dir.glob(File.join(rails_root, "*/app/controllers/**/*.rb")) +
      Dir.glob(File.join(rails_root, "*/engines/**/app/controllers/**/*.rb"))
  end

  def self.app_locale_dirs(rails_root)
    (Dir.glob(File.join(rails_root, "*/config/locales")) +
     Dir.glob(File.join(rails_root, "*/engines/**/config/locales"))).uniq
  end

  # Locale dirs for one app's engines, in the shape self.glob already uses:
  # brgen hosts every engine, so anything else gets an empty answer. A tree's
  # flash keys merge its own locales with its engines' locales and nothing
  # else — amber's flash block must not leak into brgen's declared set.
  def self.engine_locale_dirs(rails_root, app)
    return [] unless app == "brgen"

    Dir.glob(File.join(rails_root, "brgen/engines/**/config/locales"))
  end
end
