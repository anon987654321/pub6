# frozen_string_literal: true

require "open3"
require "base64"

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
