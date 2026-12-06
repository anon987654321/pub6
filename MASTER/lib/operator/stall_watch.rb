# frozen_string_literal: true

require "json"
require "socket"

module Operator

  # Reads /fix's own heartbeat for the stall it already reports. The pulse
  # prints "STALLED pass 1 phase scan + stream fixes for 10m, 0 files attempted".
  # RunBudget now aborts sustained non-advisory stalls inside the process; this
  # wrapper remains a second line of defense for direct child processes and for
  # logs emitted by older runtimes that only report the stall.
  module StallWatch
    LINE = /STALLED .* for (\d+)m, 0 files attempted/
    NO_YIELD = /STALLED no yield: 0 fixed after \d+m, \d+ attempts/
    DEFAULT_ABORT_SECONDS = 600
    DEFAULT_PHASE_SECONDS = 5_400

    module_function

    def stalled_seconds(text)
      minutes = text.scan(LINE).flatten.map(&:to_i).max
      minutes && minutes * 60
    end

    def limit(env = ENV)
      value = Integer(env.fetch("MASTER_FIX_ABORT_S", DEFAULT_ABORT_SECONDS.to_s), exception: false)
      value&.positive? ? value : DEFAULT_ABORT_SECONDS
    end

    # This is a deadline, not a claim that a long-running phase is idle.
    def phase_limit(env = ENV)
      value = Integer(env.fetch("MASTER_FIX_PHASE_MAX_S", DEFAULT_PHASE_SECONDS.to_s), exception: false)
      value&.positive? ? value : DEFAULT_PHASE_SECONDS
    end

    # A newer human pulse supersedes old stall reports. Machine beats are
    # emitted after the stall check and do not establish resumed progress.
    PULSE = /\Afix0: (?:pass \d+\/\d+|read-only)\b/
    STALL = /\Afix0: STALLED /
    ADVISORY = /\bphase (?:council|opportunity|wish)(?:\s|$)/

    def abort?(text, env: ENV)
      current = text.lines.reverse.find { |line| PULSE.match?(line) || STALL.match?(line) }
      return false unless current && STALL.match?(current)
      return true if NO_YIELD.match?(current)
      return false if ADVISORY.match?(current)

      seconds = stalled_seconds(current)
      !seconds.nil? && seconds >= limit(env)
    end

    # An external observer must not confuse a cached pulse with liveness.
    # Count only advancing receipts from the child we actually spawned.
    class Heartbeat
      def initialize(pid:, target:, root:, started_at:, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) },
                     wall: -> { Time.now.to_f }, limit: StallWatch.limit, phase_limit: StallWatch.phase_limit,
                     required: true)
        @pid = pid
        @target = File.expand_path(target, root)
        @root = root
        @started_at = started_at
        @clock = clock
        @wall = wall
        @limit = limit
        @phase_limit = phase_limit
        @required = required
        @last_seen = @clock.call
        @last_update = nil
      end

      def observe(path)
        return unless File.file?(path) && !File.symlink?(path)

        pulse = JSON.parse(File.read(path, 16_384))
        return unless pulse.is_a?(Hash) && pulse["pid"] == @pid && pulse["host"] == Socket.gethostname
        return unless pulse["target"].is_a?(String) && File.expand_path(pulse["target"], @root) == @target

        started = pulse["started_at"]
        updated = pulse["updated_at"]
        return unless started.is_a?(Numeric) && updated.is_a?(Numeric)
        wall_now = @wall.call
        return unless started >= @started_at.floor && updated >= started && updated <= wall_now
        return if @pulse_started_at && started != @pulse_started_at
        return if @last_update && updated <= @last_update

        age = wall_now - updated
        return if age >= @limit

        @pulse_started_at = started
        @last_update = updated
        @last_seen = @clock.call - age
        observe_phase(pulse, age)
      rescue JSON::ParserError, SystemCallError, ArgumentError
        nil
      end

      def failure
        return unless @required || @last_update
        if @clock.call - @last_seen >= @limit
          return @last_update ? "heartbeat stopped advancing" : "transition_missing: no current startup heartbeat"
        end
        return unless @phase_started && @clock.call - @phase_started >= @phase_limit

        "phase deadline exceeded: #{@phase_key.last} (MASTER_FIX_PHASE_MAX_S=#{@phase_limit})"
      end

      private

      def observe_phase(pulse, age)
        name = pulse["phase"]
        elapsed = pulse["phase_elapsed_s"]
        return unless name.is_a?(String) && !name.empty? && elapsed.is_a?(Numeric) && elapsed >= 0

        key = [pulse["run_id"], name]
        started = @clock.call - elapsed - age
        # Refreshing the same phase must not restart its allowance. A new
        # phase or journal run receives its own measured deadline.
        @phase_started = key == @phase_key ? [@phase_started, started].min : started
        @phase_key = key
      end
    end

    # The last stretch of a log is where the current state is; reading all of a
    # multi-hour log every poll would cost more than the run's own heartbeat.
    def tail(path, bytes: 8192)
      return "" unless File.file?(path)

      File.open(path, "rb") do |file|
        file.seek([file.size - bytes, 0].max)
        file.read.to_s.force_encoding(Encoding::UTF_8).scrub
      end
    end
  end

  # What a /fix run does before its first repair, and how long that took last time. A RAILS run
  # spent fifty-six minutes on baseline proof, browser sweeps and the layout sweep before pass 1,
  # and nothing said so: the operator saw "no repairs yet" and could not tell waiting from stuck.
  # Read from the tree's previous log before the next run overwrites it.
  module RunPlan
    PULSE = %r{fix0: pass (\d+)/\d+ (\S+) .*elapsed = (\d+)s}

    module_function

    # Each pulse as [pass, stage, minute].
    def pulses(log)
      File.foreach(log, encoding: "UTF-8", invalid: :replace, undef: :replace).filter_map do |line|
        pass, stage, elapsed = line.match(PULSE)&.captures
        [pass.to_i, stage, elapsed.to_i / 60] if pass
      end
    end

    # [[stage, start_minute], ...] for pass 0, and the minute pass 1 began (nil if it never did).
    def read(log)
      return [[], nil] unless File.file?(log)

      seen = pulses(log)
      stages = seen.select { |pass, _stage, _minute| pass.zero? }.uniq { |_pass, stage, _minute| stage }
      repairs = seen.find { |pass, _stage, _minute| pass.positive? }
      [stages.map { |_pass, stage, minute| [stage, minute] }, repairs&.last]
    end

    def line(tree, log)
      stages, repairs_at = read(log)
      return "plan0 at fix-here: no earlier #{tree} run to time; repairs follow the proof and scan" if stages.empty?

      timeline = stages.map { |stage, minute| "#{stage.delete_suffix("0")} #{minute}m" }.join(", ")
      start = repairs_at ? "repairs began at #{repairs_at}m" : "it never reached repairs"
      "plan0 at fix-here: last #{tree} run: #{timeline}; #{start}. An unchanged tree's browser sweeps now replay."
    end
  end
end
