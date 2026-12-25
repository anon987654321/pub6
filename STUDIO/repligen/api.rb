# frozen_string_literal: true

require "json"
require "stringio"

module Studio
  # The machine boundary for the STUDIO tools.
  #
  # Each tool is an interactive CLI for a person and an API for MASTER. This is
  # the API half: one request in, one JSON response out, over the same
  # subprocess boundary MASTER already uses, so MASTER never meets a prompt and
  # never has to parse a human's progress lines.
  #
  #   ruby STUDIO/photo/selfie/lora.rb  api '{"action":"validate","subject":"ragnhild"}'
  #
  # The request is a JSON object whose "action" names a handler the tool
  # registers; the remaining keys are that handler's arguments. The response is
  # always a single JSON object: {"ok":true,"result":…} or {"ok":false,"error":…}.
  # Exit status is 0 on ok and 1 on error, so a caller may check either.
  module Api
    module_function

    # True when argv asks for the API rather than the interactive CLI.
    def requested?(argv) = argv.first == "api"

    # Run one API request. `actions` maps an action name (String) to a callable
    # that takes the request Hash (string keys) and returns a JSON-serializable
    # result. Writes exactly one JSON line to `output` and returns the status.
    #
    # The handler runs with $stdout and $stderr captured, so a tool that prints
    # progress while it works still leaves the JSON the only thing on the wire.
    # The captured chatter rides back under "output" for a caller that wants it.
    def respond(actions, argv:, input: $stdin, output: $stdout)
      request = read_request(argv, input)
      action = request["action"].to_s
      handler = actions[action]
      raise ArgumentError, "unknown action #{action.inspect}; known: #{actions.keys.sort.join(', ')}" unless handler

      result, chatter = capture { handler.call(request) }
      payload = { "ok" => true, "result" => result }
      payload["output"] = chatter unless chatter.empty?
      output.puts(JSON.generate(payload))
      0
    rescue StandardError => error
      output.puts(JSON.generate("ok" => false, "error" => "#{error.class}: #{error.message}"))
      1
    end

    # Run the block with the process's standard streams diverted to buffers.
    def capture
      out = StringIO.new
      err = StringIO.new
      original_out = $stdout
      original_err = $stderr
      $stdout = out
      $stderr = err
      value = yield
      [value, [out.string, err.string].reject(&:empty?).join]
    ensure
      $stdout = original_out
      $stderr = original_err
    end

    # The request is the JSON after "api", or stdin when none was given, so a
    # caller can pass a large request without a shell-quoting limit.
    def read_request(argv, input)
      payload = argv[1]
      payload = input.read if payload.nil? || payload.empty?
      raise ArgumentError, "empty API request" if payload.to_s.strip.empty?

      parsed = JSON.parse(payload)
      raise ArgumentError, "API request must be a JSON object" unless parsed.is_a?(Hash)

      parsed
    end
  end
end

module Studio
  # The shared question-asker for the STUDIO tools.
  #
  # Each tool is an interactive CLI: run it with no arguments and it asks what to
  # do, so an operator never has to remember a flag. The flags still work, for
  # scripts and for the tests that call the libraries directly.
  #
  # Answers come from $stdin/$stdout. A caller can pass input/output (the tests
  # do), and when the input is not a terminal every question takes its default,
  # so a piped, redirected or automated run never blocks on a prompt.
  class Interactive
    def initialize(input: $stdin, output: $stdout, tty: nil)
      @input = input
      @output = output
      @tty = tty.nil? ? (input.respond_to?(:tty?) && input.tty?) : tty
    end

    def tty? = @tty

    # One question with a default. A blank answer keeps the default.
    def ask(question, default: nil)
      return default unless tty?

      @output.print(prompt(question, default))
      @output.flush if @output.respond_to?(:flush)
      line = @input.gets
      return default if line.nil?

      answer = line.strip
      answer.empty? ? default : answer
    end

    # A numbered choice. `options` is a list of strings, or of [label, value]
    # pairs when the label shown and the value returned differ. Returns the
    # chosen value (the string itself for a plain list).
    def choose(question, options, default: nil)
      raise ArgumentError, "choose needs at least one option" if options.empty?

      labels = options.map { |option| option.is_a?(Array) ? option.first : option }
      values = options.map { |option| option.is_a?(Array) ? option.last : option }
      return values.first unless tty?

      @output.puts(question)
      labels.each_with_index { |label, index| @output.puts("  #{index + 1}) #{label}") }
      default_index = default ? values.index(default) : 0
      picked = ask("Choose", default: (default_index || 0) + 1)
      index = picked.to_i
      index.between?(1, values.size) ? values[index - 1] : values[default_index || 0]
    end

    # A yes/no question; `default` decides what a blank answer means.
    def confirm(question, default: true)
      return default unless tty?

      hint = default ? "Y/n" : "y/N"
      answer = ask("#{question} [#{hint}]", default: default ? "y" : "n").to_s.strip.downcase
      answer.start_with?("y")
    end

    # A number within a range, re-asking on nonsense in a real session.
    def number(question, default:, range:)
      return default unless tty?

      answer = ask("#{question} (#{range})", default: default)
      value = Integer(answer.to_s, exception: false)
      value && range.cover?(value) ? value : default
    end

    private

    def prompt(question, default)
      default.nil? ? "#{question}: " : "#{question} [#{default}]: "
    end
  end
end
