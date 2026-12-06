# frozen_string_literal: true

require_relative "../execution"

require "json"
require_relative "../io/exec"
require "time"
require "socket"
require_relative "../io/lane_health"
require_relative "../io/lane_state"
require_relative "../io/lane_selection"
require_relative "../boot/paths"

module Operator
  # Read the run journal, mission, logs, process table and Git without starting a repair.
  class FixStatus
    TREES = MasterPaths::TREES
    JOURNAL = "fix_runs.json"
    MISSION = "mission.json"
    LOG_GLOB = "fix-*.log"
    LIVE_STATUS_MAX_AGE = 120
    TEMP_WORKTREE = /pub5-master-fix-/

    def initialize(root:, trees: [], now: Time.now)
      @root = File.expand_path(root)
      @trees = trees.map(&:to_s)
      @now = now
      @read_errors = {}
      @state_root = MasterPaths.fix_state(root: File.join(@root, "MASTER"))
      @legacy_state_roots = [
        File.join(@root, "MASTER", ".master"),
        File.join(@root, ".master"),
      ].map { |path| File.expand_path(path) }.uniq
      @state_migration_pending = !File.file?(File.join(@state_root, ".legacy-migration.json")) &&
                                 legacy_state_present?
    end

    def payload
      process_rows = processes
      runs = runs_with_live_processes(journal_runs, process_rows)
      heartbeat = heartbeat_line(runs)
      {
        processes: process_rows,
        runs: runs.map { |run| run_row(run) },
        mission: mission_row,
        read_errors: @read_errors.dup,
        logs: log_rows,
        commits: commit_row,
        retained: retained_rows,
        dead_lanes: ::Master::Io::LaneState.report,
        online: online_line,
        primary: primary_line,
        heartbeat:,
      }
    end

    def render(json: false, detail: false)
      data = payload
      return JSON.pretty_generate(data) if json

      (detail ? detailed_lines(data) : summary_lines(data)).join("\n")
    end

    def self.queue_from(command)
      _, marker, raw = command.to_s.partition(/(?:\A|\s)\/fix(?:\s+|\z)/)
      return [] if marker.empty?

      require_relative "../master"
      target = Master::CLI::CommandRegistry.observed_fix_target(raw)
      tree_target = Master::CLI::Pipeline::TreeTarget
      return tree_target.names(target).uniq if tree_target.list?(target)

      TREES.include?(target) ? [target] : []
    end

    private

    def detailed_lines(data)
      out = ["/fix status", data[:online], data[:primary]]
      out << "processes:"
      out << "  none running" if data[:processes].empty?
      data[:processes].each do |row|
        queue = row[:queue].empty? ? "(no tree named)" : row[:queue].join(" -> ")
        out << "  pid #{row[:pid]} up #{row[:elapsed]} queue #{queue}"
      end
      out << "runs:"
      if data[:runs].empty?
        journal_error = data[:read_errors][JOURNAL]
        out << if journal_error
                 "  unavailable (#{journal_error})"
               else
                 "  none in the journal#{@trees.empty? ? "" : " for #{@trees.join(", ")}"}"
               end
      end
      data[:runs].each do |row|
        out << "fix0: #{row[:state]} tree=#{row[:tree]} pass=#{row[:pass]}/#{row[:max_passes]} " \
               "files=#{row[:files]} pid=#{row[:pid]}#{row[:alive] ? " alive" : ""} started=#{row[:started]}"
        out << "    result: #{row[:message]}" unless row[:message].empty?
        out << "    receipt: #{row[:receipt]}"
        out << "    assessment: #{row[:assessment_proof]}"
        out << "    verification: #{row[:assessment_verification_summary]}"
        out << "    finished: #{row[:finished]}" unless row[:finished].empty?
      end
      mission = data[:mission]
      out << "heartbeat: #{data[:heartbeat] || "none yet"}"
      mission_error = data[:read_errors][MISSION]
      out << if mission_error
               "mission: unavailable (#{mission_error})"
             else
               "mission: #{mission ? "#{mission[:state]}/#{mission[:stage]} #{mission[:scope]} attempt #{mission[:attempts]} artifacts #{mission[:artifacts]}" : "none"}"
             end
      out << "logs:"
      out << "  none" if data[:logs].empty?
      data[:logs].each { |row| out << "  #{row[:name]} #{row[:age]} ago: #{row[:last]}" }
      commits = data[:commits]
      out << if commits[:known]
               "commits: #{commits[:ahead]} ahead of origin/main on #{commits[:branch]}, #{commits[:pushed] ? "pushed" : "not pushed"}"
             else
               "commits: unknown (origin/main could not be read) on #{commits[:branch]}"
             end
      out << "dead lanes:"
      out << "  none" if data[:dead_lanes].empty?
      data[:dead_lanes].each { |row| out << "  #{row}" }
      out << "retained:"
      out << "  no temp worktrees or branches" if data[:retained].empty?
      data[:retained].each do |row|
        out << "  #{row[:branch]} #{row[:path] || "(no worktree)"} #{row[:ahead]} commit(s), " \
               "#{row[:pushed] ? "pushed" : "not pushed"}#{row[:dirty] ? ", #{row[:dirty]} dirty" : ""}"
      end
      out
    end

    def summary_lines(data)
      out = ["/fix status", data[:online], data[:primary]]
      if data[:processes].empty?
        out << "processes: none"
      else
        data[:processes].each do |row|
          queue = row[:queue].empty? ? "(no tree named)" : row[:queue].join(" -> ")
          out << "process0: pid=#{row[:pid]} elapsed=#{row[:elapsed]} queue=#{queue}"
        end
      end

      active = data[:runs].select { |row| %w[active pending_receipt].include?(row[:state]) && row[:alive] }
      visible_runs = active.empty? ? data[:runs].last(1) : active
      if visible_runs.empty?
        journal_error = data[:read_errors][JOURNAL]
        out << (journal_error ? "runs: unavailable (#{journal_error})" :
          "runs: none in the journal#{@trees.empty? ? "" : " for #{@trees.join(", ")}"}")
      else
        visible_runs.each do |row|
          out << "fix0: #{row[:state]} tree=#{row[:tree]} pass=#{row[:pass]}/#{row[:max_passes]} files=#{row[:files]}" \
                 "#{row[:alive] ? " pid=#{row[:pid]} alive" : ""}"
          out << "result0: #{row[:message]}" unless row[:message].empty?
          out << "assessment0: #{row[:assessment_proof]}" unless row[:assessment_proof] == "not recorded"
          out << "verification0: #{row[:assessment_verification_summary]}" unless
            row[:assessment_verification_summary] == "not recorded"
        end
      end

      out << "heartbeat: #{data[:heartbeat] || "none yet"}"
      mission = data[:mission]
      mission_error = data[:read_errors][MISSION]
      out << if mission_error
               "mission: unavailable (#{mission_error})"
             else
               "mission: #{mission ? "#{mission[:state]}/#{mission[:stage]} #{mission[:scope]} attempt #{mission[:attempts]}" : "none"}"
             end
      commits = data[:commits]
      out << if commits[:known]
               "delivery: #{commits[:ahead]} ahead of origin/main on #{commits[:branch]}, #{commits[:pushed] ? "pushed" : "not pushed"}"
             else
               "delivery: unknown (origin/main could not be read) on #{commits[:branch]}"
             end

      data[:read_errors].each do |name, reason|
        out << "read0: #{name} unavailable (#{reason})"
      end
      unless data[:dead_lanes].empty?
        lanes = data[:dead_lanes].first(4)
        out << "lanes0: #{lanes.join(", ")}#{data[:dead_lanes].size > lanes.size ? ", +#{data[:dead_lanes].size - lanes.size} more" : ""}"
      end
      out << "retained0: #{data[:retained].size} branch/worktree record(s); use --detail" unless data[:retained].empty?
      out
    end

    # The first catalogue lane that is neither dead nor a local model with its daemon down.
    def online_line
      health = ::Master::Io::LaneHealth
      daemon = nil
      down = lambda do |model|
        !::Master::Io::LaneState.usable?(model, sources: ::Master::Io::LaneState::DOWN) ||
          (health.ollama_model?(model) && !(daemon = daemon.nil? ? health.ollama_up? : daemon))
      end
      health.line(::Master::Io::LaneSelection.catalogue, refuses: down)
    end

    def primary_line
      ::Master::Io::LaneSelection.primary_report(saved: ::Master::Ground::Config.new(::Master::ROOT)["model"])
    rescue StandardError => e
      "primary: unknown (#{e.class})"
    end

    def journal_runs
      data = read_json(JOURNAL)
      runs = Array(data && data["runs"])
      runs = runs.select { |run| wanted?(run["target"]) } unless @trees.empty?
      runs.last(5)
    end

    # Startup creates the operating-system process before it can safely open
    # the journal. Do not let an older dead receipt describe that live process
    # in the gap: surface the observed PID and name the missing receipt.
    def runs_with_live_processes(runs, process_rows)
      pending = process_rows.flat_map { |process| pending_receipts_for(process, runs) }
      runs + pending
    end

    def pending_receipts_for(process, runs)
      queue = Array(process[:queue])
      return [] if runs.any? { |run| queue.any? { |tree| live_receipt_for?(run, tree, process[:pid]) } }

      pulse = read_json("fix-live-#{process[:pid].to_i}.json")
      target = pulse.is_a?(Hash) ? relative(pulse["target"]).split("/").first : nil
      target = nil unless queue.include?(target) && pulse_matches_process?(pulse, process)
      return [] if target && !@trees.empty? && !@trees.include?(target)

      [pending_receipt(target || (@trees.empty? && queue.one? ? queue.first : nil), process)]
    end

    def live_receipt_for?(run, tree, pid)
      run["state"] == "active" && run["pid"].to_i == pid.to_i && relative(run["target"]) == tree
    end

    def pending_receipt(tree, process)
      {
        "id" => "pid-#{process[:pid]}", "state" => "pending_receipt", "target" => tree || "(unconfirmed)",
        "files" => [], "max_passes" => 0, "pid" => process[:pid],
        "started_at" => "", "passes" => [], "message" => "awaiting lifecycle receipt",
        "status_pending_receipt" => true, "process_elapsed" => process[:elapsed], "process_queue" => process[:queue],
      }
    end

    def run_row(run)
      assessment_details = assessment_proof_details(run)
      state, alive = run_state(run)
      {
        id: run["id"].to_s[0, 8],
        state:,
        tree: relative(run["target"]),
        pass: run_pass(run),
        max_passes: run["max_passes"].to_i,
        files: Array(run["files"]).size,
        pid: run["pid"],
        alive:,
        started: run["started_at"].to_s,
        finished: run["finished_at"].to_s,
        message: run["message"].to_s.gsub(/\s+/, " ").strip[0, 180],
        receipt: receipt_summary(run["evidence"]),
        assessment_proof: assessment_proof_summary(assessment_details),
        assessment_verification: assessment_verification_details(run),
        assessment_verification_summary: assessment_verification_summary(assessment_verification_details(run)),
        assessment_details:,
      }
    end

    def run_state(run)
      active = %w[active pending_receipt].include?(run["state"]) && alive?(run["pid"])
      [active || run["state"] != "active" ? run["state"].to_s : "interrupted", active]
    end

    def run_pass(run) = Array(run["passes"]).map { |row| row["pass"].to_i }.max.to_i

    # Assessment integrity is read through the same verifier that /fix uses
    # before DONE. Preserve structured details for JSON/API consumers as well.
    def assessment_verification_details(run)
      evidence = run.dig("evidence", "assessment_verification")
      return { "status" => "not_recorded" } unless evidence.is_a?(Hash)

      status = evidence["status"].to_s
      unless Master::Execution::Contract::VERIFICATION_STATUSES.map(&:to_s).include?(status)
        return { "status" => "invalid" }
      end

      evidence.slice(
        "schema_version", "id", "subject", "verifier", "status", "scope_digest",
        "checked_count", "failure_count", "warning_count", "unchecked_count", "complete"
      )
    rescue StandardError
      { "status" => "unavailable" }
    end

    def assessment_verification_summary(evidence)
      status = evidence["status"].to_s
      return "not recorded" if status == "not_recorded"
      return "unavailable" if status == "unavailable"
      return "invalid" if status == "invalid"

      checked = evidence["checked_count"]
      failures = evidence["failure_count"]
      unchecked = evidence["unchecked_count"]
      fields = []
      fields << "checked=#{checked}" unless checked.nil?
      fields << "findings=#{failures}" unless failures.nil?
      fields << "unmeasured=#{unchecked}" unless unchecked.nil?
      completeness = evidence["complete"] == true ? "complete" : "incomplete"
      [status, completeness, fields.join(" ")].reject(&:empty?).join(" ")
    end

    def assessment_proof_details(run)
      receipt = run["assessment_receipt"]
      return { "status" => "not_recorded" } unless receipt.is_a?(Hash)
      return { "status" => "legacy_state_not_migrated" } if @state_migration_pending

      require_relative "../fix/kernel/lifecycle_journal"
      @run_journal ||= Master::Fix::Kernel::LifecycleJournal.new(
        root: File.join(@root, "MASTER"), state_root: @state_root
      )
      @run_journal.verify_assessment_report(run["id"], read_only: true)
    rescue StandardError => e
      { "status" => "unavailable", "error_class" => e.class.name }
    end

    def assessment_proof_summary(verification)
      state = verification["status"].to_s
      return "not recorded" if state == "not_recorded"
      return "unavailable" if state == "unavailable"
      return "unverified (#{state})" unless state == "verified"

      matrix = verification["matrix_status"].to_s
      digest = verification["sha256"].to_s[0, 12]
      summary = verification["matrix_summary"] || {}
      surface = verification["surface_coverage"] || {}
      unless matrix == "complete"
        counts = "cells=#{summary["recorded_cells"]}/#{summary["expected_cells"]} " \
          "pending=#{summary["pending_cells"]} inconclusive=#{summary["inconclusive_cells"]} findings=#{summary["finding_cells"]}"
        cell = Array(verification["blockers"]).first
        surface_blocker = Array(surface["blockers"]).first
        detail = if surface_blocker
                   "surface #{surface_blocker["surface"]}=#{surface_blocker["status"]}: #{surface_blocker["reason"]}".strip
                 elsif cell
                   "#{cell["law"]}/#{cell["stream"]}/#{cell["surface"]}: #{cell["reason"]}".strip
                 else
                   "no cell-level or surface blocker detail"
                 end
        surface_counts = "surface=#{surface["measured"]}/#{surface["expected"]}"
        return "verified matrix=#{matrix} #{counts} #{surface_counts}; next=#{detail[0, 100]} sha256=#{digest}"
      end

      "verified complete surface=#{surface["status"]} #{surface["measured"]}/#{surface["expected"]} sha256=#{digest}"
    end

    # The receipt is convergence evidence, not proof of deployment, playback or
    # external-provider behavior. Keep it compact and preserve the distinction.
    def receipt_summary(evidence)
      return "not recorded" unless evidence.is_a?(Hash) && !evidence.empty?

      fields = []
      fields << "observations=#{evidence["observations"]}" if evidence.key?("observations")
      fields << "files=#{evidence["files_observed"]}" if evidence.key?("files_observed")
      fields << "findings=#{evidence["findings"]}" if evidence.key?("findings")
      fields << "delta=#{evidence["quality_delta"]}" if evidence.key?("quality_delta")
      %w[finding_digest snapshot_digest authority_digest].each do |key|
        value = evidence[key]
        fields << "#{key.delete_suffix("_digest")}=#{value[0, 12]}" if value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)
      end
      fields.empty? ? "recorded (no recognized fields)" : "recorded (#{fields.join(", ")})"
    end

    def mission_row
      record = read_json(MISSION)
      return unless record && (@trees.empty? || wanted?(record["scope"]))

      {
        state: record["state"], stage: record["stage"], scope: record["scope"],
        attempts: record["attempt_count"].to_i, artifacts: Array(record["artifacts"]).size
      }
    end

    def log_rows
      state_roots.flat_map { |directory| Dir.glob(File.join(directory, LOG_GLOB)) }.uniq.filter_map do |path|
        tree = File.basename(path)[/\Afix-(.+)\.log\z/, 1]
        next unless @trees.empty? || @trees.include?(tree)

        { name: File.basename(path), age: age(File.mtime(path)), last: last_line(path) }
      end.sort_by { |row| row[:name] }
    end

    # A log tail is history, not proof that the current PID is making progress.
    def heartbeat_line(runs = [])
      run = runs.reverse.find { |entry| %w[active pending_receipt].include?(entry["state"]) && alive?(entry["pid"]) }
      return "no live receipt" unless run

      pulse = read_json("fix-live-#{run["pid"].to_i}.json")
      if pulse_matches_run?(pulse, run)
        age = @now.to_f - pulse["updated_at"]
        return "heartbeat stale (#{age.round}s old), last phase #{pulse["phase"]}" if age > LIVE_STATUS_MAX_AGE
        if age >= 0
          count = pulse.dig("checkpoints", "verified_checkpoints").to_i
          child = pulse["child_pid"].to_i.positive? ? " child=#{pulse["child_pid"]}" : ""
          return "pid=#{pulse["pid"]}#{child} phase=#{pulse["phase"]} phase_elapsed=#{pulse["phase_elapsed_s"]}s " \
                 "elapsed=#{pulse["elapsed_s"]}s checkpoints=#{count} last_output=#{pulse["last_output_age_s"]}s ago"
        end
      end
      return "awaiting lifecycle receipt" if run["status_pending_receipt"]

      "live journal; no current heartbeat"
    end

    def pulse_matches_process?(pulse, process)
      return false unless pulse.is_a?(Hash) && pulse["pid"].to_i == process[:pid].to_i && pulse["host"] == Socket.gethostname
      return false unless pulse["started_at"].is_a?(Numeric) && pulse["updated_at"].is_a?(Numeric)

      elapsed = process[:elapsed].to_s
      match = /\A(?:(\d+)-)?(?:(\d+):)?(\d+):(\d{2})\z/.match(elapsed)
      return false unless match

      days, hours, minutes, seconds = match.captures.map(&:to_i)
      process_started = @now.to_f - (days * 86_400 + hours * 3600 + minutes * 60 + seconds)
      pulse["started_at"] >= process_started - 5 && pulse["started_at"] <= pulse["updated_at"] && pulse["updated_at"] <= @now.to_f
    end

    def pulse_matches_run?(pulse, run)
      return false unless pulse.is_a?(Hash) && pulse["pid"].to_i == run["pid"].to_i && pulse["host"] == Socket.gethostname
      return false unless pulse["updated_at"].is_a?(Numeric) && pulse["started_at"].is_a?(Numeric)
      return false unless pulse["started_at"] <= pulse["updated_at"] && pulse["updated_at"] <= @now.to_f
      return false unless relative(pulse["target"]) == relative(run["target"])

      if run["status_pending_receipt"]
        return false unless pulse["run_id"].to_s.empty?

        return pulse_matches_process?(pulse, pid: run["pid"], elapsed: run["process_elapsed"])
      end

      pulse["run_id"] == run["id"] && pulse["updated_at"] >= Time.iso8601(run["resumed_at"] || run["started_at"]).to_f
    rescue ArgumentError, TypeError
      false
    end

    def commit_row
      branch = git("branch", "--show-current") || "unknown"
      raw_ahead = git("rev-list", "--count", "origin/main..HEAD")
      ahead = Integer(raw_ahead.to_s, exception: false)
      { branch:, ahead:, known: !ahead.nil?, pushed: !ahead.nil? && ahead.zero? }
    end

    # Temp worktrees /fix keeps when a run fails, and the master/fix-* branches
    # it pushes. A branch counts as pushed when origin holds its head.
    def retained_rows
      paths = {}
      current = nil
      git("worktree", "list", "--porcelain").to_s.each_line do |line|
        case line
        when /\Aworktree (.+)/ then current = Regexp.last_match(1).strip
        when %r{\Abranch refs/heads/(.+)} then paths[Regexp.last_match(1).strip] = current
        end
      end
      branches = git("for-each-ref", "--format=%(refname:short)", "refs/heads/master/fix-*").to_s.split
      branches |= paths.keys.select { |name| paths[name].to_s.match?(TEMP_WORKTREE) }
      branches.map do |branch|
        path = paths[branch]
        head = git("rev-parse", branch)
        remote = git("rev-parse", "--verify", "--quiet", "origin/#{branch}")
        {
          branch:,
          path:,
          ahead: git("rev-list", "--count", "origin/main..#{branch}").to_i,
          pushed: !remote.nil? && remote == head,
          dirty: path && File.directory?(path) ? git("-C", path, "status", "--porcelain").to_s.lines.size : nil,
        }
      end
    end

    def processes
      out, status = Master::Io::Exec.capture2("ps", "-axo", "pid=,etime=,command=")
      return [] unless status.success?

      out.each_line.filter_map do |line|
        pid, elapsed, command = line.strip.split(/\s+/, 3)
        next unless live_fix_process?(pid, command)

        queue = self.class.queue_from(command)
        next unless visible_queue?(queue)

        { pid: pid.to_i, elapsed:, queue: }
      end
    end

    def live_fix_process?(pid, command)
      matches = command.to_s.match?(%r{(?:\A|/)master(?:\.rb)?\s+/fix(?:\s|\z)}) ||
        command.to_s.match?(%r{bin/master\s+/fix})
      matches && pid.to_i != Process.pid && alive?(pid)
    end

    def visible_queue?(queue) = @trees.empty? || queue.empty? || (queue & @trees).any?

    def wanted?(target)
      tree = relative(target).split("/").first
      @trees.include?(tree)
    end

    def relative(target)
      value = target.to_s
      value.start_with?("#{@root}/") ? value.delete_prefix("#{@root}/") : value
    end

    def alive?(pid)
      return false unless pid.to_i.positive?

      Process.kill(0, pid.to_i)
      true
    rescue Errno::ESRCH, RangeError, TypeError
      false
    rescue Errno::EPERM
      true
    end

    def state_roots
      [@state_root, *@legacy_state_roots].map { |path| File.expand_path(path) }.uniq
    end

    def legacy_state_present?
      @legacy_state_roots.any? do |directory|
        next false if File.expand_path(directory) == File.expand_path(@state_root)

        %w[fix_runs.json mission.json].any? do |name|
          path = File.join(directory, name)
          File.exist?(path) || File.symlink?(path)
        end || %w[fix_assessments fix_architecture checkpoints fix_transcripts].any? do |name|
          File.directory?(File.join(directory, name))
        end
      end
    end

    def read_json(relative_path)
      candidates = state_roots.map { |directory| File.join(directory, relative_path) }
      path = candidates.find { |candidate| File.exist?(candidate) || File.symlink?(candidate) } || candidates.first
      if File.symlink?(path)
        @read_errors[relative_path] = "refusing symlink"
        return
      end
      return unless File.file?(path)

      JSON.parse(File.read(path, encoding: "UTF-8"))
    rescue JSON::ParserError => e
      @read_errors[relative_path] = "invalid JSON: #{e.message.gsub(/\s+/, " ")[0, 100]}"
      nil
    rescue SystemCallError => e
      @read_errors[relative_path] = "#{e.class}: #{e.message.to_s.gsub(/\s+/, " ")[0, 100]}"
      nil
    end

    def last_line(path)
      File.readlines(path, encoding: "UTF-8", invalid: :replace).reverse.find { |line| !line.strip.empty? }.to_s.strip[0, 120]
    rescue SystemCallError
      ""
    end

    def age(time)
      seconds = (@now - time).to_i
      return "#{seconds}s" if seconds < 120
      return "#{seconds / 60}m" if seconds < 7200

      "#{seconds / 3600}h"
    end

    def git(*args)
      out, status = Master::Io::Exec.capture2e("git", "-C", @root, *args)
      status.success? ? out.strip : nil
    end
  end
end
