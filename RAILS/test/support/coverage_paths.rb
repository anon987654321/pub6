# frozen_string_literal: true

# Both coverage contracts resolve a claimed source file the same way: the app
# directory first, then the vertical engine that serves it.
module CoveragePaths
  ROOT = File.expand_path("../..", __dir__)

  # Vertical engines live under brgen/engines/, except Marketplace's food
  # engine, which is intentionally nested inside the Marketplace package.
  ENGINE_ROOTS = {
    "dating" => "brgen/engines/dating",
    "marketplace" => "brgen/engines/marketplace",
    "playlist" => "brgen/engines/playlist",
    "takeaway" => "brgen/engines/marketplace/engines/takeaway",
    "tv" => "brgen/engines/tv",
    "maps" => "brgen/engines/maps",
  }.freeze

  def app_path(app, relative)
    direct = File.join(ROOT, app, relative)
    return direct if File.file?(direct)

    vertical = relative[%r{\A(?:app|test)/(?:models|controllers|views)/([a-z_]+)/}, 1]
    engine_root = ENGINE_ROOTS[vertical]
    return direct unless engine_root

    File.join(ROOT, engine_root, relative)
  end

  def routing_surface(app)
    files = [File.join(ROOT, app, "config", "routes.rb")] +
            ENGINE_ROOTS.values.map { |root| File.join(ROOT, root, "config", "routes.rb") }
    present = files.select { |f| File.file?(f) }
    assert present.any?, "missing #{app}/config/routes.rb"
    present.map { |f| File.read(f) }.join("\n")
  end
end
