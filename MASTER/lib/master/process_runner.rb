# frozen_string_literal: true

require "open3"
require "base64"
require "json"
require "rbconfig"

module Master
  # Owns process-group lifetime and lossless output collection.
  module ProcessRunner
    GRACE = 2
    # A command the model wrote never needs a credential, so the child
    # environment drops secret-shaped names before the shell sees them.
    SECRET_ENV = /(?:^|_)(?:API_?KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIALS?|PRIVATE_KEY)(?:_|$)/i

    module_function

    def child_environment
      ENV.to_h.reject { |name, _| name.match?(SECRET_ENV) }
    end

    # A caller may hand its own environment first, the way Process.spawn
    # accepts one; it is merged into the scrubbed copy, never inherited raw.
    def spawn_parts(argv)
      return [child_environment, argv] unless argv.first.is_a?(Hash)

      [child_environment.merge(argv.first.transform_keys(&:to_s)), argv.drop(1)]
    end

    def capture(argv, cwd:, timeout:, &on_output)
      env, command = spawn_parts(argv)
      Open3.popen2e(env, *command, chdir: cwd, pgroup: true, unsetenv_others: true) do |stdin, out, wait|
        stdin.close
        out.binmode
        text = +"".b
        deadline = clock + timeout
        drained = collect(out, text, wait, deadline, &on_output)
        if drained && wait.join([deadline - clock, 0].max)
          return [output_text(text), exit_code(wait.value)]
        end

        if !wait.alive?
          signal(wait.pid, "KILL")
          return ["#{output_text(text)}\noutput drain incomplete", 124]
        end

        note = terminate(wait, timeout)
        note += "; output drain incomplete" unless drained || collect(out, text, wait, clock + GRACE, &on_output)
        ["#{output_text(text)}\n#{note}", 124]
      ensure
        # Open3 waits for its child on unwind; kill the group before that wait.
        signal(wait.pid, "KILL") if $!
      end
    end

    # Deliver output on the calling thread so a durable sink cannot be killed
    # midway through recording a chunk by reader-thread cleanup.
    def collect(out, text, wait, deadline)
      exit_deadline = nil
      loop do
        exit_deadline ||= clock + GRACE unless wait.alive?
        remaining = (exit_deadline || deadline) - clock
        return false unless remaining.positive?

        chunk = out.read_nonblock(16_384, exception: false)
        case chunk
        when nil then return true
        when :wait_readable then IO.select([out], nil, nil, [remaining, 0.1].min)
        else
          text << chunk
          yield chunk if block_given?
        end
      end
    end

    # A separate group leader holds the checkout lease until cleanup. The
    # private pipe closes on parent death; no PID from a journal is signalled.
    def guarded_capture(argv, cwd:, timeout:, lease:)
      parent_read, parent_write = IO.pipe
      output_read, output_write = IO.pipe
      status_read, status_write = IO.pipe
      pid = Process.spawn(child_environment, RbConfig.ruby, __FILE__, JSON.generate(argv), timeout.to_s,
                          chdir: cwd, pgroup: true, in: parent_read, out: output_write,
                          err: output_write, 3 => status_write, 4 => lease, close_others: true,
                          unsetenv_others: true)
      [parent_read, output_write, status_write].each(&:close)
      text = +"".b
      status = +""
      drained = pump_guard(output_read, status_read, text, status, timeout) { |chunk| yield chunk if block_given? }
      complete = drained && status.match?(/\A\d+\n\z/)
      parent_write.close
      Process.waitpid(pid)
      pid = nil
      # Preserve bytes emitted during cancellation, without waiting on a
      # descendant that deliberately escaped the owned process group.
      drain_guard(output_read, text) { |chunk| yield chunk if block_given? }
      return [output_text(text), Integer(status)] if complete

      ["#{output_text(text)}\ncommand deadline or output drain incomplete", 124]
    ensure
      parent_write&.close unless parent_write&.closed?
      reap_guardian(pid)
      [parent_read, output_read, output_write, status_read, status_write].compact.each { |io| io.close unless io.closed? }
    end

    def reap_guardian(pid)
      Process.waitpid(pid) if pid
    rescue Errno::ECHILD
      # The interrupt may arrive just after waitpid reaped the guardian.
      nil
    end

    def pump_guard(output_read, status_read, text, status, timeout)
      deadline = clock + timeout
      readers = [output_read, status_read]
      drain_deadline = nil
      while readers.any? && clock < deadline
        ready = IO.select(readers, nil, nil, [deadline - clock, 0].max)
        break unless ready

        ready.first.each do |io|
          chunk = io.read_nonblock(16_384, exception: false)
          next if chunk == :wait_readable
          if chunk.nil?
            readers.delete(io)
          elsif io == output_read
            text << chunk
            yield chunk
          else
            status << chunk
          end
        end
        # A completed leader can leave descendants holding its output open.
        if status.end_with?("\n") && readers.include?(output_read)
          drain_deadline ||= clock + GRACE
          deadline = [deadline, drain_deadline].min
        end
      end
      readers.empty?
    end

    def drain_guard(output_read, text)
      deadline = clock + GRACE
      until output_read.closed? || clock >= deadline
        chunk = output_read.read_nonblock(16_384, exception: false)
        break if chunk.nil? || chunk == :wait_readable

        text << chunk
        yield chunk
      end
    end

    # Executed in a fresh Ruby process, never forked from a threaded runtime.
    def guard_command(argv, timeout)
      raise ArgumentError, "guardian must own its process group" unless Process.getpgrp == Process.pid

      raise ArgumentError, "invalid guardian timeout" unless timeout.finite? && timeout.positive?

      supervise_group(argv, timeout)
    end

    def supervise_group(argv, timeout)
      status = IO.for_fd(3)
      lease = IO.for_fd(4)
      lease.close_on_exec = true
      status.close_on_exec = true
      Signal.trap("TERM") {}
      begin
        env, command = spawn_parts(argv)
        child = Process.spawn(env, *command, in: File::NULL, close_others: true, unsetenv_others: true)
      rescue SystemCallError => error
        warn "spawn failed: #{error.class}: #{error.message}"
        status.puts(error.is_a?(Errno::ENOENT) ? 127 : 126)
        status.close
        return
      end
      STDOUT.reopen(File::NULL, "w")
      STDERR.reopen(File::NULL, "w")
      terminate_child(child) unless supervise_loop(child, status, clock + timeout)
    ensure
      # The guardian is itself the group leader and remains alive until this
      # signal; the group identity cannot have been recycled.
      signal(Process.pid, "KILL")
    end

    def supervise_loop(child, status, deadline)
      completed = false
      loop do
        completed ||= reap_child(child, status)
        break if clock >= deadline
        break if IO.select([STDIN], nil, nil, [deadline - clock, 0.1].min) &&
                 STDIN.read_nonblock(1, exception: false).nil?
      end
      completed
    end

    def reap_child(child, status)
      result = Process.waitpid2(child, Process::WNOHANG)
      return false unless result

      status.puts(exit_code(result.last))
      status.close
      true
    end

    def terminate_child(child)
      signal(Process.pid, "TERM")
      deadline = clock + GRACE
      until clock >= deadline
        return if Process.waitpid(child, Process::WNOHANG)

        sleep 0.05
      end
      Process.kill("KILL", child)
      Process.waitpid(child)
    end

    def exit_code(status) = status.exitstatus || (128 + status.termsig)

    def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    # Encode the original bytes rather than silently replacing invalid sequences.
    def output_text(bytes)
      text = bytes.dup.force_encoding(Encoding::UTF_8)
      return text if text.valid_encoding?

      "non-UTF-8 process output (#{bytes.bytesize} bytes; base64):\n#{Base64.strict_encode64(bytes)}"
    end

    def terminate(wait, timeout)
      signal(wait.pid, "TERM")
      if wait.join(GRACE)
        signal(wait.pid, "KILL") # The leader may have exited before its descendants.
        return "timed out after #{timeout}s; process group terminated"
      end

      signal(wait.pid, "KILL")
      wait.join
      "timed out after #{timeout}s; process group killed after ignoring TERM"
    end

    # Every caller signals a group it spawned. Darwin answers EPERM, not
    # ESRCH, once only its unreaped leader remains: nothing is left to stop.
    def signal(pid, name)
      Process.kill(name, -pid)
    rescue Errno::ESRCH, Errno::EPERM
      false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Master::ProcessRunner.guard_command(JSON.parse(ARGV.fetch(0)), Float(ARGV.fetch(1)))
end
