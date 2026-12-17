# frozen_string_literal: true

# A separate read-only origin on the existing Falcon listener. No Rails
# session, controller, public directory or arbitrary filesystem path.
class TrymSite
  HOST = /\Atrym\.amber\.nu(?::443)?\z/i
  FILES = {
    "/" => ["trym/trym.html", "text/html; charset=utf-8"],
    "/trym.html" => ["trym/trym.html", "text/html; charset=utf-8"],
    "/sw.js" => ["trym/sw.js", "text/javascript; charset=utf-8"],
    "/manifest.webmanifest" => ["trym/manifest.webmanifest", "application/manifest+json"],
    "/icon.svg" => ["trym/icon.svg", "image/svg+xml"],
    "/icon-maskable.svg" => ["trym/icon-maskable.svg", "image/svg+xml"],
    "/data/dilla.json" => ["data/dilla.json", "application/json"]
  }.freeze

  def initialize(app, root)
    @app = app
    @root = root
  end

  def call(env)
    return @app.call(env) unless HOST.match?(env["HTTP_HOST"].to_s)

    serve(env)
  end

  private

  def serve(env)
    method = env["REQUEST_METHOD"]
    return response(405, "Method not allowed", head: false, extra: { "allow" => "GET, HEAD" }) unless %w[GET HEAD].include?(method)

    head = method == "HEAD"
    path = env["PATH_INFO"]
    if path == "/up"
      ready = FILES.values.all? { |file, _| File.file?(File.join(@root, file)) }
      return response(ready ? 200 : 503, ready ? "OK" : "Unavailable", head:)
    end

    file, type = FILES[path]
    return response(404, "Not found", head:) unless file

    response(200, File.binread(File.join(@root, file)), head:, type:)
  rescue Errno::ENOENT, Errno::EACCES
    response(503, "Unavailable", head: method == "HEAD")
  end

  def response(status, body, head:, type: "text/plain; charset=utf-8", extra: {})
    headers = {
      "content-type" => type,
      "content-length" => body.bytesize.to_s,
      "cache-control" => "no-cache",
      "x-content-type-options" => "nosniff",
      "referrer-policy" => "no-referrer"
    }.merge(extra)
    [status, headers, head ? [] : [body]]
  end
end
