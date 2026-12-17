# frozen_string_literal: true

require "open3"

module Studio
  # A subprocess contract shared by media tools: bounded wall-clock time,
  # separate stdout/stderr, and process-group cleanup on timeout or exceptions.
  module Subprocess
    class TimeoutError < StandardError; end
    class OutputLimitError < StandardError; end

    DEFAULT_STDOUT_LIMIT = 64 * 1024 * 1024
    DEFAULT_STDERR_LIMIT = 8 * 1024 * 1024
    READ_CHUNK = 16 * 1024

    module_function

    # Detect an executable on PATH without spawning a separate which process.
    # This deliberately accepts command names, not relative paths or directories.
    def on_path?(name, path: ENV.fetch("PATH", ""))
      name = name.to_s
      return false if name.empty? || name.include?(File::SEPARATOR)

      path.to_s.split(File::PATH_SEPARATOR).any? do |directory|
        candidate = File.join(directory, name)
        File.file?(candidate) && File.executable?(candidate)
      end
    end

    # Remove macOS malloc diagnostics flags from child processes without
    # mutating the operator's environment. Ruby children otherwise inherit
    # MallocStackLogging* and emit a warning on some macOS hosts.
    def environment(overrides = {})
      raise ArgumentError, "environment must be a Hash" unless overrides.is_a?(Hash)

      env = overrides.dup
      env.each_key { |key| env[key] = nil if key.to_s.start_with?("MallocStackLogging") }
      ENV.each_key { |key| env[key] = nil if key.start_with?("MallocStackLogging") }
      env
    end

    # Accept both Open3's positional environment hash (used by existing callers)
    # and the clearer env: keyword (used by the suite runner). Open3 only accepts
    # the environment as a leading positional argument; forwarding env: through
    # **options raises "wrong exec option symbol: env" before the child starts.
    def capture3(*command, timeout:, env: nil, binmode: false,
                 stdout_limit: DEFAULT_STDOUT_LIMIT, stderr_limit: DEFAULT_STDERR_LIMIT, **options)
      limits = [stdout_limit, stderr_limit].map { |value| positive_byte_limit(value) }
      limit = Float(timeout)
      raise ArgumentError, "timeout must be finite and positive" unless limit.finite? && limit.positive?
      raise ArgumentError, "command must not be empty" if command.empty?
      unless env.nil? || env.is_a?(Hash)
        raise ArgumentError, "env must be a Hash"
      end
      if !env.nil? && command.first.is_a?(Hash)
        raise ArgumentError, "environment supplied both positionally and by keyword"
      end

      positional = command.first.is_a?(Hash) ? command.shift.dup : {}
      positional.merge!(env) unless env.nil?
      command.unshift(environment(positional))
      raise ArgumentError, "command must not be empty" if command.length == 1

      deadline = monotonic + limit
      output = error_output = status = nil
      Open3.popen3(*command, pgroup: true, **options) do |stdin, stdout, stderr, waiter|
        output, error_output, status = collect_popen_output(command, waiter, stdin, stdout, stderr, deadline, limit, binmode:, limits:)
      end
      [output, error_output, status]
    end

    def positive_byte_limit(value)
      raise ArgumentError, "output limits must be positive integers" unless value.is_a?(Integer) && value.positive?

      value
    end
    private_class_method :positive_byte_limit

    def collect_popen_output(command, waiter, stdin, stdout, stderr, deadline, limit, binmode:, limits:)
      completed = false
      begin
        [stdin, stdout, stderr].each(&:binmode) if binmode
        stdin.close
        streams = { stdout => ["stdout", limits[0]], stderr => ["stderr", limits[1]] }
        output, error_output = drain_streams(streams, deadline, command)
        remaining = deadline - monotonic
        unless remaining.positive? && waiter.join(remaining)
          raise TimeoutError, "process timed out after #{limit.round(3)}s: #{command_label(command)}"
        end

        status = waiter.value
        completed = true
        [output, error_output, status]
      ensure
        terminate_group(waiter) unless completed
        close_popen_streams(stdin, stdout, stderr)
      end
    end
    private_class_method :collect_popen_output

    # Read both pipes fairly under the same deadline. Overflow is a failure,
    # never a truncated success; the caller's ensure terminates the group.
    def drain_streams(streams, deadline, command)
      buffers = streams.transform_values { +"".b }
      pending = streams.keys
      until pending.empty?
        remaining = deadline - monotonic
        ready = IO.select(pending, nil, nil, remaining) if remaining.positive?
        unless remaining.positive? && ready
          labels = pending.map { |io| streams.fetch(io).first }.join("/")
          raise TimeoutError, "process timed out waiting for #{labels}: #{command_label(command)}"
        end

        ready.first.each do |io|
          label, cap = streams.fetch(io)
          buffer = buffers.fetch(io)
          chunk = io.read_nonblock([READ_CHUNK, cap - buffer.bytesize + 1].min, exception: false)
          case chunk
          when nil then pending.delete(io)
          when :wait_readable then next
          else
            if buffer.bytesize + chunk.bytesize > cap
              raise OutputLimitError, "#{label} exceeded #{cap} bytes: #{command_label(command)}"
            end
            buffer << chunk
          end
        end
      end
      buffers.map { |io, buffer| buffer.force_encoding(io.external_encoding || Encoding.default_external) }
    end
    private_class_method :drain_streams

    def close_popen_streams(stdin, stdout, stderr)
      [stdin, stdout, stderr].each do |io|
        io.close unless io.closed?
      rescue IOError, SystemCallError
        nil
      end
    end
    private_class_method :close_popen_streams

    def terminate_group(waiter)
      signal_group("TERM", waiter.pid)
      waiter.join(0.25)
      # Even after the leader exits, a descendant can keep the pipes open. Signal
      # the process group again so timed-out grandchildren cannot outlive the call.
      signal_group("KILL", waiter.pid)
      waiter.join(1)
    end
    private_class_method :terminate_group

    def signal_group(signal, pid)
      ::Process.kill(signal, -pid)
    rescue Errno::ESRCH, Errno::EPERM, Errno::EINVAL
      nil
    end
    private_class_method :signal_group

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
    private_class_method :monotonic

    def command_label(command)
      first = command.find { |part| !part.is_a?(Hash) }
      File.basename(first.to_s)
    end
    private_class_method :command_label
  end
end
