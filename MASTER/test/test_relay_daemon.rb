# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "socket"
require "stringio"
require "tmpdir"
require_relative "helper"
require_relative "../tools/relay/daemon"

class StubBackend
  attr_reader :requests

  def initialize(responses)
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr.fetch(1)
    @responses = responses
    @requests = []
    @thread = Thread.new { loop { accept_one } }
  end

  def url = "http://127.0.0.1:#{@port}/v1"

  def stop
    @server.close
  rescue IOError
    nil
  ensure
    @thread.kill
  end

  private

  def accept_one
    socket = @server.accept
    request_line = socket.gets.to_s
    headers = +""
    while (line = socket.gets)
      headers << line
      break if line == "\r\n"
    end
    length = headers[/^Content-Length:\s*(\d+)/i, 1].to_i
    body = socket.read(length).to_s
    @requests << [request_line, headers, body]
    status, extra, payload = @responses.shift || [200, {}, { "choices" => [{ "message" => { "content" => "ok" } }] }]
    write_response(socket, status, extra, payload)
  rescue IOError, SystemCallError
    nil
  ensure
    socket&.close
  end

  def write_response(socket, status, extra, payload)
    json = payload.is_a?(String) ? payload : JSON.generate(payload)
    reason = { 200 => "OK", 429 => "Too Many Requests", 500 => "Internal Server Error" }.fetch(status, "Error")
    head = +"HTTP/1.1 #{status} #{reason}\r\nContent-Type: application/json\r\n"
    extra.each { |name, value| head << "#{name}: #{value}\r\n" }
    head << "Content-Length: #{json.bytesize}\r\nConnection: close\r\n\r\n"
    socket.write(head)
    socket.write(json)
  end
end

