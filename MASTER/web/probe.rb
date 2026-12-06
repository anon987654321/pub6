# frozen_string_literal: true

require "net/http"
require "json"
require_relative "../lib/master"
require_relative "../lib/master/web"

# Probe the staging listener directly; do not use a production credential.
module FaceProbe
  module_function

  def run(env)
    origin = env.fetch("MASTER_WEB_ORIGIN")
    host = Master::Web.public_host(origin)
    port = Integer(env.fetch("MASTER_WEB_PORT", "53188"))
    raise ArgumentError, "probe requires a non-production staging port" if port == 53187

    access = Master::Web.public_token(env.fetch("MASTER_WEB_TOKEN_FILE"))
    http = Net::HTTP.new("127.0.0.1", port, nil)
    http.open_timeout = 3
    http.read_timeout = 10
    http.start do |session|
      expect(session.get("/up"), 200, "health")
      page = session.get("/", "Host" => host)
      expect(page, 200, "face")
      raise "face leaked access credential" if page.body.include?(access)
      raise "face disconnected" unless page.body.include?('name="master-runtime" content="connected"')

      preview = session.get("/preview", "Host" => host)
      expect(preview, 200, "embedded preview")
      raise "preview exposed connected runtime" unless preview.body.include?('name="master-runtime" content="embedded"')
      raise "preview leaked access credential" if preview.body.include?(access)
      ancestors = Master::Web.embed_origins(env)
      allowed = ancestors.empty? ? "'none'" : ancestors.join(" ")
      raise "unexpected preview frame policy" unless preview["content-security-policy"].include?("frame-ancestors #{allowed};")
      raise "operator page can be framed" unless page["content-security-policy"].include?("frame-ancestors 'none';")
      raise "preview can connect" unless preview["content-security-policy"].include?("connect-src 'none';")
      raise "preview allows devices" unless preview["permissions-policy"].include?("camera=(), microphone=()")

      %w[/particles.js /speech.js].each { |path| expect(session.get(path, "Host" => host), 200, path) }
      expect(turn(session, host, origin, nil, "/status"), 401, "missing credential")
      expect(turn(session, host, "https://invalid.example", access, "/status"), 403, "foreign origin")
      %w[/status /help].each { |command| check_turn(session, host, origin, access, command, "PASS") }
      ["/fix MASTER", "/check MASTER"].each { |command| check_turn(session, host, origin, access, command, "REFUSED") }
    end
    puts "web0: staging transport and access boundaries PASS"
  end

  def turn(session, host, origin, access, command)
    headers = { "Host" => host, "Origin" => origin, "Content-Type" => "application/json" }
    headers["Authorization"] = "Bearer #{access}" if access
    session.post("/turn", JSON.generate(text: command), headers)
  end

  def check_turn(session, host, origin, access, command, status)
    response = turn(session, host, origin, access, command)
    expect(response, 200, command)
    raise "#{command}: unexpected status" unless JSON.parse(response.body).fetch("status") == status
  end

  def expect(response, code, label)
    raise "#{label}: expected HTTP #{code}, got #{response.code}" unless response.code.to_i == code

    puts "web0: #{label} HTTP #{code}"
  end
end

FaceProbe.run(ENV) if $PROGRAM_NAME == __FILE__
