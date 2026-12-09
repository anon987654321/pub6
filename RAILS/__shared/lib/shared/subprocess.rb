# frozen_string_literal: true

require "open3"

module Shared
  # Rails-owned subprocess boundary for shared-engine and app-specific jobs.
  # Captures each stream separately and kills the whole process group at timeout.
  module Subprocess
    class TimeoutError < StandardError; end

    module_function

    # Filesystem PATH probe: avoid spawning `which` just to check a command.
    # It intentionally accepts command names only, never directories or paths.
    def on_path?(name, path: ENV.fetch("PATH", ""))
      name = name.to_s
      return false if name.empty? || name.include?(File::SEPARATOR)

      path.to_s.split(File::PATH_SEPARATOR).any? do |directory|
        candidate = File.join(directory, name)
        File.file?(candidate) && File.executable?(candidate)
      end
    end

    def capture3(*command, timeout:, env: nil, chdir: nil)
      capture_with(:popen3, command, timeout, env, chdir)
    end

    def capture2e(*command, timeout:, env: nil, chdir: nil)
      capture_with(:popen2e, command, timeout, env, chdir)
    end

    def capture_with(opener, command, timeout, env, chdir)
      seconds = Float(timeout)
      raise ArgumentError, "timeout must be finite and positive" unless seconds.finite? && seconds.positive?
      raise ArgumentError, "command must not be empty" if command.empty?

      popen = env.nil? ? command : [env, *command]
      options = { pgroup: true }
      options[:chdir] = chdir if chdir
      deadline = monotonic + seconds

      Open3.public_send(opener, *popen, **options) do |stdin, *streams, waiter|
        readers = []
        completed = false
        begin
          stdin.close
          readers = start_readers(streams)
          unless wait_for(waiter, deadline)
            raise TimeoutError, "process timed out after #{seconds.round(3)}s: #{command_label(command)}"
          end

          join_readers(readers, deadline, opener, command)
          completed = true
          [*readers.map(&:value), waiter.value]
        ensure
          abandon(waiter, readers) unless completed
          close_streams([stdin, *streams])
        end
      end
    end
    private_class_method :capture_with

    # One thread per stream, so a full stderr pipe cannot stall stdout.
    def start_readers(streams)
      streams.map { |io| Thread.new { io.read }.tap { |thread| thread.report_on_exception = false } }
    end
    private_class_method :start_readers

    # The process has exited; its streams get what is left of the deadline. A
    # descendant still holding a pipe open is a timeout like any other.
    def join_readers(readers, deadline, opener, command)
      readers.each_with_index do |reader, index|
        remaining = deadline - monotonic
        next if remaining.positive? && reader.join(remaining)

        stream = opener == :popen2e ? "output" : %w[stdout stderr][index]
        raise TimeoutError, "process timed out waiting for #{stream}: #{command_label(command)}"
      end
    end
    private_class_method :join_readers

    # Called on any early exit: kill the whole group, then stop the readers.
    def abandon(waiter, readers)
      terminate_group(waiter.pid)
      readers.each do |reader|
        reader.kill if reader.alive?
        begin
          reader.join
        rescue IOError, SystemCallError
          nil
        end
      end
    end
    private_class_method :abandon

    def close_streams(ios)
      ios.each do |io|
        io.close unless io.closed?
      rescue IOError, SystemCallError
        nil
      end
    end
    private_class_method :close_streams

    def wait_for(waiter, deadline)
      remaining = deadline - monotonic
      remaining.positive? && waiter.join(remaining)
    end
    private_class_method :wait_for

    def terminate_group(pid)
      signal_group("TERM", pid)
      sleep 0.2
      signal_group("KILL", pid)
    end
    private_class_method :terminate_group

    def signal_group(signal, pid)
      Process.kill(signal, -pid)
    rescue Errno::ESRCH, Errno::EPERM, Errno::EINVAL
      nil
    end
    private_class_method :signal_group

    def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    private_class_method :monotonic

    def command_label(command)
      File.basename(command.find { |part| !part.is_a?(Hash) }.to_s)
    end
    private_class_method :command_label
  end
end
