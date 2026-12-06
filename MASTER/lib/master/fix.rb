# frozen_string_literal: true

require "open3"
require "digest"

module Master
  # /fix: exhaustive constitutional adherence until plateau.
  class Fix
    DEFAULT_MAX_PASSES = 32
    CHUNK = 8
    CORE_PATHS = %w[
      MASTER
      constitution.yml laws.yml REFERENCE.yml
      AGENTS.md CORE.md README.md Rakefile
      lib bin test
    ].freeze
    PRODUCT_ROOTS = %w[RAILS OPENBSD STUDIO BIZ].freeze
    VERIFY = {
      "MASTER/Rakefile" => ["MASTER", %w[rake test]],
      "Rakefile" => [".", %w[rake test]],
      "bin/rails" => [".", %w[bin/rails test]],
      ".rspec" => [".", %w[bundle exec rspec]]
    }.freeze

    EXHAUSTIVE = <<~TEXT.freeze
      /fix is exhaustive and ultra-aggressive. Not polite cleanup. Not findings-only.

      FOR EVERY FILE IN SCOPE (listed below):
      - Read the entire file with the read tool (whole file, not a slice); read the final version again after editing.
      - Apply every applicable core law. Surface laws only if this artifact is that surface.
      - Use the craft_sources mappings to review Ruby/Rails, prose, typography and design as applicable.
        Distinguish evidence of a violation from a stylistic preference; verify the affected behavior.
      - Transformations when useful: SPLIT, FLATTEN, DEFRAG, HOIST, MERGE, RELOCATE,
        DECOUPLE, RENAME, REORDER, SIMPLIFY, REFLOW, REMOVE.
      - SEAMLESS_INTEGRATION: inspect the natural owner, callers, tests and adjacent idioms.
        Integrate repairs into the existing structure; remove redundant shims and branches.
        Compare the final diff in context; preserve deliberate design and behavior.
      - DRY/KISS: delete second owners; prefer deletion over new layers. Law ids UPPER_SNAKE.
      - PRESERVE_FIRST. Smallest effective change. No write to constitution or law corpus
        unless the operator asked. Verify after last change. No PASS without receipts.
      - Detector findings are seeds, not the ceiling. Review semantic architecture and perceptual artifacts.
      - Call council for consequential semantic or perceptual redesign; select and synthesize its proposals.
      - Never claim independent council or perceptual proof that did not occur.
    TEXT

    # The core paths this checkout actually has; both /fix and /check scope from here.
    def self.core_paths(root) = CORE_PATHS.select { |path| File.exist?(File.join(root, path)) }

    def initialize(root:, tools:, ledger:, agent: nil, log: Log, max_passes: DEFAULT_MAX_PASSES)
      @root = root
      @tools = tools
      @ledger = ledger
      @agent = agent
      @log = log
      @max_passes = Integer(max_passes)
      raise ArgumentError, "max_passes must be positive" unless @max_passes.positive?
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

      outcomes, converged = repair(files, baseline)
      report(files, outcomes, converged)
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

      fixtures = files.select { |path| path.start_with?(Scan::FIXTURE_DIR, "MASTER/#{Scan::FIXTURE_DIR}") }
      @log.out("fix", "preserved #{fixtures.size} intentional detector fixtures") if fixtures.any?
      files -= fixtures
      return [] if files.empty?

      tracked = git("ls-files", "--", *files).to_s.lines.map(&:strip)
      untracked = files - tracked
      @log.out("fix", "REFUSED #{untracked.size} untracked files; commit them first") if untracked.any?
      tracked
    end

    def repair(files, baseline)
      outcomes = []
      previous = measure(baseline)

      @max_passes.times do |pass|
        current = pass.zero? ? baseline : scan(files)
        @log.out("fix", "pass #{pass + 1}/#{@max_passes} findings #{current.findings.size} files #{files.size}")

        files.each_slice(CHUNK) do |chunk|
          @tools.with_write_scope(chunk) { outcomes << ask(chunk, current) }
        end

        measured = measure(scan(files))
        @log.out("fix", "pass #{pass + 1} after: findings #{measured[:findings].size}")
        if plateau?(measured, previous)
          @log.out("fix", "plateau at pass #{pass + 1}")
          return [outcomes, true]
        end

        previous = measured
      end

      @log.out("fix", "safety limit #{@max_passes} reached without plateau")
      [outcomes, false]
    end

    # Equal diff statistics can conceal completely different source contents.
    def measure(scan)
      identities = scan.files.map do |path|
        full = File.join(@root, path)
        [path, File.file?(full) ? Digest::SHA256.file(full).hexdigest : nil]
      end
      { findings: scan.findings.map(&:to_s).sort, identities: identities }
    end

    def plateau?(measured, previous) = measured == previous

    def ask(chunk, scan)
      findings = scan.findings.select { |f| chunk.include?(f.path) }
      task = "/fix\nscope files (touch each, whole file):\n#{chunk.map { |p| "- #{p}" }.join("\n")}\n" \
             "Detector findings (seeds only):\n#{findings.empty? ? 'none' : findings.join("\n")}\n" \
             "#{EXHAUSTIVE}"
      first = @ledger.receipts.size
      outcome = @agent.call.run(task, scope: chunk.join(" "))
      outcome = review_coverage(chunk, outcome, @ledger.since(first))
      @log.out("fix", "#{outcome.status} #{chunk.size} files: #{outcome.reason}")
      outcome
    end

    # A model's review claim cannot establish that it saw the final bytes.
    def review_coverage(chunk, outcome, evidence)
      return outcome unless %w[PASS INCONCLUSIVE].include?(outcome.status)

      reads = evidence.receipts.select { |r| r.tool == "read" && r.ok }
      missing = chunk.reject do |path|
        full = File.join(@root, path)
        File.file?(full) && reads.any? { |r| r.target == path && r.before == Digest::SHA256.file(full).hexdigest }
      end
      return outcome if missing.empty?

      result("INCONCLUSIVE", "final content not read: #{missing.join(', ')}")
    end

    def report(files, outcomes, converged)
      changed = git("diff", "--name-only", "HEAD", "--", *files).to_s.lines.map(&:strip)
      verified = verify(files)
      remaining = scan(files)
      log_changes(changed, remaining, files)
      verdict(changed, verified, remaining, outcomes, converged)
    end

    def log_changes(changed, remaining, files)
      remaining.findings.each { |f| @log.out("law", f.to_s) }
      changed.each { |path| @log.out("fix", "changed #{path}") }
      @log.out("fix", git("diff", "--stat", "--", *files).to_s.lines.last.to_s.strip) unless changed.empty?
    end

    def verdict(changed, verified, remaining, outcomes, converged)
      worst = outcomes.map(&:status).find { |s| %w[REFUSED FAIL].include?(s) }
      return result(worst, "the model reported #{worst}") if worst
      return result("FAIL", "#{remaining.findings.size} findings remain") if remaining.findings.any?
      return result("INCONCLUSIVE", "safety limit reached without plateau") unless converged
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run") unless verified
      return result("INCONCLUSIVE", "#{remaining.skipped.size} files not scanned") if remaining.skipped.any?

      surfaces = remaining.files.select { |path| perceptual?(path) }
      return result("INCONCLUSIVE", "rendered or listening evidence unavailable for #{surfaces.join(', ')}") if surfaces.any?

      open = outcomes.find { |o| o.status == "INCONCLUSIVE" && !(verified && o.reason.end_with?(Verdict::UNVERIFIED)) }
      return result("INCONCLUSIVE", "a repair pass ended INCONCLUSIVE: #{open.reason}") if open

      result("PASS", changed.empty? ? "no findings, nothing changed" : "#{changed.size} files changed and verified")
    end

    def perceptual?(path)
      path.match?(/\.(?:html?|erb|haml|slim|css|scss|sass|svg|wav|mp3|ogg|flac|mp4|webm)\z/i)
    end

    def verify(files)
      if files.any? { |path| PRODUCT_ROOTS.include?(path.split("/").first) }
        @log.out("fix", "no runtime-owned verification configured for this product scope")
        return false
      end

      file, entry = VERIFY.find { |f, _| File.file?(File.join(@root, f)) }
      unless file
        @log.out("fix", "no test command found (looked for #{VERIFY.keys.join(', ')})")
        return false
      end

      directory, argv = entry
      verified = @tools.run_verification(argv, directory: directory)
      @log.out("fix", "verify #{directory}: #{argv.join(' ')}: #{verified ? 'PASS' : 'FAIL'}")
      verified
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
