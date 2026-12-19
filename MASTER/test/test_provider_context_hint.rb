# frozen_string_literal: true

require "minitest/autorun"
require "socket"
require_relative "../lib/master/provider"

# A local daemon refuses an oversized prompt with a 400 that states the cause in
# its own words. The refusal keeps the body out of the message, so the only way
# the operator learns the remedy is a hint built from one known phrase.
class TestProviderContextHint < Minitest::Test
  OLLAMA_REFUSAL = '{"error":{"message":"the prompt is longer than the context length ' \
                   'currently available to the model; shorten the prompt, adjust the context ' \
                   'length in settings, or use a model with a longer context length"}}'
  OTHER_REFUSAL = '{"error":{"message":"model SECRET-MARKER not found"}}'

  def provider(port)
    Master::Provider.new(name: "ollama", model: "fixture", key: nil,
      base: "http://127.0.0.1:#{port}/v1", format: :openai, timeout: 5)
  end

  def refusal(body)
    server, port, worker = refusing_server(body)
    error = assert_raises(Master::Provider::Error) do
      Master::Provider.stub(:installed_local_models, ["fixture:latest"]) do
        provider(port).chat(system: "S", history: [], tools: [])
      end
    end
    yield error.message
  ensure
    server&.close
    worker&.kill
    worker&.join
  end

  def refusing_server(body)
    server = TCPServer.new("127.0.0.1", 0)
    worker = Thread.new do
      loop do
        socket = server.accept
        begin
          drain(socket)
          socket.write("HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\n" \
                       "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        rescue IOError, SystemCallError
          nil
        ensure
          socket.close
        end
      end
    rescue IOError, SystemCallError
      nil
    end
    [server, server.addr.fetch(1), worker]
  end

  def drain(socket)
    headers = []
    while (line = socket.gets)
      break if line == "\r\n"

      headers << line
    end
    socket.read(headers.join[/^Content-Length: (\d+)/i, 1].to_i)
  end

  def test_context_refusal_names_the_daemon_setting
    refusal(OLLAMA_REFUSAL) do |message|
      assert_includes message, "OLLAMA_CONTEXT_LENGTH=16384"
      assert_includes message, "body withheld for privacy"
    end
  end

  def test_other_refusals_stay_silent_about_context
    refusal(OTHER_REFUSAL) do |message|
      refute_includes message, "OLLAMA_CONTEXT_LENGTH"
      assert_includes message, "body withheld for privacy"
    end
  end

  def test_refusal_never_quotes_the_body
    refusal(OTHER_REFUSAL) do |message|
      refute_includes message, "SECRET-MARKER"
      refute_includes message, "not found"
    end
  end
end