class TestRelayDaemon < Minitest::Test
  def setup
    @dir = Dir.mktmpdir("relay-daemon-")
    File.chmod(0o700, @dir)
    marker = File.join(@dir, ".session")
    File.write(marker, "#{Process.pid}\n")
    File.chmod(0o600, marker)
    @out = StringIO.new
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir && File.exist?(@dir)
  end

  def request(number = 1, body = nil)
    path = File.join(@dir, format("request-%04d.json", number))
    File.write(path, JSON.generate(body || { "model" => "fixture", "messages" => [{ "role" => "user", "content" => "secret" }] }))
    File.chmod(0o600, path)
    path
  end

  def daemon(backend, **options)
    Master::RelayDaemon.new(dir: @dir, backend_url: backend.url, backend_key: "test-key",
                            signals: false, io: @out, poll: 0.01, retry_base: 0.01, **options)
  end

  def reply(number = 1)
    JSON.parse(File.read(File.join(@dir, format("reply-%04d.json", number))))
  end

  def test_forwards_body_and_writes_atomic_reply
    backend = StubBackend.new([[200, {}, { "choices" => [{ "message" => { "content" => "status: PASS" } }] }]])
    request
    assert_equal 1, daemon(backend, max_turns: 1).run
    assert_equal "status: PASS", reply.dig("choices", 0, "message", "content")
    assert_equal 0o600, File.stat(File.join(@dir, "reply-0001.json")).mode & 0o777
    assert_equal "/v1/chat/completions", backend.requests.first.first.split.fetch(1)
    assert_equal false, JSON.parse(backend.requests.first.last)["stream"]
    refute_includes @out.string, "secret"
    refute_includes @out.string, "test-key"
  ensure
    backend&.stop
  end

  def test_model_override_replaces_request_model
    backend = StubBackend.new([[200, {}, { "choices" => [{ "message" => { "content" => "ok" } }] }]])
    request
    daemon(backend, max_turns: 1, model: "relay-model").run
    assert_equal "relay-model", JSON.parse(backend.requests.first.last)["model"]
  ensure
    backend&.stop
  end

  def test_retries_429_and_honors_retry_after
    backend = StubBackend.new([
      [429, { "Retry-After" => "0" }, { "error" => "busy" }],
      [200, {}, { "choices" => [{ "message" => { "content" => "ok" } }] }]
    ])
    request
    assert_equal 1, daemon(backend, max_turns: 1, attempts: 2).run
    assert_equal 2, backend.requests.size
    assert_equal "ok", reply.dig("choices", 0, "message", "content")
  ensure
    backend&.stop
  end

  def test_writes_openai_error_body_after_bounded_failure
    backend = StubBackend.new([[500, {}, { "error" => "down" }], [500, {}, { "error" => "down" }]])
    request
    assert_equal 1, daemon(backend, max_turns: 1, attempts: 2).run
    assert_equal "relay_error", reply.dig("error", "type")
    assert_includes reply.dig("error", "message"), "HTTP 500"
  ensure
    backend&.stop
  end

  def test_existing_reply_is_not_overwritten
    backend = StubBackend.new([])
    request
    path = File.join(@dir, "reply-0001.json")
    File.write(path, "{}")
    File.chmod(0o600, path)
    daemon(backend).send(:serve, File.join(@dir, "request-0001.json"))
    assert_equal "{}", File.read(path)
    assert_empty backend.requests
  ensure
    backend&.stop
  end

  def test_rejects_public_relay_directory
    backend = StubBackend.new([])
    File.chmod(0o755, @dir)
    error = assert_raises(Master::RelayDaemon::Error) { daemon(backend) }
    assert_includes error.message, "private"
  ensure
    backend&.stop
  end

  def test_rejects_plain_http_off_loopback
    error = assert_raises(Master::RelayDaemon::Error) do
      Master::RelayDaemon.new(dir: @dir, backend_url: "http://example.com/v1", backend_key: "x", signals: false)
    end
    assert_includes error.message, "HTTPS or loopback"
  end

  def test_rejects_loopback_hostname_prefix_and_accepts_ipv6
    assert_raises(Master::RelayDaemon::Error) do
      Master::RelayDaemon.new(dir: @dir, backend_url: "http://127.example.com/v1", backend_key: "x", signals: false)
    end
    ipv6 = Master::RelayDaemon.new(dir: @dir, backend_url: "http://[::1]/v1", backend_key: "x", signals: false)
    assert ipv6
  end

  def test_retry_after_is_bounded
    backend = StubBackend.new([])
    relay = daemon(backend)
    ["99999999", (Time.now + 86_400).httpdate].each do |delay|
      error = assert_raises(Master::RelayDaemon::Error) { relay.send(:retry_after, "Retry-After" => delay) }
      assert_includes error.message, "exceeds 60-second budget"
    end
    assert_equal 0, relay.send(:retry_after, "Retry-After" => "0")
    assert_nil relay.send(:retry_after, "Retry-After" => "invalid")
  ensure
    backend&.stop
  end

  def test_reply_published_during_serialization_is_not_replaced
    backend = StubBackend.new([])
    relay = daemon(backend)
    path = File.join(@dir, "reply-0001.json")
    generate = JSON.method(:generate)
    JSON.stub(:generate, ->(body) { File.write(path, "winner"); generate.call(body) }) do
      assert_raises(Master::RelayDaemon::Error) { relay.send(:write_reply, "0001", { "choices" => [] }) }
    end
    assert_equal "winner", File.read(path)
    assert_equal [".session", "reply-0001.json"], Dir.children(@dir).sort
  ensure
    backend&.stop
  end

  def test_allows_keyless_backend_and_omits_authorization
    backend = StubBackend.new([[200, {}, { "choices" => [{ "message" => { "content" => "ok" } }] }]])
    request
    relay = Master::RelayDaemon.new(dir: @dir, backend_url: backend.url, backend_key: "",
                                   signals: false, io: @out, poll: 0.01, retry_base: 0.01, max_turns: 1)
    assert_equal 1, relay.run
    refute_match(/^authorization:/i, backend.requests.first[1])
    assert_equal "ok", reply.dig("choices", 0, "message", "content")
  ensure
    backend&.stop
  end
end
