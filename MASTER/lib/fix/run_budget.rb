# frozen_string_literal: true

require "json"
require "socket"
require_relative "../io/atomic_write"
require_relative "../io/exec"
require_relative "../boot/paths"
require_relative "run_pulse"
require_relative "autofix_guard"
require_relative "run_ledger"
require_relative "refusals"
require_relative "tool_breaker"
require_relative "resource_budget"
require_relative "mission"
require_relative "../review/pass_clock"

module Master
  module Fix
    # What one /fix run has spent: dollars, tokens, wall time per dmesg unit and an ETA. It
    # prints a RunPulse line every HEARTBEAT_SECONDS and stops the run past either limit.
    # ResourceBudget measures the host; this measures the run.
    class RunBudget
      DEFAULT_MAX_COST = 30.0
      DEFAULT_MAX_MINUTES = 480.0
      HEARTBEAT_SECONDS = 60
      MACHINE_BEAT_SECONDS = Mission::LEASE_RENEW_SECONDS
      GUARD_CHECK_SECONDS = 300
      RESOURCE_CHECK_SECONDS = 15
      WARN_SHARE = 0.7
      UNIT = "budget0"
      DEFAULT_LAW_SHARE = 1.0
      DEFAULT_RUN_TOKENS = 10_000_000
      COSTS = File.join(".master", "costs.jsonl")
      # A stalled run is asked to stop and prove what it did; killed only if it has not wound
      # down after this many seconds (MASTER_FIX_STOP_GRACE_S; 0 kills at once).
      STOP_GRACE_SECONDS = 300
      # How long an abort waits on the committer to roll back the open pass before its TERM.
      ROLLBACK_WAIT_SECONDS = 30

      WATCHING_LOCK = Mutex.new
      RUN_LOCK = Mutex.new

      class << self
        def current = RUN_LOCK.synchronize { @current }

        # Every run whose watchdog is beating, current or not. A run replaced or
        # dropped without stop! is still here, so whoever must end them all can.
        def watching = WATCHING_LOCK.synchronize { (@watching ||= []).dup }

        def watch!(run) = WATCHING_LOCK.synchronize { (@watching ||= []) << run }

        def unwatch!(run) = WATCHING_LOCK.synchronize { (@watching ||= []).delete(run) }

        def begin_run(root:, max_passes:, bus: nil, target: nil)
          # Nesting belongs to the caller's fiber, never to the process-wide run.
          # A watcher or second interactive caller must not inherit another run.
          if Thread.current[:master_fix_shared_depth].to_i.positive?
            run = @current
            return run if run && Thread.current[:master_fix_shared_run].equal?(run)

            raise "RunBudget shared scope lost its owned run"
          end

          current, owner, starting = RUN_LOCK.synchronize { [@current, @run_owner, @starting] }
          if starting || (current && owner && !owner.equal?(Fiber.current))
            raise "RunBudget is already active in another fiber"
          end

          finish_run if current
          @current&.stop!

          RUN_LOCK.synchronize do
            if @starting || (@current && @run_owner && !@run_owner.equal?(Fiber.current))
              raise "RunBudget is already active in another fiber"
            end
            @current = nil
            @starting = true
            @run_owner = Fiber.current
          end

          run = nil
          begin
            ToolBreaker.reset!
            RunLedger.begin_run!
            Refusals.begin_run!
            Master::Review::PassClock.cap_calls!(call_cap_s)
            run = new(root:, max_passes:).start!
            run.announce(target:, bus:)
            RUN_LOCK.synchronize do
              @current = run
              @starting = false
            end
            run
          rescue StandardError
            run&.stop!
            RUN_LOCK.synchronize do
              if @run_owner.equal?(Fiber.current)
                @current = nil if @starting
                @starting = false
                @run_owner = nil if @current.nil?
              end
            end
            raise
          end
        end

        # Every model call of a run ends inside a file's repair budget, and that budget inside the
        # stall window: a call that outlived both ended a whole tree while the pass waited on it.
        def call_cap_s = [RunLedger.file_budget_s, RunPulse::FINISH_WINDOW_SECONDS * 4 / 5].min

        def with_shared_run(root:, max_passes:, bus: nil, target: nil)
          depth = Thread.current[:master_fix_shared_depth].to_i
          outer = depth.zero?
          started = false

          if outer
            run = begin_run(root:, max_passes:, bus:, target:)
            Thread.current[:master_fix_shared_run] = run
            started = true
          else
            run = Thread.current[:master_fix_shared_run]
            raise "RunBudget nested scope does not own the active run" unless run && @current.equal?(run)
          end

          Thread.current[:master_fix_shared_depth] = depth + 1
          # A startup disk/protected-path abort is already a terminal safety
          # decision. Do not run trace, research, checks, or model work afterwards.
          if run&.stopping
            Master::Result.err(run.stopping, category: run.stop_category)
          else
            yield
          end
        ensure
          if outer
            if started
              Thread.current[:master_fix_shared_depth] = 0
              begin
                finish_run(reason: "command scope ended")
              ensure
                Thread.current[:master_fix_shared_run] = nil
                Thread.current[:master_fix_shared_depth] = 0
              end
            end
          else
            Thread.current[:master_fix_shared_depth] = depth
          end
        end

        def pass_end(pass)
          @current&.pass_end(pass)
        end

        # Why the run is winding down after a stall, or nil.
        def stopping = @current&.stopping

        # A Result.err naming the exhausted limit, or nil while the run may go on.
        def pass_boundary(pass)
          reason = @current&.stopping || @current&.boundary(pass)
          reason && Master::Result.err(reason, category: @current&.stopping ? @current.stop_category : :timeout)
        end

        def finish_run(reason: "completed")
          return @current if Thread.current[:master_fix_shared_depth].to_i.positive?

          run, owner, starting = RUN_LOCK.synchronize { [@current, @run_owner, @starting] }
          return run if starting && owner && !owner.equal?(Fiber.current)
          return run if run && owner && !owner.equal?(Fiber.current)

          begin
            run&.finish!(reason)
          ensure
            # Reporting is part of finalization and can itself fail (for
            # example, a full log filesystem). Never leave a dead budget current.
            RUN_LOCK.synchronize do
              if @current.equal?(run) && !@starting
                @current = nil
                @run_owner = nil
              elsif @current.nil? && !@starting
                @run_owner = nil
              end
            end
            Master::Review::PassClock.cap_calls!(nil) unless @current
          end
        end

        def note_output(unit, text)
          @current&.note_output(unit, text)
        end

        def run_spend = @current&.spend || [0.0, 0]

        # Monotonic elapsed time for the one active run, including preflight. The pass deadline
        # takes off what elapsed after its journal opened (FixLoop#repair_seconds_left).
        def elapsed_seconds = @current&.elapsed_seconds || 0.0

        # Wall-clock seconds the active run may still spend, or nil without one.
        def seconds_left = @current&.seconds_left

        def note_law_cost(law_id, usd, tokens = 0) = @current&.note_law_cost(law_id, usd, tokens)

        def law_limit_exceeded?(law_id) = @current&.law_limit_exceeded?(law_id) || false

        # The committer whose pass transaction an abort rolls back before its TERM. One fix loop, one
        # committer; a committer with no open transaction makes the rollback a no-op.
        def pass_owner = @pass_owner

        def hold_pass(committer)
          @pass_owner = committer
          nil
        end
      end

      def initialize(root:, max_passes:, env: ENV, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) },
                     wall: -> { Time.now }, out: nil, say: nil, beat_seconds: HEARTBEAT_SECONDS, poll_seconds: 1,
                     limits: nil, killer: nil, resource_budget: nil)
        @root = root
        @mission_namespace = Mission.current_namespace
        @costs = File.join(MasterPaths.fix_state(root:), File.basename(COSTS))
        @max_passes = max_passes.to_i
        @max_cost = limit(env["MASTER_FIX_MAX_COST"], DEFAULT_MAX_COST)
        @max_minutes = limit(env["MASTER_FIX_MAX_MINUTES"], DEFAULT_MAX_MINUTES)
        @clock = clock
        @wall = wall
        @out = out || ->(line) { Master::Trace::Dmesg.status(UNIT, line) }
        @say = say || ->(text) { Master::Trace::Dmesg.emit(text) }
        @beat_every = beat_seconds
        @pulse = RunPulse.new(max_passes:, clock:, commits: method(:commit_count))
        @resource_budget = resource_budget || ResourceBudget.new(root:)
        @poll = poll_seconds
        @lock = Mutex.new
        @stages = Hash.new(0.0)
        @boundaries = {}
        @warned = false
        @fix_budget = limits || fix_budget_limits
        @killer = killer || ->(_reason) { Process.kill("TERM", Process.pid) }
        @stop_grace = Integer(env.fetch("MASTER_FIX_STOP_GRACE_S", STOP_GRACE_SECONDS.to_s), exception: false) || 0
        @exit_reason = nil
        @law_spend = Hash.new { |hash, law| hash[law] = [0.0, 0] }
        @laws_over = {}
        @offset = 0
        @ledger = [0.0, 0]
      end

      def start!
        @started = @clock.call
        @started_wall = @wall.call.to_i
        @last_output = @started
        @last_beat = @started
        @last_machine_beat = @started
        @last_guard_check = @started
        # Check the disk before the first model call or stream event can fill the journal:
        # resource pressure cannot wait for the 30-second cadence below the hard floor.
        @last_resource_check = @started - RESOURCE_CHECK_SECONDS
        @last_unit = nil
        @last_text = nil
        @pass = 0
        guard_check(@started)
        return self if @exit_reason

        @last_resource_check = @started
        @watchdog = Thread.new { watch } if @poll.positive?
        self.class.watch!(self) if @watchdog
        self
      end

      def elapsed_seconds
        return 0.0 unless @started

        [@clock.call - @started, 0.0].max
      end

      def seconds_left = @started ? (@max_minutes * 60) - elapsed_seconds : nil

      def stop!
        watchdog = @watchdog
        @watchdog = nil
        self.class.unwatch!(self)
        # A stall or disk abort can be discovered by the watchdog itself. Killing
        # Thread.current here would interrupt finish!/killer before its final report.
        watchdog.kill if watchdog&.alive? && watchdog != Thread.current
      end

      # The run's last word: why it ended, what it did, what the autofix stage
      # and the model phase refused, and whether anything protected changed.
      def finish!(reason)
        stop!
        return if @finished_said

        @finished_said = true
        close_live_status
        reason = @exit_reason || reason
        counts = @pulse.counts
        elapsed = @started ? (@clock.call - @started).round : 0
        @say.call("fix0: run ended reason=#{reason} elapsed=#{elapsed}s fixed=#{counts[:fixed]} failed=#{counts[:failed]} rejected=#{counts[:rejected]} attempts=#{counts[:attempts]}")
        (AutofixGuard.summary_lines + RunLedger.summary_lines).each { |text| @say.call(text) }
        @say.call(self_check_line)
      end

      # Time between two lines belongs to the unit that spoke first.
      def note_output(unit, text)
        return if unit.to_s == UNIT || @started.nil?

        now = @clock.call
        @lock.synchronize do
          @stages[@last_unit] += now - @last_output if @last_unit
          @last_output = now
          @last_unit = unit.to_s
          @last_text = text.to_s[0, 60]
        end
        @pulse.unit = unit
      end

      # Reads only the ledger lines written since the last call: the per-law
      # check asks after every violation, and the file grows with the run.
      def spend
        return @ledger unless File.file?(@costs)

        File.open(@costs) do |io|
          io.seek(@offset)
          while (line = io.gets)
            break unless line.end_with?("\n")

            @offset = io.pos
            row = parse(line)
            next unless row && row["ts"].to_i >= @started_wall

            @ledger = [@ledger.first + row["amount"].to_f, @ledger.last + row["tokens"].to_i]
          end
        end
        @ledger
      rescue SystemCallError
        @ledger
      end

      def note_law_cost(law_id, usd, tokens = 0)
        @lock.synchronize do
          sum = @law_spend[law_id.to_s]
          @law_spend[law_id.to_s] = [sum.first + usd.to_f, sum.last + tokens.to_i]
        end
      end

      # A law may spend its share of the run's dollars or token budget: subscription
      # lanes bill $0.00 and still burn tokens, so dollars alone would never trip.
      def law_limit_exceeded?(law_id)
        usd, tokens = @lock.synchronize { @law_spend[law_id.to_s] }
        share = law_share(law_id)
        (usd > @max_cost * share || tokens > run_tokens * share).tap { |over| announce_law_over(law_id, usd, tokens, share) if over }
      end

      # Prints the budget line; returns the reason to stop, or nil.
      def boundary(pass)
        cost, tokens = spend
        minutes = (@clock.call - @started) / 60.0
        @boundaries[pass] = @clock.call
        @pass = pass
        @out.call(line(cost, tokens, minutes, pass))
        reason = exhausted(cost, minutes)
        warn_near(cost, minutes) unless reason
        @out.call(reason) if reason
        reason
      end

      # The dmesg banner, then the pulse listening to the bus.
      def announce(target:, bus:)
        # A startup disk preflight may already have ended the run. Do not
        # attach event listeners or emit a fresh-run banner after that verdict.
        return self if @exit_reason

        if @max_passes.positive?
          @status_lock = Mutex.new
          @status_path = File.join(File.dirname(@costs), "fix-live-#{Process.pid}.json")
          phase!("startup", target:)
        end
        limits = "budget #{show(@max_cost, "$")} / #{show(@max_minutes, "", "m")}"
        RunPulse::Banner.lines(root: @root, target: target || @root, max_passes: @max_passes, limits:).each { |text| @say.call(text) }
        @pulse.attach(bus) if bus
        @guard_scope = guard_scope(target)
        @protected_baseline = AutofixGuard.protected_changes(@root)
      end

      # Command-level pulse exists before the kernel can create its run journal.
      def phase!(name, target: nil, run_id: nil)
        return unless @status_lock

        @status_lock.synchronize do
          @status_phase = name.to_s
          @status_run_id = nil if target && @status_target != target.to_s
          @status_target = target.to_s if target
          @status_run_id = run_id if run_id
          @status_phase_started = @clock.call
          write_live_status
        end
      end

      def child_started!(pid)
        @status_lock&.synchronize do
          @status_child_pid = pid
          write_live_status
        end
      end

      def child_finished!(pid)
        @status_lock&.synchronize do
          next unless @status_child_pid == pid

          @status_child_pid = nil
          write_live_status
        end
      end

      def refresh_live_status
        @status_lock&.synchronize { write_live_status }
      end

      def write_live_status
        return unless @status_path

        now = @clock.call
        row = { pid: Process.pid, host: Socket.gethostname, target: @status_target,
                phase: @status_phase, child_pid: @status_child_pid, run_id: @status_run_id,
                started_at: @started_wall, updated_at: @wall.call.to_f,
                phase_elapsed_s: (now - @status_phase_started).round,
                elapsed_s: elapsed_seconds.round, last_output_age_s: (now - @last_output).round,
                checkpoints: RunLedger.checkpoint_metrics(clock: now) }
        Master::Io::AtomicWrite.write_atomic(@status_path, JSON.generate(row), mode: 0o600)
      rescue StandardError => error
        Master::Ground::Swallow.log(error, context: "Fix::RunBudget.live_status")
      end

      def close_live_status
        @status_lock&.synchronize do
          File.unlink(@status_path) if @status_path && File.file?(@status_path)
          @status_path = nil
        end
      rescue SystemCallError => error
        Master::Ground::Swallow.log(error, context: "Fix::RunBudget.close_live_status")
      end

      # The tree a run can write, as a repository-relative prefix ("RAILS/"), or nil for the whole
      # repository: another writer's STUDIO edit stopped a RAILS run, which cannot touch STUDIO.
      def guard_scope(target)
        relative = File.expand_path(target.to_s, @root).delete_prefix("#{File.expand_path(Master::REPO_ROOT)}/")
        tree = relative.split("/").first

        tree && MasterPaths::TREES.include?(tree) ? "#{tree}/" : nil
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "RunBudget.guard_scope")
        nil
      end

      def pass_end(pass)
        fused = ToolBreaker.fused_count
        lines = @pulse.pass_summary(pass, tokens: spend.last)
        lines.concat(AutofixGuard.summary_lines)
        lines.concat(RunLedger.summary_lines)
        lines << Refusals.pass_summary_line
        lines << "fix0: pass #{pass} #{fused} tuples fused" if fused.positive?

        laws_over = @lock.synchronize { @laws_over.size }
        lines << "fix0: pass #{pass} #{laws_over} laws over budget" if laws_over.positive?
        lines.each { |text| @say.call(text) }
      end

      # The watchdog calls this; a test drives it without a thread. One line per
      # HEARTBEAT_SECONDS, so a run is never quiet for longer than that.
      def beat
        now = @clock.call
        return if now - @last_beat < @beat_every

        @last_beat = now
        message = @pulse.line(elapsed: now - @started, tokens: spend.last, eta: eta_part)
        fused = ToolBreaker.fused_count
        message = "#{message} #{fused} tuples fused" if fused.positive?
        @say.call(message)
        watch_for_stall
        message
      end

      # A pass with no fix attempted past MASTER_FIX_STALL_S says so on every
      # heartbeat, and an advisory phase is cut short rather than waited out.
      def watch_for_stall
        stalled = @pulse.stall(@clock.call)
        return unless stalled

        @say.call(stalled[:line])
        Master::Review::PassClock.cancel!("stalled") if stalled[:skippable]
        return unless stalled[:abort]

        reason = stalled[:line].sub(/\Afix0: STALLED /, "stalled, ")
        # A non-advisory no-progress stall is a safety stop: the run stops first so its proof
        # still says what it did, and a run that will not wind down is killed after the grace.
        stop_gracefully!(reason)
      end

      # Every abort reason, including startup disk/protected-path failures, must reach /fix.
      def stopping = @stopping || @exit_reason

      def stop_gracefully!(reason)
        return if @stopping || @exit_reason
        unless @stop_grace.positive?
          abort_run!(reason, force: true)
          return
        end

        @stopping = reason
        @say.call("fix0: STOPPING #{reason}; ending the repair to prove what it did")
        Thread.new do
          sleep @stop_grace
          abort_run!("#{reason}; still running #{@stop_grace}s after the stop", force: true) unless @finished_said
        end
        nil
      end

      # Distinguish an infrastructure abort from a graceful/progress timeout.
      def stop_category = @exit_reason.to_s.match?(/disk (?:pressure|space|measurement unavailable)|protected path changed|watchdog failed/) ? :infrastructure : :timeout

      # One machine-readable heartbeat a minute in redirected logs. A normal
      # interactive terminal shows the human RunPulse line instead.
      def machine_beat(now)
        guard_check(now)
        return if now - (@last_machine_beat || 0) < MACHINE_BEAT_SECONDS

        @last_machine_beat = now
        refresh_live_status
        renew_owned_mission_lease
        @say.call(@pulse.machine_line(now - @started)) unless machine_heartbeat_hidden?
        reasons = RunLedger.why_line
        @say.call("fix0: not landed so far, #{reasons}") if reasons
      end

      # Keep script-facing key/value beats in redirected run logs. A normal TTY
      # already has the human RunPulse line and should not see a second copy.
      def machine_heartbeat_hidden?
        $stdout.respond_to?(:tty?) && $stdout.tty? && !Master::Trace::Dmesg.verbose?
      rescue StandardError
        false
      end

      # Mission#heartbeat! checks lease_owner before extending the durable lease, so this
      # cannot keep another worker's lease alive; long model calls need the renewal.
      def renew_owned_mission_lease
        return unless File.file?(Mission.record_path(root: @root, namespace: @mission_namespace))

        Mission.new(root: @root, namespace: @mission_namespace).heartbeat!
      rescue StandardError => error
        Master::Ground::Swallow.log(error, context: "Fix::RunBudget.mission_heartbeat", severity: :load_bearing)
        @say.call("fix0: mission heartbeat warning #{error.class}: #{error.message.to_s[0, 120]}")
      end

      # Safety monitor: disk every 30 seconds, protected paths every five minutes.
      # Only stall aborts honor MASTER_FIX_ABORT_ON_STALL=0.
      def guard_check(now)
        if now - (@last_resource_check || @started || now) >= RESOURCE_CHECK_SECONDS
          @last_resource_check = now
          measurement = @resource_budget.measure
          free_gb = measurement.dig(:values, :disk_free_gb)
          if @resource_budget.disk_critical?(measurement)
            reason = free_gb.nil? ? "disk space measurement unavailable" : "disk pressure at #{free_gb} GB free"
            abort_run!("#{reason}; stopping before filesystem exhaustion", force: true)
          end
        end

        # The wall budget was checked only between passes, so a pass that ran
        # long could overrun the run before the next boundary looked. Checked
        # here on the watchdog's cadence, the run winds down inside its pass.
        wall_overrun!(now)

        return unless @protected_baseline && now - (@last_guard_check || 0) >= GUARD_CHECK_SECONDS

        @last_guard_check = now
        fresh = new_protected_changes
        abort_run!("protected path changed: #{fresh.first(3).join(", ")}", force: true) unless fresh.empty?
      end

      def wall_overrun!(now)
        return unless @started && !stopping && now - @started > @max_minutes * 60

        stop_gracefully!("budget exhausted: #{(elapsed_seconds / 60).round} minutes over the " \
                         "#{@max_minutes.round}-minute limit (MASTER_FIX_MAX_MINUTES); stopping inside the pass")
      end

      def new_protected_changes
        fresh = AutofixGuard.protected_changes(@root) - @protected_baseline
        @guard_scope ? fresh.select { |path| path.start_with?(@guard_scope) } : fresh
      end

      def self_check_line
        return "fix0: self-check: protected paths unchecked" unless @protected_baseline

        fresh = new_protected_changes
        fresh.empty? ? "fix0: self-check: no protected path changed by this run" : "fix0: self-check: PROTECTED PATHS CHANGED by this run: #{fresh.join(", ")}"
      end

      # Says why, prints the summary, then ends the process. MASTER_FIX_ABORT_ON_STALL=0
      # keeps the run going and only reports.
      def abort_run!(reason, force: false)
        return if @exit_reason && !force

        terminate = force || ENV["MASTER_FIX_ABORT_ON_STALL"] != "0"
        already_aborting = !!@exit_reason
        @exit_reason = reason
        begin
          @say.call("fix0: ABORT #{reason}")
          finish!(reason) unless already_aborting
        ensure
          if terminate
            begin
              roll_back_open_pass unless already_aborting
            ensure
              begin
                discard_unproven_writes unless already_aborting
              ensure
                @killer.call(reason)
              end
            end
          end
        end
      end

      # The pass in flight goes back first (a MASTER abort once left a model's half-applied
      # edit in the tree). A file another writer changed since stays; a held lock waits.
      def roll_back_open_pass
        owner = self.class.pass_owner
        return unless owner

        worker = Thread.new { owner.abort_transaction! }
        return if worker.join(ROLLBACK_WAIT_SECONDS)

        @say.call("fix0: the open pass did not roll back in #{ROLLBACK_WAIT_SECONDS}s; recovery restores it")
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "RunBudget.roll_back_open_pass")
      end

      # An aborted run proves nothing, and its TERM skips the pipeline's clean-up, so the uncommitted
      # autofix bytes go back first; a file changed since is another writer's and stays.
      def discard_unproven_writes
        reverted, left = AutofixGuard.revert_written!(uncommitted_paths)
        @say.call("fix0: put back #{reverted.size} file(s) the autofix wrote") if reverted.any?
        @say.call("fix0: left #{left.size} file(s) changed since the autofix wrote them") if left.any?
      rescue StandardError => e
        Master::Ground::Swallow.log(e, context: "RunBudget.discard_unproven_writes")
      end

      # Spelled from @root, as the autofix recorded its writes (--show-toplevel resolves
      # symlinks). Scratch roots in browserless /fix tests are not Git checkouts; their
      # absent index is an empty rollback set, without leaking Git's usage text.
      def uncommitted_paths
        up, root_status = Master::Io::Exec.capture2e(
          "git", "-C", @root, "rev-parse", "--show-cdup", timeout: 15
        )
        return [] unless root_status&.success?

        top = File.expand_path(up.strip, @root)
        listing, diff_status = Master::Io::Exec.capture2e(
          "git", "-C", top, "diff", "--name-only", "HEAD", timeout: 30
        )
        return [] unless diff_status&.success?

        listing.lines.map { |path| File.join(top, path.strip) }
      end

      private

      def fix_budget_limits
        section = Master.config_section("fix_budget")
        section.is_a?(Hash) ? section : {}
      rescue StandardError
        {}
      end

      def law_share(law_id)
        Float(@fix_budget.dig("law_shares", law_id.to_s) || @fix_budget["law_share"] || DEFAULT_LAW_SHARE)
      end

      def run_tokens = Integer(@fix_budget["run_tokens"] || DEFAULT_RUN_TOKENS)

      def announce_law_over(law_id, usd, tokens, share)
        key = law_id.to_s
        first = @lock.synchronize do
          @laws_over[key] = true unless @laws_over.key?(key)
        end
        return unless first

        @out.call("#{key} law budget spent: $#{format("%.2f", usd)} and #{tokens} tokens " \
                  "past #{(share * 100).round}% of the run; skipped until the run ends")
      end

      WATCHDOG_MAX_CONSECUTIVE_FAILURES = 5

      def watch
        failures = 0
        loop do
          sleep @poll
          begin
            beat
            machine_beat(@clock.call) unless @exit_reason
            failures = 0
          rescue StandardError => e
            failures += 1
            Master::Ground::Swallow.log(
              e, context: "Fix::RunBudget.watch", severity: :load_bearing
            )
            next unless failures >= WATCHDOG_MAX_CONSECUTIVE_FAILURES

            reason = "watchdog failed #{failures} consecutive beats: #{e.class}"
            abort_run!(reason, force: true)
            break
          end
          break if @exit_reason
        end
      end

      def limit(raw, default)
        return default if raw.to_s.strip.empty?
        return Float::INFINITY if %w[0 off none unlimited].include?(raw.to_s.strip.downcase)

        value = raw.to_f
        value.positive? ? value : default
      end

      def eta_part
        eta(@pass).sub("ETA ", "eta ")
      end

      def commit_count
        out, status = Master::Io::Exec.capture2e("git", "-C", @root, "rev-list", "--count", "HEAD")
        status.success? ? out.to_i : 0
      rescue StandardError
        0
      end

      def parse(line)
        JSON.parse(line)
      rescue JSON::ParserError
        nil
      end

      def line(cost, tokens, minutes, pass)
        parts = ["spent $#{format("%.2f", cost)} / #{show(@max_cost, "$")}", "#{tokens} tokens",
                 "#{minutes.round(1)} / #{show(@max_minutes, "", "m")}"]
        parts << "stages #{stage_times}" unless stage_times.empty?
        parts << "pass #{pass}"
        parts << eta(pass)
        parts.join(", ")
      end

      def show(value, prefix = "", suffix = "")
        value.infinite? ? "no limit" : "#{prefix}#{value.round(2)}#{suffix}"
      end

      def stage_times
        top = @lock.synchronize { @stages.sort_by { |_, secs| -secs }.first(3) }
        top.map { |unit, secs| "#{unit} #{secs >= 90 ? "#{(secs / 60).round(1)}m" : "#{secs.round}s"}" }.join(" ")
      end

      def eta(pass)
        done = pass - 1
        return "ETA unknown" if done < 1 || @max_passes <= done

        first = @boundaries.min_by { |n, _| n }
        per_pass = (@boundaries.fetch(pass) - first.last) / [pass - first.first, 1].max
        "ETA ~#{(per_pass * (@max_passes - done) / 60.0).ceil}m"
      end

      def exhausted(cost, minutes)
        if cost > @max_cost
          "budget exhausted: spent $#{format("%.2f", cost)} over the $#{@max_cost.round(2)} limit " \
            "(MASTER_FIX_MAX_COST); stopping before the next pass"
        elsif minutes > @max_minutes
          "budget exhausted: #{minutes.round} minutes over the #{@max_minutes.round}-minute limit " \
            "(MASTER_FIX_MAX_MINUTES); stopping before the next pass"
        end
      end

      def warn_near(cost, minutes)
        return if @warned
        return unless cost > @max_cost * WARN_SHARE || minutes > @max_minutes * WARN_SHARE

        @warned = true
        @out.call("past #{(WARN_SHARE * 100).round}% of a run limit; raise MASTER_FIX_MAX_COST or MASTER_FIX_MAX_MINUTES to continue past it")
      end
    end
  end
end
