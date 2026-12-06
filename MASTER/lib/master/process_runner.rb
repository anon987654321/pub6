# frozen_string_literal: true

require "open3"

module Master
  # Owns process-group lifetime and lossless output collection.
  module ProcessRunner
    GRACE = 2
    DRAIN_NOTE = "runner0: output drain incomplete"

    module_function

    def capture(argv, cwd:, timeout:)
      Open3.popen2e(*argv, chdir: cwd, pgroup: true) do |stdin, out, wait|
        stdin.close
        text = +""
        reader = drain(out, text)
        if wait.join(timeout)
          return [text, wait.value.exitstatus || 1] if reader.join(GRACE)

          signal(wait.pid, "KILL")
          stop_reader(reader)
          return [transcript(text, DRAIN_NOTE), 124]
        end

        note = terminate(wait, timeout)
        drained = reader.join(GRACE)
        stop_reader(reader) unless drained
        [transcript(text, note, (DRAIN_NOTE unless drained)), 124]
      end
    end

    # A timeout reason or a lost tail is reported on its own line, in the
    # transcript's own shape, so the caller never has to guess why output stops.
    def transcript(text, *notes)
      [text, *notes.compact].join("\n")
    end

    def drain(out, text)
      reader = Thread.new do
        loop { text << out.readpartial(16_384) }
      rescue EOFError, IOError
        nil
      end
      reader.report_on_exception = false
      reader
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
