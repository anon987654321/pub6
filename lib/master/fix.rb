# frozen_string_literal: true

require "open3"

module Master
  # /fix: infer scope, measure, let the model repair, re-measure, verify.
  # Git is the transaction log: only files git can restore are changed.
  class Fix
    MAX_PASSES = 3
    MAX_FILES = 200
    CHUNK = 20
    # Prefer the constitutional product over cargo trees when the operator
    # names no paths and the work tree is clean (see CORE.md).
    CORE_PATHS = %w[
      lib bin test
      constitution.yml AGENTS.md CORE.md DESIGN.md README.md Rakefile
      lib/minimal_master.rb
    ].freeze
    VERIFY = { "Rakefile" => "rake test", "bin/rails" => "bin/rails test", ".rspec" => "bundle exec rspec" }.freeze

    # agent: a callable returning a fresh Agent bound to tools' ledger, or nil offline.
    def initialize(root:, tools:, ledger:, agent: nil, log: Log)
      @root = root
      @tools = tools
      @ledger = ledger
      @agent = agent
      @log = log
    end

    def run(args = [])
      return result("REFUSED", "not a git work tree; /fix changes only files git can restore") unless git("rev-parse")

      files, source = scope(args)
      files = admit(files)
      return result("REFUSED", "nothing restorable in scope") if files.empty?

      @log.out("fix", "scope #{files.size} files from #{source}")
      baseline = scan(files)
      @log.out("fix", "baseline #{baseline.findings.size} findings")
      return offline(baseline) unless @agent

      outcomes = repair(files, baseline)
      report(files, outcomes)
    end

    private

    def scope(args)
      return [Scan.files(@root, args), "arguments"] unless args.empty?

      changed = (git("diff", "--name-only", "HEAD").to_s.lines + git("ls-files", "-o", "--exclude-standard").to_s.lines)
                .map(&:strip).reject(&:empty?)
      return [changed.uniq.sort, "uncommitted changes"] unless changed.empty?

      present = CORE_PATHS.select { |p| File.exist?(File.join(@root, p)) }
      core = present.empty? ? [] : Scan.files(@root, present)
      return [core, "constitutional core"] unless core.empty?

      [Scan.files(@root), "working tree"]
    end

    # Untracked files cannot be restored by git; files past the bound are named, not dropped.
    def admit(files)
      deleted = files.reject { |f| File.exist?(File.join(@root, f)) }
      @log.out("fix", "left alone #{deleted.size} deleted files: #{deleted.join(' ')}") if deleted.any?
      files -= deleted
      return [] if files.empty?

      tracked = git("ls-files", "--", *files).to_s.lines.map(&:strip)
      untracked = files - tracked
      @log.out("fix", "REFUSED #{untracked.size} untracked files; commit them first") if untracked.any?
      return tracked if tracked.size <= MAX_FILES

      ranked = scan(tracked).by_file.keys
      admitted = (ranked + tracked).uniq.first(MAX_FILES)
      @log.out("fix", "INCONCLUSIVE #{tracked.size - MAX_FILES} files beyond the #{MAX_FILES}-file bound not reviewed")
      admitted
    end

    def repair(files, baseline)
      outcomes = files.each_slice(CHUNK).map { |chunk| ask(chunk, baseline, review: true) }
      previous = baseline.findings.size
      (MAX_PASSES - 1).times do |pass|
        current = scan(files)
        @log.out("fix", "pass #{pass + 1} leaves #{current.findings.size} findings")
        break if current.findings.empty? || current.findings.size >= previous

        previous = current.findings.size
        outcomes << ask(current.by_file.keys, current, review: false)
      end
      outcomes
    end

    def ask(chunk, scan, review:)
      findings = scan.findings.select { |f| chunk.include?(f.path) }
      instruction = if review
                      "Read every file in scope whole and apply the constitution: absolute rules, principles " \
                        "and the fix practice. Repair, refactor and redesign within scope; preserve behaviour."
                    else
                      "Repair the remaining findings within scope; preserve behaviour."
                    end
      task = "/fix\nscope: #{chunk.join(' ')}\nDetector findings (deterministic; confirm each):\n" \
             "#{findings.empty? ? 'none' : findings.join("\n")}\n#{instruction}\n" \
             "Verify with the run tool after your last change."
      outcome = @agent.call.run(task, scope: chunk.join(" "))
      @log.out("fix", "#{outcome.status} #{chunk.size} files: #{outcome.reason}")
      outcome
    end

    def report(files, outcomes)
      changed = git("diff", "--name-only", "--", *files).to_s.lines.map(&:strip)
      verified = verify unless changed.empty?
      remaining = scan(files)
      remaining.findings.each { |f| @log.out("law", f.to_s) }
      changed.each { |path| @log.out("fix", "changed #{path}") }
      @log.out("fix", git("diff", "--stat", "--", *files).to_s.lines.last.to_s.strip) unless changed.empty?

      worst = outcomes.map(&:status).find { |s| %w[REFUSED FAIL].include?(s) }
      return result(worst, "the model reported #{worst}") if worst
      return result("FAIL", "#{remaining.findings.size} findings remain") if remaining.findings.any?
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run") if changed.any? && !verified

      # A passing test run settles an unverified change, never an unfinished review.
      open = outcomes.find { |o| o.status == "INCONCLUSIVE" && !(verified && o.reason.end_with?(Verdict::UNVERIFIED)) }
      return result("INCONCLUSIVE", "a repair pass ended INCONCLUSIVE: #{open.reason}") if open

      result("PASS", changed.empty? ? "no findings, nothing changed" : "#{changed.size} files changed and verified")
    end

    def verify
      file, command = VERIFY.find { |f, _| File.exist?(File.join(@root, f)) }
      unless file
        @log.out("fix", "no test command found (looked for #{VERIFY.keys.join(', ')})")
        return nil
      end

      output = @tools.call("run", "command" => command)
      @log.out("fix", "verify #{command}: #{output.lines.first.to_s.strip}")
      @ledger.receipts.last&.passed_run?
    end

    def offline(baseline)
      baseline.findings.each { |f| @log.out("law", f.to_s) }
      result("INCONCLUSIVE", "no model configured; #{baseline.findings.size} findings listed, nothing repaired")
    end

    def scan(files) = Scan.new(files, root: @root).run

    def git(*args)
      out, status = Open3.capture2("git", "-C", @root, *args)
      status.success? ? out : nil
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
