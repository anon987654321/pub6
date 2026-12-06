# frozen_string_literal: true

require "open3"

module Master
  # Owns process-group lifetime and lossless output collection.
  module ProcessRunner
    GRACE = 2

    module_function

    def capture(argv, cwd:, timeout:)
      Open3.popen2e(*argv, chdir: cwd, pgroup: true) do |stdin, out, wait|
        stdin.close
        text = +"".b
        reader = drain(out, text)
        if wait.join(timeout)
          return [decoded(text), wait.value.exitstatus || 1] if reader.join(GRACE)

          signal(wait.pid, "KILL")
          stop_reader(reader)
          return ["#{decoded(text)}\noutput drain incomplete", 124]
        end

        note = terminate(wait, timeout)
        unless reader.join(GRACE)
          stop_reader(reader)
          note += "; output drain incomplete"
        end
        ["#{decoded(text)}\n#{note}", 124]
      end
    end

    def drain(out, text)
      reader = Thread.new do
        loop { text << out.readpartial(16_384).b }
      rescue EOFError
        nil
      end
      reader.report_on_exception = false
      reader
    end

    def decoded(bytes)
      bytes.force_encoding(Encoding::UTF_8).scrub
    end

    def stop_reader(reader)
      reader.kill
      reader.join
    end

    def terminate(wait, timeout)
      signal(wait.pid, "TERM")
      return "timed out after #{timeout}s; process group terminated" if wait.join(GRACE)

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
