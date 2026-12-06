# frozen_string_literal: true

require "yaml"
require "fileutils"
require_relative "atomic_write"
require_relative "../boot/paths"
require_relative "lane_reply"
require_relative "model_id"

module Master
  module Io
    # A lane whose provider says its quota is spent is dead until the provider
    # says it is back. agy answers "Individual quota reached ... Resets in
    # 165h22m49s" and the dispatcher used to learn that again every five minutes,
    # twelve calls at a time, because LaneSilence counts failures and cannot read
    # a reply. One such reply is enough here: the lane is dead until now plus the
    # stated wait (an hour when none is stated, eight days at most) and the
    # deadline is written under ~/.master so a new process starts knowing.
    #
    # `dead?` is the one reader. It folds in the hand-kept `dead:` list of
    # data/lanes.yml, so LaneSelection, the dispatcher door and failover all ask
    # the same question.
    module LaneQuota
      extend self
      include ::Master::Io::AtomicWrite

      UNKNOWN_WAIT_S = LaneReply::UNKNOWN_WAIT_S
      MAX_WAIT_S = LaneReply::MAX_WAIT_S
      PROBE_EVERY_S = 600
      UNKNOWN_PREFIX = "unknown:"
      REASON_PREFIX = "reason:"
      PROBE_PREFIX = "probe:"
      MANUAL_PROBE_PREFIX = "manual-probe:"
      MANUAL_REVIVED_PREFIX = "manual-revived:"
      MANUAL_PROBE_EVERY_S = 3600
      MANUAL_PROBE_KEY = :master_lane_quota_manual_probe
      # A wait a reply did not state is a guess, so the canary ladders its
      # probes: half a minute after the first guess, then a minute, then
      # five, then it settles at the ten-minute ceiling. An unknown re-mark
      # while a probe row exists is a failed canary, which advances the
      # ladder; a probe that answers clears it, and a stated wait never
      # touches it.
      PROBE_LADDER_S = [30, 60, 300, PROBE_EVERY_S].freeze
      REASON_TEXT = {
        "quota" => "quota spent",
        "billing" => "billing hold",
        "unreachable" => "unreachable",
        "login" => "login or credential rejected",
        "gateway_auth" => "OpenRouter credential rejected",
        "guessed" => "quota spent, wait guessed",
      }.freeze
      REMEDIATION_TEXT = {
        "quota" => "wait for the provider reset; retrying this lane early will not help",
        "billing" => "restore the provider's available billing balance; this lane is held for six hours, without rapid probes",
        "unreachable" => "check DNS/network or start the local provider, then probe again",
        "login" => "refresh this provider's CLI login or configured API credential, then probe again",
        "gateway_auth" => "replace OPENROUTER_API_KEY with a valid key, then let the bounded canary verify it",
        "guessed" => "the provider stated no reset time; wait for the next bounded probe",
      }.freeze
      OPENROUTER_AUTH_LANE = "openrouter"
      OPENROUTER_AUTH_FAILURE = /\bUser not found\b/i.freeze
      DATA = File.expand_path("../../data/lanes.yml", __dir__)

      @mutex = Mutex.new
      @clock = -> { Time.now.to_f }
      @path = nil
      @run_drops = {}

      attr_writer :clock, :path

      # Provider accounts are the operator's, not one checkout's: a plan spent from one
      # worktree is spent from all. Per-checkout files let the main checkout retry agy
      # while pub5-deploy knew it was parked until 3 December (2026-11-26).
      CHECKOUT_FILE = File.expand_path("../../.master/lane_quota.yml", __dir__)

      def path = @path || ENV["MASTER_LANE_QUOTA_PATH"] || operator_file

      # The checkout file this replaced is adopted once, so a deadline recorded before
      # the move still holds.
      def operator_file
        shared = MasterPaths.state("lane_quota.yml")
        if !File.exist?(shared) && File.file?(CHECKOUT_FILE)
          FileUtils.mkdir_p(File.dirname(shared))
          FileUtils.cp(CHECKOUT_FILE, shared)
        end
        shared
      end

      # One cooldown lane per actual quota boundary; ModelId owns how an id spells it.
      def lane_of(model) = ModelId.quota_lane(model)

      # Owner/model IDs are sent through one OPENROUTER_API_KEY, even though
      # ordinary quota failures remain scoped to the upstream vendor. The exact
      # "User not found." response is an OpenRouter credential rejection, not a
      # collection of independent Gemini/Cohere/OpenAI/xAI failures.
      def openrouter_model?(model)
        id = model.to_s
        slash = id.index("/")
        colon = id.index(":")
        !!slash && (!colon || slash < colon)
      end

      def credential_lane_of(model)
        openrouter_model?(model) ? OPENROUTER_AUTH_LANE : lane_of(model)
      end

      def quota_lane_of(model, reply)
        text = reply.to_s
        return OPENROUTER_AUTH_LANE if openrouter_model?(model) && OPENROUTER_AUTH_FAILURE.match?(text)

        free_pool = model.to_s.end_with?(":free") &&
          text.match?(/free-models-per-day/i)
        free_pool ? "openrouter-free" : lane_of(model)
      end

      # Seconds a reply says to wait; nil when it names none.
      def wait_in(reply) = LaneReply.stated_wait(reply.to_s, @clock.call)

      def spent?(reply) = !LaneReply.read(reply, now: @clock.call).nil?

      # Marks the model's lane dead when the reply says its quota is spent, its
      # session limit hit, its daemon unreachable or its login expired.
      # Returns the deadline (epoch seconds) or nil when the reply says no such thing.
      # A wait the reply did not state is marked, so `due_probes` can re-test it.
      def note(model, reply)
        verdict = LaneReply.read(reply, now: @clock.call)
        return unless verdict

        lane = quota_lane_of(model, reply)
        deadline = @clock.call + verdict.wait
        @mutex.synchronize do
          rows = raw
          rows[lane] = deadline
          rows.delete(UNKNOWN_PREFIX + lane)
          rows[REASON_PREFIX + lane] = if lane == OPENROUTER_AUTH_LANE
            "gateway_auth"
          else
            reason_of(verdict)
          end
          if verdict.unknown
            rows[UNKNOWN_PREFIX + lane] = deadline
            past = rows[PROBE_PREFIX + lane]
            rows[PROBE_PREFIX + lane] = past ? next_probe_step(past) : PROBE_LADDER_S.first
          else
            rows.delete(PROBE_PREFIX + lane)
          end
          write(rows)
        end
        deadline
      end

      # A probe that answers retires the ladder: the next unknown death starts
      # again at the first step, because the lane just proved it can reply.
      def clear_probe!(lane)
        @mutex.synchronize { write(raw.reject { |key, _| key == PROBE_PREFIX + lane.to_s }) }
      end

      # Why the lane died: the kind of reply, or a guessed wait for a spent one.
      def reason_of(verdict)
        case verdict.kind
        when :billing then "billing"
        when :unreachable then "unreachable"
        when :auth then "login"
        else verdict.unknown ? "guessed" : "quota"
        end
      end

      # Lanes marked dead by a guessed wait that the ladder says to try again.
      def due_probes(every: PROBE_EVERY_S)
        @mutex.synchronize do
          rows = raw
          now = @clock.call
          rows.filter_map do |key, deadline|
            next unless key.start_with?(UNKNOWN_PREFIX)

            lane = key.delete_prefix(UNKNOWN_PREFIX)
            interval = [rows[PROBE_PREFIX + lane].to_i, 1].max
            lane if now - (deadline - UNKNOWN_WAIT_S) >= interval
          end
        end
      end

      # Manual exclusions describe lanes that previously failed, not eternal bans.
      # A canary can recheck one known model per run; failed probes cool down,
      # while a verified answer becomes a durable runtime override of the stale row.
      def due_manual_probes(every: MANUAL_PROBE_EVERY_S, known: nil, limit: 1)
        now = @clock.call
        allowed = known && Array(known).map(&:to_s)
        manual_dead.filter_map do |lane|
          next if allowed && !allowed.include?(lane)

          due = @mutex.synchronize do
            rows = raw
            active = rows.any? do |key, deadline|
              next false if key.start_with?(UNKNOWN_PREFIX, REASON_PREFIX, PROBE_PREFIX, MANUAL_PROBE_PREFIX, MANUAL_REVIVED_PREFIX)
              next false unless deadline.is_a?(Numeric) && deadline > now

              lane.start_with?(key) || key.start_with?(lane)
            end
            next false if active

            key = MANUAL_PROBE_PREFIX + lane
            last = rows[key]
            next false if last.is_a?(Numeric) && now - last < every

            write(rows.merge(key => now))
            true
          end
          lane if due
        end.first([limit.to_i, 1].max)
      end

      # Bypass one configured exclusion only for the current synchronous canary.
      def manual_probe?(model)
        lane = Thread.current[MANUAL_PROBE_KEY].to_s
        !lane.empty? && model.to_s.start_with?(lane)
      end

      def with_manual_probe(lane)
        previous = Thread.current[MANUAL_PROBE_KEY]
        Thread.current[MANUAL_PROBE_KEY] = lane.to_s
        yield
      ensure
        Thread.current[MANUAL_PROBE_KEY] = previous
      end

      # Evidence that a manual exclusion has recovered. The source data remains
      # operator-owned; its effective view drops the prefix after a successful probe.
      def revive_manual(lane)
        @mutex.synchronize do
          write(raw.reject { |key, _| key == PROBE_PREFIX + lane.to_s }
                      .merge(MANUAL_REVIVED_PREFIX + lane.to_s => true))
        end
      end

      # Clears a lane so the next call asks it; a lane still spent is marked again by that call.
      def revive(lane)
        @mutex.synchronize { write(raw.reject { |key, _| [lane, UNKNOWN_PREFIX + lane, REASON_PREFIX + lane].include?(key) }) }
      end

      # Seconds until the lane of `model` is asked again, or nil when no clock
      # revives it (a hand-kept dead entry, or a lane that is live).
      def revival_in(model)
        deadline = until_for(model)
        deadline.is_a?(Numeric) ? [deadline - @clock.call, 1].max : nil
      end

      def dead?(model, manual: manual_dead) = until_for(model, manual:) != nil

      # A lane this run gave up on (slow or dead at the probe, or failing file after file).
      # Memory only: the next run asks again, and nothing here claims the provider's quota is spent.
      def drop_for_run!(lane, reason)
        @mutex.synchronize { @run_drops[lane.to_s] = reason.to_s }
      end

      def run_drops = @mutex.synchronize { @run_drops.dup }

      def clear_run_drops! = @mutex.synchronize { @run_drops.clear }

      # Epoch deadline, :manual for the hand-kept list, :run for a lane dropped for this run, or nil when the lane is live.
      def until_for(model, manual: manual_dead)
        lane = lane_of(model)
        excluded = manual.find { |entry| model.to_s.start_with?(entry) }
        return :manual if excluded && Thread.current[MANUAL_PROBE_KEY].to_s != excluded
        return :run if @mutex.synchronize { @run_drops.key?(lane) }

        deadlines = @mutex.synchronize { table }
        local = deadlines[lane]
        shared_auth = deadlines[OPENROUTER_AUTH_LANE] if openrouter_model?(model)
        shared_free = deadlines["openrouter-free"] if model.to_s.end_with?(":free")
        [local, shared_auth, shared_free].compact.max
      end

      # lane => deadline, expired rows dropped; the file is the shared truth.
      def table = raw.reject do |key, _|
        key.start_with?(UNKNOWN_PREFIX, REASON_PREFIX, PROBE_PREFIX, MANUAL_PROBE_PREFIX, MANUAL_REVIVED_PREFIX)
      end

      # The most specific live status row for a model. The OpenRouter daily
      # free-pool limit covers every :free model; other failures remain vendor-scoped.
      def report_for(model)
        rows = report
        shared_auth = rows.find { |row| row.start_with?("#{OPENROUTER_AUTH_LANE}: ") } if openrouter_model?(model)
        shared_free = rows.find { |row| row.start_with?("openrouter-free: ") } if model.to_s.end_with?(":free")
        shared_auth || shared_free || rows.find { |row| row.start_with?("#{lane_of(model)}: ") } ||
          rows.find { |row| (key = row[/\A\S+(?=: )/]) && model.to_s.start_with?(key) }
      end

      # lane => reason for the lanes the file holds; a row with none reads as quota.
      def reasons
        raw.select { |key, _| key.start_with?(REASON_PREFIX) }.transform_keys { |key| key.delete_prefix(REASON_PREFIX) }
      end

      def raw
        rows = cached_yaml(path) || {}
        live = rows.select do |key, deadline| !key.start_with?(MANUAL_PROBE_PREFIX, MANUAL_REVIVED_PREFIX) &&
                                                   deadline.is_a?(Numeric) && deadline > @clock.call end
        why = rows.select { |key, reason| key.start_with?(REASON_PREFIX) && reason.is_a?(String) && live.key?(key.delete_prefix(REASON_PREFIX)) }
        metadata = rows.select do |key, value|
          (key.start_with?(MANUAL_PROBE_PREFIX) && value.is_a?(Numeric)) ||
            (key.start_with?(MANUAL_REVIVED_PREFIX) && value == true) ||
            (key.start_with?(PROBE_PREFIX) && value.is_a?(Numeric))
        end
        live.merge(why).merge(metadata)
      rescue Errno::ENOENT
        {}
      rescue StandardError => e
        swallow(e, "Io::LaneQuota.table")
        {}
      end

      def dead_lanes = (manual_dead.to_h { |lane| [lane, :manual] }).merge(@mutex.synchronize { table })

      # "agy: quota spent, back in 140h44m (2026-10-17 04:12)" lines for status output.
      def report
        why = @mutex.synchronize { reasons }
        dead_lanes.map do |lane, deadline|
          next "#{lane}: dead by hand (data/lanes.yml dead:)" if deadline == :manual

          reason = why[lane]
          left = (deadline - @clock.call).to_i
          back = Time.at(deadline).strftime("%Y-%m-%d %H:%M")
          "#{lane}: #{REASON_TEXT.fetch(reason, REASON_TEXT["quota"])}, back in #{left / 3600}h#{left % 3600 / 60}m (#{back}); #{REMEDIATION_TEXT.fetch(reason, REMEDIATION_TEXT["quota"])}"
        end
      end

      # Entries are plain strings or "agy:" which YAML reads as a one-key map.
      def manual_dead(source = DATA)
        list = source.is_a?(Hash) ? source["dead"] : cached_yaml(source)&.fetch("dead", nil)
        entries = Array(list).flat_map { |e| e.is_a?(Hash) ? e.keys : [e] }
                          .map { |e| e.to_s.strip.chomp(":") }.reject(&:empty?)
        return entries unless source == DATA

        revived = raw.filter_map do |key, value|
          key.delete_prefix(MANUAL_REVIVED_PREFIX) if key.start_with?(MANUAL_REVIVED_PREFIX) && value == true
        end
        entries.reject { |entry| revived.include?(entry) }
      rescue StandardError => e
        swallow(e, "Io::LaneQuota.manual_dead")
        []
      end

      private

      # The next rung above the stored interval; a rung the file no longer
      # holds (or an edited one) keeps the ladder at the top.
      def next_probe_step(stored)
        at = PROBE_LADDER_S.index(stored)
        at ? (PROBE_LADDER_S[at + 1] || stored) : stored
      end

      # Standalone: the operator reads this without booting the runtime.
      def swallow(error, context)
        defined?(Master::Ground::Swallow) ? Master::Ground::Swallow.log(error, context:) : warn("#{context}: #{error.message}")
      end

def write(rows)
  @yaml_cache = nil
  write_atomic(path, rows.to_yaml)
end

# Parsed YAML per file identity. dead? runs for every candidate on every
# filter pass and parsed data/lanes.yml and the quota file afresh each time:
# the largest share of a 66 s bin/master boot (2026-11-26). Our own write
# clears it; an edit from elsewhere changes the stamp.
def cached_yaml(file)
  stat = File.stat(file)
  stamp = [stat.ino, stat.size, stat.mtime.to_r]
  @yaml_cache ||= {}
  hit = @yaml_cache[file]
  return hit.last if hit&.first == stamp

  YAML.safe_load_file(file).tap { |data| @yaml_cache[file] = [stamp, data.freeze] }
end
    end
  end
end
