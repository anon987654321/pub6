# frozen_string_literal: true

require "open3"
# Exec is standalone-loadable on purpose -- it is the subprocess primitive, so
# anything that shells out may reach it before a runtime boot -- and both of its
# rescue paths call Swallow. Without this require the swallow raises NameError
# and the timeout path never kills the process group it exists to kill.
require_relative "../ground/swallow"
require_relative "process_spawn"

module Master
  module Io
    # The one sanctioned way to run a subprocess. Mirrors Open3.capture{2,2e,3}
    # (same argument shapes, same return shapes) but every call carries a hard
    # time budget and, on overrun, kills the child's whole process group so a
    # wedged command — or a grandchild it spawned — can never block the pipeline
    # forever (ROBUSTNESS: no unbounded Open3).
    #
    #   out, status      = Master::Io::Exec.capture2e("git", "status", chdir: root)
    #   out, err, status = Master::Io::Exec.capture3(env, "ruby", "-c", file)
    #
    # A leading env Hash and an env: keyword both reach the child environment;
    # the keyword wins per name. chdir:, stdin_data: and the other spawn options
    # pass through unchanged. On timeout the returned status is a non-success Process
    # status (the child signalled), so existing `status.success?` checks fall
    # through to their error path the same way they do for a real failure.
    # Callers that need to distinguish a timeout may set raise_on_timeout: true.
    module Exec
      module_function

      DEFAULT_TIMEOUT = Integer(ENV.fetch("MASTER_EXEC_TIMEOUT", "120"))
      GRACE_S = 0.2

      class TimeoutError < StandardError
        attr_reader :result

        def initialize(message, result: nil)
          @result = result
          super(message)
        end

        def timeout? = true
      end

      def capture3(*cmd, timeout: DEFAULT_TIMEOUT, raise_on_timeout: false, **opts) =
        run_capture(:popen3, cmd, timeout, opts, raise_on_timeout:)

      def capture2e(*cmd, timeout: DEFAULT_TIMEOUT, raise_on_timeout: false, **opts) =
        run_capture(:popen2e, cmd, timeout, opts, raise_on_timeout:)

      def capture2(*cmd, timeout: DEFAULT_TIMEOUT, raise_on_timeout: false, **opts) =
        run_capture(:popen2, cmd, timeout, opts, raise_on_timeout:)

      # The body the three captures share: spawn in its own process group, drain
      # every output stream on a thread, feed stdin on another, wait with a bound
      # and return the reaped streams in popen order followed by the status.
      # on_stdout: receives each chunk of the first output stream as it is read, so a caller can show a
      # reply while the child is still writing it; the whole output is still returned at the end.
      def run_capture(opener, cmd, timeout, opts, raise_on_timeout: false)
        started = nil
        exited = false
        status = nil
        timed_out = false
        stdin_data, binmode, env, spawn_opts = split_opts(opts)
        on_stdout = spawn_opts.delete(:on_stdout)
        on_start = spawn_opts.delete(:on_start)
        on_exit = spawn_opts.delete(:on_exit)
        observer = Fiber[:master_fix_child_observer]
        options = ProcessSpawn.options(spawn_opts.merge(pgroup: true))
        command = command_with_clean_environment(cmd, env)
        Open3.public_send(opener, *command, **options) do |stdin, *streams, wait_thr|
          started = { pid: wait_thr.pid, command: command.drop(1) }
          on_start&.call(started)
          notify_fix_child(observer, :started, started)
          if binmode
            stdin.binmode
            streams.each(&:binmode)
          end
          readers = streams.each_with_index.map { |stream, index| reader_for(stream, (on_stdout if index.zero?)) }
          writer = writer_for(stdin, stdin_data)
          status, timed_out = bounded_wait(wait_thr, timeout, readers)
          writer&.join
          result = [*readers.map { |reader| reap(reader) }, status]
          exited = { pid: wait_thr.pid, status:, timed_out: }
          on_exit&.call(exited)
          notify_fix_child(observer, :exited, exited)
          exited = true
          raise TimeoutError.new("process timed out after #{timeout}s", result:) if timed_out && raise_on_timeout

          result
        end
      ensure
        if started && !exited
          terminal = { pid: started.fetch(:pid), status: nil, timed_out: true }
          on_exit&.call(terminal)
          notify_fix_child(observer, :exited, terminal)
        end
      end
      private_class_method :run_capture

      def notify_fix_child(observer, state, payload)
        observer&.call(state, payload)
      rescue StandardError => error
        Master::Ground::Swallow.log(error, context: "Exec.fix_child_observer")
      end
      private_class_method :notify_fix_child

      def command_with_clean_environment(command, env = nil)
        args = command.dup
        overrides = args.first.is_a?(Hash) ? args.shift : {}
        overrides = overrides.merge(env) if env
        [ProcessSpawn.environment(overrides), *args]
      end
      private_class_method :command_with_clean_environment

      HOMEBREW_BINS = %w[/opt/homebrew/bin /usr/local/bin].freeze

      # Resolve explicit paths or command names on PATH, including PATHEXT on
      # Windows. Preferred directories retain precedence over PATH, and names
      # that already have an extension are never expanded a second time.
      def which(name, path: ENV.fetch("PATH", ""), prefer: [], extensions: ENV["PATHEXT"])
        name = name.to_s
        return if name.empty?

        suffixes = extensions.to_s.split(";").reject(&:empty?)
        names = File.extname(File.basename(name)).empty? ? [name, *suffixes.map { |suffix| "#{name}#{suffix}" }] : [name]
        if name.include?(File::SEPARATOR)
          names.each do |candidate|
            return File.expand_path(candidate) if File.file?(candidate) && File.executable?(candidate)
          end
          return
        end

        [*prefer, *path.to_s.split(File::PATH_SEPARATOR)].uniq.each do |dir|
          names.each do |candidate_name|
            candidate = File.join(dir, candidate_name)
            return candidate if File.file?(candidate) && File.executable?(candidate)
          end
        end
        nil
      end

      def on_path?(name, **) = !name.to_s.include?(File::SEPARATOR) && !which(name, **).nil?

      # User-installed command-line clients commonly live in ~/.local/bin, which
      # may be absent from a non-login script's PATH. Include it in the one
      # sanctioned executable lookup so a provider lane is not skipped silently.
      USER_BINS = [File.expand_path("~/.local/bin")].freeze

      # Resolve configured provider CLIs by full path: PATH, then USER_BINS and HOMEBREW_BINS.
      def cli_binary(name, user_bins: USER_BINS)
        which(name, path: [ENV.fetch("PATH", ""), *user_bins, *HOMEBREW_BINS].join(File::PATH_SEPARATOR))
      end

      # Open3.capture* consume stdin_data and binmode. env is not a spawn option:
      # Process.spawn takes the environment as a leading Hash and raises
      # ArgumentError, "wrong exec option symbol: env", when it rides in the
      # options. Fold env: into the leading hash; chdir and redirects pass through.
      def split_opts(opts)
        opts = opts.dup
        stdin_data = opts.delete(:stdin_data)
        binmode = opts.delete(:binmode)
        env = opts.delete(:env)
        [stdin_data, binmode, env, opts]
      end

      def writer_for(stdin, data)
        return close_stdin(stdin) unless data

        Thread.new do
          feed(stdin, data)
        end.tap { |thread| thread.report_on_exception = false }
      end

      def feed(stdin, data)
        stdin.write(data)
      rescue Errno::EPIPE, IOError => e
        Master::Ground::Swallow.log(e, context: "Exec.feed")
        nil
      ensure
        close_stdin(stdin)
      end

      def close_stdin(stdin)
        stdin.close unless stdin.closed?
      rescue IOError
        nil
      end

      # The children one turn spawned. The CLI puts one in Fiber[:master_children]
      # for each turn, and every thread the turn starts inherits fiber storage, so
      # a user:interrupt kills that turn's processes and no one else's. Without it
      # a cancelled turn's thread sits in popen's ensure waiting for its child,
      # and the prompt waits with it for up to DEFAULT_TIMEOUT.
      # A killed process group is a cancelled operation even if its leader
      # exited successfully just before cancellation and only a pipe-holding
      # descendant remained. Preserve that distinction in the capture result.
      class CancelledStatus
        attr_reader :process_status

        def initialize(process_status)
          @process_status = process_status
        end

        def success? = false
        def cancelled? = true

        # Preserve the leader's actual terminal facts. Cancellation describes
        # the whole owned group; it does not rewrite how the leader exited.
        def method_missing(name, ...)
          return process_status.public_send(name, ...) if process_status.respond_to?(name)

          super
        end

        def respond_to_missing?(name, include_private = false)
          process_status.respond_to?(name, include_private) || super
        end
      end

      class Children
        def initialize
          @pids = []
          @cancelled = {}
          @lock = Mutex.new
        end

        def track(pid)
          @lock.synchronize do
            @pids << pid
            @cancelled.delete(pid)
          end
          yield
        ensure
          @lock.synchronize do
            @pids.delete(pid)
            @cancelled.delete(pid)
          end
        end

        def cancelled?(pid)
          @lock.synchronize { @cancelled.key?(pid) }
        end

        def kill_all
          pids = @lock.synchronize do
            @pids.each { |pid| @cancelled[pid] = true }
            @pids.dup
          end
          pids.each { |pid| Exec.kill_group(pid) }
          pids.size
        end
      end

      # Thread#join(limit) is the bound: Exec runs before Bundler activates the
      # lockfile, and requiring the timeout default gem here pins the stock
      # version and fails Bundler.setup when the lockfile asks for a newer one.
      def bounded_wait(wait_thr, timeout, readers)
        # Track the group for the whole capture, not just while joining its
        # leader. The leader can exit while a grandchild still holds an output
        # pipe open; cancellation must still be able to find and kill that group.
        supervise = lambda do
          # Waiting only for the direct PID then reaping readers without a
          # deadline turns a successful-looking parent exit into an unbounded
          # pipeline hang.
          deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout.to_f

          # Thread#join wakes on the child (or an output reader) completing.
          # Do not poll with sleep here: a CLI that produces a line or exits is
          # the event that advances MASTER, while the deadline remains only the
          # hard safety boundary for a genuinely silent child.
          wait_for_completion(wait_thr:, readers:, deadline:)
          return [wait_thr.value, false] unless wait_thr.alive? || readers.any?(&:alive?)

          stop_child(wait_thr, readers)
          [wait_thr.value, true]
        ensure
          stop_child(wait_thr, readers) if wait_thr.alive? || readers.any?(&:alive?)
        end

        children = Fiber[:master_children]
        return supervise.call unless children

        children.track(wait_thr.pid) do
          status, timed_out = supervise.call
          status = CancelledStatus.new(status) if children.cancelled?(wait_thr.pid) && !timed_out
          [status, timed_out]
        end
      end

      def wait_for_completion(wait_thr:, readers:, deadline:)
        wait_thread(wait_thr, deadline) if wait_thr.alive?
        readers.each do |reader|
          break if remaining_time(deadline) <= 0

          reader.join(remaining_time(deadline)) if reader.alive?
        end
      end
      private_class_method :wait_for_completion

      def wait_thread(thread, deadline)
        remaining = remaining_time(deadline)
        thread.join(remaining) if remaining.positive?
      end
      private_class_method :wait_thread

      def remaining_time(deadline)
        [deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0.0].max
      end
      private_class_method :remaining_time

      # An outer deadline (Timeout.timeout around a model call, a file's repair budget) interrupts the
      # wait from outside, and popen's ensure then joins the child with no bound: a /fix pass sat 711s
      # on a provider call whose 240s budget had already fired. The child goes with the wait.
      def stop_child(wait_thr, readers)
        kill_group(wait_thr.pid)
        readers.each(&:kill)
      end

      def kill_group(pid)
        # Every sanctioned spawn starts a new process group. Use the child's PID
        # as that group ID: once the parent exits, getpgid(pid) raises ESRCH even
        # while a grandchild is alive and holding the output pipes open.
        Process.kill("TERM", -pid)
        sleep GRACE_S
        Process.kill("KILL", -pid)
      rescue Errno::ESRCH
        nil
      rescue Errno::EPERM => e
        Master::Ground::Swallow.log(e, context: "Exec.kill_group")
        nil
      end

      # A cancelled turn closes the pipes under a reader mid-read. reap reads
      # the IOError as empty output, so it must not also print a backtrace over
      # the operator's prompt.
      # Preserve already-read diagnostics when a deadline terminates the reader.
      # Thread#value alone loses the block's partial String when Thread#kill wins.
      class OutputReader
        def initialize(io, on_chunk = nil)
          @io = io
          @on_chunk = on_chunk
          @output = String.new(encoding: io.external_encoding || Encoding::BINARY)
          @lock = Mutex.new
          @thread = Thread.new { read }
          @thread.report_on_exception = false
        end

        def kill = @thread.kill
        def alive? = @thread.alive?
        def join(timeout = nil) = @thread.join(timeout)

        def value
          begin
            @thread.value
          rescue StandardError
            nil
          end
          @lock.synchronize { @output.dup }
        end

        private

        def read
          loop do
            chunk = @io.readpartial(16_384)
            @lock.synchronize { @output << chunk }
            notify(chunk)
          end
        rescue EOFError, IOError
          nil
        end

        # A listener that raises must not stop the read: the whole output is still owed to the caller.
        def notify(chunk)
          @on_chunk&.call(chunk)
        rescue StandardError => e
          Master::Ground::Swallow.log(e, context: "Exec.on_stdout")
        end
      end

      def reader_for(io, on_chunk = nil)
        OutputReader.new(io, on_chunk)
      end

      def reap(reader)
        reader.value.to_s
      rescue StandardError
        ""
      end
    end
  end
end
