# frozen_string_literal: true

require "open3"

module Master
  # /fix: exhaustive constitutional adherence until plateau.
  class Fix
    MAX_PASSES = 8
    CHUNK = 8
    CORE_PATHS = %w[
      MASTER
      constitution.yml laws.yml REFERENCE.yml
      AGENTS.md CORE.md README.md Rakefile
      lib bin test
    ].freeze
    VERIFY = {
      "MASTER/Rakefile" => "cd MASTER && rake test",
      "Rakefile" => "rake test",
      "bin/rails" => "bin/rails test",
      ".rspec" => "bundle exec rspec"
    }.freeze

    EXHAUSTIVE = <<~TEXT.freeze
      /fix is exhaustive and ultra-aggressive. Not polite cleanup. Not findings-only.

      FOR EVERY FILE IN SCOPE (listed below):
      - Read the entire file with the read tool (whole file, not a slice).
      - Apply every applicable core law. Surface laws only if this artifact is that surface.
      - Transformations when useful: SPLIT, FLATTEN, DEFRAG, HOIST, MERGE, RELOCATE,
        DECOUPLE, RENAME, REORDER, SIMPLIFY, REFLOW, REMOVE.
      - DRY/KISS: delete second owners; prefer deletion over new layers. Law ids UPPER_SNAKE.
      - PRESERVE_FIRST. Smallest effective change. No write to constitution or law corpus
        unless the operator asked. Verify after last change. No PASS without receipts.
      - Detector findings are seeds, not the ceiling.
    TEXT

    # The core paths this checkout actually has; both /fix and /check scope from here.
    def self.core_paths(root) = CORE_PATHS.select { |path| File.exist?(File.join(root, path)) }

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

      present = self.class.core_paths(@root)
      core = present.empty? ? [] : Scan.files(@root, present)
      return [core, "constitutional core"] unless core.empty?

      [[], "no constitutional core paths present"]
    end

    def admit(files)
      deleted = files.reject { |f| File.exist?(File.join(@root, f)) }
      @log.out("fix", "left alone #{deleted.size} deleted files: #{deleted.join(' ')}") if deleted.any?
      files -= deleted
      return [] if files.empty?

      tracked = git("ls-files", "--", *files).to_s.lines.map(&:strip)
      untracked = files - tracked
      @log.out("fix", "REFUSED #{untracked.size} untracked files; commit them first") if untracked.any?
      tracked
    end

    def repair(files, baseline)
      outcomes = []
      previous = measure(baseline)

      MAX_PASSES.times do |pass|
        current = pass.zero? ? baseline : scan(files)
        @log.out("fix", "pass #{pass + 1}/#{MAX_PASSES} findings #{current.findings.size} files #{files.size}")

        files.each_slice(CHUNK) { |chunk| outcomes << ask(chunk, current) }

        measured = measure(scan(files))
        @log.out("fix", "pass #{pass + 1} after: findings #{measured[:findings]}")
        if pass.positive? && plateau?(measured, previous)
          @log.out("fix", "plateau at pass #{pass + 1}")
          break
        end

        previous = measured
      end

      outcomes
    end

    # What a pass is compared on: the findings it can see and the diff it made.
    def measure(scan) = { findings: scan.findings.size, stat: diff_stat(scan.files) }

    # No repair this pass could see: findings did not fall and the diff did not move.
    def plateau?(measured, previous) = measured[:findings] >= previous[:findings] && measured[:stat] == previous[:stat]

    def ask(chunk, scan)
      findings = scan.findings.select { |f| chunk.include?(f.path) }
      task = "/fix\nscope files (touch each, whole file):\n#{chunk.map { |p| "- #{p}" }.join("\n")}\n" \
             "Detector findings (seeds only):\n#{findings.empty? ? 'none' : findings.join("\n")}\n" \
             "#{EXHAUSTIVE}"
      outcome = @agent.call.run(task, scope: chunk.join(" "))
      @log.out("fix", "#{outcome.status} #{chunk.size} files: #{outcome.reason}")
      outcome
    end

    def diff_stat(files) = git("diff", "--stat", "--", *files).to_s.strip

    def report(files, outcomes)
      changed = git("diff", "--name-only", "--", *files).to_s.lines.map(&:strip)
      verified = verify unless changed.empty?
      remaining = scan(files)
      log_changes(changed, remaining, files)
      verdict(changed, verified, remaining, outcomes)
    end

    def log_changes(changed, remaining, files)
      remaining.findings.each { |f| @log.out("law", f.to_s) }
      changed.each { |path| @log.out("fix", "changed #{path}") }
      @log.out("fix", git("diff", "--stat", "--", *files).to_s.lines.last.to_s.strip) unless changed.empty?
    end

    def verdict(changed, verified, remaining, outcomes)
      worst = outcomes.map(&:status).find { |s| %w[REFUSED FAIL].include?(s) }
      return result(worst, "the model reported #{worst}") if worst
      return result("FAIL", "#{remaining.findings.size} findings remain") if remaining.findings.any?
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run") if changed.any? && !verified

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
