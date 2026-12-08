# frozen_string_literal: true

require "open3"
require "base64"
require "json"
require "rbconfig"

module Master
  # Owns process-group lifetime and lossless output collection.
  module ProcessRunner
    GRACE = 2

    module_function

    def capture(argv, cwd:, timeout:, &on_output)
      Open3.popen2e(*argv, chdir: cwd, pgroup: true) do |stdin, out, wait|
        stdin.close
        out.binmode
        text = +"".b
        deadline = clock + timeout
        drained = collect(out, text, wait, deadline, &on_output)
        if drained && wait.join([deadline - clock, 0].max)
          return [output_text(text), wait.value.exitstatus || 1]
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
    def guarded_capture(argv, cwd:, timeout:, lease:, &on_output)
      parent_read, parent_write = IO.pipe
      output_read, output_write = IO.pipe
      status_read, status_write = IO.pipe
      pid = spawn_guardian(argv, cwd, timeout, lease, parent_read, output_write, status_write)
      parent_read.close
      output_write.close
      status_write.close
      text = +"".b
      status = +""
      readers = [output_read, status_read]
      read_guardian_output(readers, output_read, text, status, clock + timeout, &on_output)
      complete = readers.empty? && status.match?(/\A\d+\n\z/)
      parent_write.close
      Process.waitpid(pid)
      pid = nil
      drain_guardian_output(output_read, text, &on_output)
      return [output_text(text), Integer(status)] if complete

      ["#{output_text(text)}\ncommand deadline or output drain incomplete", 124]
    ensure
      parent_write&.close unless parent_write&.closed?
      begin
        Process.waitpid(pid) if pid
      rescue Errno::ECHILD
        # The interrupt may arrive just after waitpid reaped the guardian.
      end
      [parent_read, output_read, output_write, status_read, status_write].compact.each { |io| io.close unless io.closed? }
    end

    def spawn_guardian(argv, cwd, timeout, lease, parent_read, output_write, status_write)
      Process.spawn(RbConfig.ruby, __FILE__, JSON.generate(argv), timeout.to_s,
                    chdir: cwd, pgroup: true, in: parent_read, out: output_write,
                    err: output_write, 3 => status_write, 4 => lease, close_others: true)
    end

    # Route guardian output and status until EOF or deadline, yielding output
    # chunks. A completed leader can leave descendants holding its output
    # open; shrink the deadline once the status line is complete.
    def read_guardian_output(readers, output_read, text, status, deadline, &on_output)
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
            on_output&.call(chunk)
          else
            status << chunk
          end
        end
        deadline = [deadline, clock + GRACE].min if status.end_with?("\n") && readers.include?(output_read)
      end
      deadline
    end

    # Preserve bytes emitted during cancellation, without waiting on a
    # descendant that deliberately escaped the owned process group.
    def drain_guardian_output(output_read, text, &on_output)
      drain_deadline = clock + GRACE
      until output_read.closed? || clock >= drain_deadline
        chunk = output_read.read_nonblock(16_384, exception: false)
        break if chunk.nil? || chunk == :wait_readable

        text << chunk
        on_output&.call(chunk)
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
      child = Process.spawn(*argv, in: File::NULL, close_others: true)
      STDOUT.reopen(File::NULL, "w")
      STDERR.reopen(File::NULL, "w")
      completed = supervise_until(status, child, clock + timeout)
      terminate_group(child) unless completed
    ensure
      # The guardian is itself the group leader and remains alive until this
      # signal; the group identity cannot have been recycled.
      signal(Process.pid, "KILL")
    end

    # Poll the child without blocking and end once the parent pipe closes
    # (parent death) or the deadline passes; keep waiting for that EOF even
    # after the child is reaped so buffered status can still arrive.
    def supervise_until(status, child, deadline)
      completed = false
      loop do
        completed = report_child_status(status, child) unless completed
        break if clock >= deadline
        break if IO.select([STDIN], nil, nil, [deadline - clock, 0.1].min) &&
                 STDIN.read_nonblock(1, exception: false).nil?
      end
      completed
    end

    # Record the child exit status on the guardian status pipe as soon as
    # the child can be reaped without blocking.
    def report_child_status(status, child)
      result = Process.waitpid2(child, Process::WNOHANG)
      return false unless result

      status.puts(result.last.exitstatus || 1)
      status.close
      true
    end

    # TERM the group, wait out the grace window, then KILL and reap.
    def terminate_group(child)
      signal(Process.pid, "TERM")
      grace_end = clock + GRACE
      reaped = false
      until reaped || clock >= grace_end
        reaped = !Process.waitpid(child, Process::WNOHANG).nil?
        sleep 0.05 unless reaped
      end
      return if reaped

      Process.kill("KILL", child)
      Process.waitpid(child)
    end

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

    def signal(pid, name)
      Process.kill(name, -pid)
    rescue Errno::ESRCH
      false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Master::ProcessRunner.guard_command(JSON.parse(ARGV.fetch(0)), Float(ARGV.fetch(1)))
end
