# frozen_string_literal: true

require "net/http"
require "json"
require "digest"
require "socket"
require "tmpdir"
require "securerandom"
require "rbconfig"
require_relative "../../MASTER/lib/master"
require_relative "../../MASTER/lib/master/web"

# Probe the staging listener directly; do not use a production credential.
module FaceProbe
  module_function

  PORT = 53188
  WEB = File.expand_path(__dir__)

  def run(env)
    refuse_production!
    origin = env.fetch("MASTER_WEB_ORIGIN")
    host = Master::Web.public_host(origin)
    port = Integer(env.fetch("MASTER_WEB_PORT", PORT.to_s))
    raise ArgumentError, "probe requires staging port #{PORT}" unless port == PORT

    access = Master::Web.public_token(env.fetch("MASTER_WEB_TOKEN_FILE"))
    http = Net::HTTP.new("127.0.0.1", port, nil)
    http.open_timeout = 3
    http.read_timeout = 10
    http.start do |session|
      expect(session.get("/up"), 200, "health")
      verify_pages(session, host, access, env)
      expect(turn(session, host, origin, nil, "/status"), 401, "missing credential")
      expect(turn(session, host, "https://invalid.example", access, "/status"), 403, "foreign origin")
      %w[/status /help /prompt /law].each { |command| check_turn(session, host, origin, access, command, "PASS") }
      verify_browser_session(session, host, origin, access)
      ["/fix MASTER", "/check MASTER"].each { |command| check_turn(session, host, origin, access, command, "REFUSED") }
    end
    puts "web0: staging transport and access boundaries PASS"
  end

  def verify_pages(session, host, access, env)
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

    verify_page_assets(session, host, page, preview)
  end

  def verify_page_assets(session, host, page, preview)
    source = File.read(File.join(WEB, "index.html"), encoding: "UTF-8")
    source = source.sub("<style>", "<style>\n#{Master::Web.face_styles}")
    expected = {
      "/" => source.sub('name="master-runtime" content="preview"', 'name="master-runtime" content="connected"'),
      "/preview" => source.sub('name="master-runtime" content="preview"', 'name="master-runtime" content="embedded"')
    }
    { "/" => page, "/preview" => preview }.each do |path, response|
      verify_asset(response, expected.fetch(path), path)
      verify_inline_policy(response)
    end
    offline = session.get("/offline", "Host" => host)
    verify_asset(offline, source.sub('name="master-runtime" content="preview"', 'name="master-runtime" content="offline"'), "/offline")
    verify_inline_policy(offline)
    raise "offline face can connect" unless offline["content-security-policy"].include?("connect-src 'none';")
    raise "offline face allows devices" unless offline["permissions-policy"].include?("camera=(), microphone=()")
    verify_worker(session, host, offline)
    %w[particles.js speech.js manifest.webmanifest icon.svg].each do |name|
      verify_asset(session.get("/#{name}", "Host" => host), File.binread(File.join(WEB, name)), "/#{name}")
    end
    verify_asset(session.get("/dot_navigation.js", "Host" => host), File.binread(Master::Web::DOT_SCRIPT), "/dot_navigation.js")
    font_path = "/fonts/#{Master::Web::FONT_NAME}"
    font = session.get(font_path, "Host" => host)
    verify_asset(font, File.binread(Master::Web::FONT), font_path)
    raise "wrong font media type" unless font["content-type"] == "font/woff2"
  end

  def verify_worker(session, host, offline)
    worker = session.get("/worker.js", "Host" => host)
    template = File.binread(File.join(WEB, "worker.js"))
    digest = Digest::SHA256.new.update(offline.body.b)
    ["particles.js", "speech.js", Master::Web::DOT_SCRIPT, "voice_dsp.js", Master::Web::FONT, "manifest.webmanifest", "icon.svg"].each do |name|
      digest.update(File.binread(File.expand_path(name, WEB)))
    end
    verify_asset(worker, template.sub("__MASTER_ASSET_VERSION__", digest.update(template).hexdigest), "/worker.js")
  end

  # The supervised rehearsal never reads /etc/master.env or changes rc.d.
  # It owns only the child process, ephemeral token and temporary state.
  def rehearse(env, transport: "falcon")
    raise ArgumentError, "unknown staging transport" unless %w[falcon webrick].include?(transport)

    refuse_production!
    raise ArgumentError, "run staging as an unprivileged user" if Process.euid.zero?
    origin = env.fetch("MASTER_WEB_ORIGIN", "https://ai.brgen.no")
    Master::Web.public_host(origin)
    Master::Web.embed_origins(env)
    TCPServer.open("127.0.0.1", PORT) { |listener| listener.close }

    Dir.mktmpdir("master-face-stage-") do |dir|
      child_env = rehearsal_environment(env, origin, dir)
      command = rehearsal_command(transport)
      pid = Process.spawn(child_env, *command, chdir: WEB, unsetenv_others: true, pgroup: true)
      begin
        await_listener(pid)
        run(child_env)
      ensure
        stop_child(pid)
      end
      TCPServer.open("127.0.0.1", PORT) { |listener| listener.close }
    end
    puts "web0: #{transport} staging rehearsal and listener release PASS"
  end

  def rehearsal_environment(env, origin, dir)
    token_path = File.join(dir, "access")
    File.open(token_path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      file.puts SecureRandom.hex(32)
    end
    env.to_h.slice("PATH", "HOME", "GEM_HOME", "GEM_PATH", "BUNDLE_PATH").merge(
      "MASTER_WEB_ORIGIN" => origin, "MASTER_WEB_PORT" => PORT.to_s,
      "BUNDLE_FROZEN" => "true",
      "MASTER_WEB_TOKEN_FILE" => token_path, "XDG_STATE_HOME" => dir,
      "RAILS_ENV" => "production", "SECRET_KEY_BASE" => SecureRandom.hex(64),
      "MASTER_WEB_EMBED_ORIGINS" => env.fetch("MASTER_WEB_EMBED_ORIGINS", "")
    )
  end

  def rehearsal_command(transport)
    if transport == "falcon"
      ["bundle", "exec", "falcon", "host"]
    else
      [RbConfig.ruby, File.join(WEB, "probe.rb"), "--webrick-child"]
    end
  end

  def webrick_child(env)
    refuse_production!
    raise ArgumentError, "run staging as an unprivileged user" if Process.euid.zero?
    raise ArgumentError, "staging port required" unless Integer(env.fetch("MASTER_WEB_PORT")) == PORT

    Master::Web.serve_loopback(Master::Web.public_from_env(env), port: PORT)
  end

  def refuse_production!
    if Master::ProductionHost.detected?
      raise ArgumentError, "staging rehearsal is prohibited on vm23"
    end
  end

  def await_listener(pid)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
    loop do
      raise "staging server exited before readiness" if Process.waitpid(pid, Process::WNOHANG)
      begin
        Socket.tcp("127.0.0.1", PORT, connect_timeout: 1) { |socket| socket.close }
        return
      rescue Errno::ECONNREFUSED
        raise "staging listener did not become ready" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

        sleep 0.1
      end
    end
  end

  def stop_child(pid)
    # Never signal a process group after its leader has been reaped.
    return if Process.waitpid(pid, Process::WNOHANG)

    Process.kill("TERM", -pid)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    loop do
      return if Process.waitpid(pid, Process::WNOHANG)
      break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.1
    end
    Process.kill("KILL", -pid)
    Process.waitpid(pid)
  rescue Errno::ECHILD
    # Already reaped by the readiness check.
    nil
  rescue Errno::ESRCH
    # The supervised process exited between the wait and signal.
    Process.waitpid(pid)
  end

  def verify_asset(response, expected, path)
    expect(response, 200, path)
    raise "#{path}: response differs from checked-out source" unless response.body.b == expected.b

    puts "web0: #{path} sha256=#{Digest::SHA256.hexdigest(response.body)}"
  end

  def verify_inline_policy(response)
    policy = response.fetch("content-security-policy")
    %w[script style].each do |tag|
      source = response.body.match(%r{<#{tag}>(.*?)</#{tag}>}m).captures.first
      hash = "'sha256-#{Digest::SHA256.base64digest(source)}'"
      raise "missing inline #{tag} integrity" unless policy.include?(hash)
    end
  end

  def verify_browser_session(session, host, origin, access)
    headers = { "Host" => host, "Origin" => origin, "Authorization" => "Bearer #{access}" }
    login = session.post("/session", "", headers)
    expect(login, 200, "browser login")
    cookie = login.fetch("set-cookie")
    %w[HttpOnly Secure SameSite=Strict Path=/ Max-Age=43200].each do |flag|
      raise "missing browser cookie flag #{flag}" unless cookie.include?(flag)
    end
    raise "browser cookie contains operator credential" if cookie.include?(access)

    headers.delete("Authorization")
    headers["Cookie"] = cookie.split(";").first
    headers["Content-Type"] = "application/json"
    expect(session.post("/turn", JSON.generate(text: "/status"), headers), 200, "cookie restore")
    logout = session.post("/turn", JSON.generate(text: "/quit"), headers)
    expect(logout, 200, "browser logout")
    raise "logout did not expire browser cookie" unless logout.fetch("set-cookie").include?("Max-Age=0")
    expect(session.post("/turn", JSON.generate(text: "/status"), headers), 401, "revoked browser cookie")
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

if $PROGRAM_NAME == __FILE__
  case ARGV
  when [] then FaceProbe.run(ENV)
  when ["--rehearse"] then FaceProbe.rehearse(ENV)
  when ["--rehearse", "--webrick"] then FaceProbe.rehearse(ENV, transport: "webrick")
  when ["--webrick-child"] then FaceProbe.webrick_child(ENV)
  else abort "usage: ruby RAILS/master/probe.rb [--rehearse [--webrick]]"
  end
end
