# frozen_string_literal: true

require "open3"
require "base64"

module Master
  # Owns process-group lifetime and lossless output collection.
  module ProcessRunner
    GRACE = 2

    module_function

    def capture(argv, cwd:, timeout:)
      Open3.popen2e(*argv, chdir: cwd, pgroup: true) do |stdin, out, wait|
        stdin.close
        out.binmode
        text = +"".b
        reader = drain(out, text)
        return completed(wait, reader, text) if wait.join(timeout)

        note = terminate(wait, timeout)
        unless reader.join(GRACE)
          stop_reader(reader)
          note += "; output drain incomplete"
        end
        ["#{output_text(text)}\n#{note}", 124]
      ensure
        # Open3 waits for its child on unwind; kill the group before that wait.
        if $!
          signal(wait.pid, "KILL")
          stop_reader(reader) if reader&.alive?
        end
      end
    end

    def completed(wait, reader, text)
      return [output_text(text), wait.value.exitstatus || 1] if reader.join(GRACE)

      signal(wait.pid, "KILL")
      stop_reader(reader)
      ["#{output_text(text)}\noutput drain incomplete", 124]
    end

    def drain(out, text)
      reader = Thread.new do
        loop { text << out.readpartial(16_384) }
      rescue EOFError
        nil
      end
      reader.report_on_exception = false
      reader
    end

    # Encode the original bytes rather than silently replacing invalid sequences.
    def output_text(bytes)
      text = bytes.dup.force_encoding(Encoding::UTF_8)
      return text if text.valid_encoding?

      "non-UTF-8 process output (#{bytes.bytesize} bytes; base64):\n#{Base64.strict_encode64(bytes)}"
    end

    def stop_reader(reader)
      reader.kill
      reader.join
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
