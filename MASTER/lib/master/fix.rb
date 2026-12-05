# frozen_string_literal: true

require "open3"

module Master
  # /fix: exhaustive constitutional adherence until plateau.
  # Every tracked file in scope is read whole and considered for repair — not only
  # files with detector hits. Git is the transaction log.
  class Fix
    MAX_PASSES = 8
    CHUNK = 8
    CORE_PATHS = %w[
      MASTER
      constitution.yml AGENTS.md CORE.md DESIGN.md README.md Rakefile
      lib bin test
    ].freeze
    VERIFY = {
      "MASTER/Rakefile" => "rake -f MASTER/Rakefile test",
      "Rakefile" => "rake test",
      "bin/rails" => "bin/rails test",
      ".rspec" => "bundle exec rspec"
    }.freeze

    # Transformations (constitution order): apply when they raise adherence.
    EXHAUSTIVE = <<~TEXT.freeze
      /fix is exhaustive and ultra-aggressive. Not polite cleanup. Not findings-only.

      FOR EVERY FILE IN SCOPE (listed below):
      - Read the entire file with the read tool (whole file, not a slice).
      - Parse and understand it line by line.
      - Apply every applicable core law. Surface laws only if this artifact is that surface.
      - Use the transformation order when it helps: SPLIT, FLATTEN, DEFRAG, HOIST, MERGE,
        RELOCATE, DECOUPLE, RENAME, REORDER, SIMPLIFY, REFLOW, REMOVE.
      - DRY up and KISS up: delete second owners, collapse duplication, prefer deletion
        and merge over new layers. Rename for truth. Reflow for clarity. Decouple false joins.
      - Preserve behaviour and public contracts (PRESERVE_FIRST). Smallest effective change
        per edit; many edits across the pass are expected when each earns its place.
      - Skip only what is already excellent under the laws; say so briefly with evidence.

      Loop for this scope until plateau: measure → attack worst debt → patch → re-measure.
      Detector findings below are seeds, not the ceiling — absence of a detector hit does
      not mean the file is done.

      Verify with the run tool after the last change in this turn. No PASS without receipts.
      Do not write constitution.yml or the law corpus unless the operator explicitly asked.
    TEXT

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

    # Every pass revisits every file in scope. Stop at plateau: findings and diff unchanged.
    def repair(files, baseline)
      outcomes = []
      previous_findings = baseline.findings.size
      previous_stat = diff_stat(files)

      MAX_PASSES.times do |pass|
        current = pass.zero? ? baseline : scan(files)
        @log.out("fix", "pass #{pass + 1}/#{MAX_PASSES} findings #{current.findings.size} files #{files.size}")

        files.each_slice(CHUNK) do |chunk|
          outcomes << ask(chunk, current)
        end

        current = scan(files)
        stat = diff_stat(files)
        @log.out("fix", "pass #{pass + 1} after: findings #{current.findings.size}")

        if pass.positive? && current.findings.size >= previous_findings && stat == previous_stat
          @log.out("fix", "plateau at pass #{pass + 1}")
          break
        end

        previous_findings = current.findings.size
        previous_stat = stat
      end

      outcomes
    end

    def ask(chunk, scan)
      findings = scan.findings.select { |f| chunk.include?(f.path) }
      task = "/fix\nscope files (touch each, whole file):\n#{chunk.map { |p| "- #{p}" }.join("\n")}\n" \
             "Detector findings (seeds only):\n#{findings.empty? ? 'none' : findings.join("\n")}\n" \
             "#{EXHAUSTIVE}"
      outcome = @agent.call.run(task, scope: chunk.join(" "))
      @log.out("fix", "#{outcome.status} #{chunk.size} files: #{outcome.reason}")
      outcome
    end

    def diff_stat(files)
      git("diff", "--stat", "--", *files).to_s.strip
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
