# frozen_string_literal: true

require "digest"
require "open3"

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
      - Read the entire file with the read tool (whole file, not a slice).
      - Apply every applicable core law. Surface laws only if this artifact is that surface.
      - Transformations when useful: SPLIT, FLATTEN, DEFRAG, HOIST, MERGE, RELOCATE,
        DECOUPLE, RENAME, REORDER, SIMPLIFY, REFLOW, REMOVE.
      - DRY/KISS: delete second owners; prefer deletion over new layers. Law ids UPPER_SNAKE.
      - PRESERVE_FIRST. Smallest effective change. No write to constitution or law corpus
        unless the operator asked. Verify after last change. No PASS without receipts.
      - You have at most #{Agent::FIX_MAX_STEPS} tool calls. Do not list directories, run git status, or
        run the test suite; the verifier runs after you. Read the scope files, make
        the smallest edits, and answer.
      - If the scope already satisfies the laws, make no edit and report PASS with
        the evidence you observed.
      - Detector findings are seeds, not the ceiling. Review semantic architecture and perceptual artifacts.
      - Call council only for consequential semantic or perceptual redesign, not for routine
        cleanup or detector fixes. If the scope is clean, do not call council.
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
      return result("INCONCLUSIVE", "could not read the change set from git") if files.nil?

      files = admit(files)
      return result("REFUSED", "nothing restorable in scope") if files.empty?

      @log.out("fix", "scope #{files.size} files from #{source}")
      baseline = scan(files)
      @log.out("fix", "baseline #{baseline.findings.size} findings")
      return offline(baseline) unless @agent

      outcomes, remaining, converged = repair(files, baseline)
      report(files, outcomes, remaining, converged)
    end

    private

    def scope(args)
      return [Scan.files(@root, args), "arguments"] unless args.empty?

      changed = uncommitted
      return [nil, "uncommitted changes"] if changed.nil?
      return [changed, "uncommitted changes"] unless changed.empty?

      present = self.class.core_paths(@root)
      core = present.empty? ? [] : Scan.files(@root, present)
      return [core, "constitutional core"] unless core.empty?

      [[], "no constitutional core paths present"]
    end

    # nil when git could not be read; an unreadable change set is not an empty one.
    def uncommitted
      diff = git_lines("diff", "--name-only", "HEAD")
      fresh = git_lines("ls-files", "-o", "--exclude-standard")
      return nil unless diff && fresh

      (diff + fresh).uniq.sort
    end

    def admit(files)
      deleted = files.reject { |f| File.exist?(File.join(@root, f)) }
      fixtures = files.select { |path| path.start_with?(Scan::FIXTURE_DIR, "MASTER/#{Scan::FIXTURE_DIR}") }
      @log.out("fix", "left alone #{deleted.size} deleted files: #{deleted.join(' ')}") if deleted.any?
      @log.out("fix", "preserved #{fixtures.size} intentional detector fixtures") if fixtures.any?

      kept = files - deleted - fixtures
      # git ls-files with no paths lists the whole index, so an empty scope must not reach it.
      return [] if kept.empty?

      tracked = git_lines("ls-files", "--", *kept)
      unless tracked
        @log.out("fix", "could not read the index; refusing to guess which files are tracked")
        return []
      end

      untracked = kept - tracked
      @log.out("fix", "REFUSED #{untracked.size} untracked files; commit them first") if untracked.any?
      tracked
    end

    # A pass's scan is the next pass's baseline; the last one carries the
    # findings the report judges.
    def repair(files, baseline)
      outcomes = []
      product = product_scope?(files)
      current, converged = sweep(files, baseline, outcomes, product ? 1 : @max_passes)
      log_unconverged(product) unless converged
      [outcomes, current, product || converged]
    end

    # A clean pass, or a pass that changed nothing measurable, ends the sweep.
    def sweep(files, current, outcomes, passes)
      previous = measure(current)
      passes.times do |pass|
        current, swept = run_pass(pass, passes, files, current)
        outcomes.concat(swept)
        if clean_pass?(current, swept)
          @log.out("fix", "clean pass at #{pass + 1}; stop")
          return [current, true]
        end

        measured = measure(current)
        if measured == previous
          @log.out("fix", "plateau at pass #{pass + 1}")
          return [current, true]
        end

        previous = measured
      end
      [current, false]
    end

    # Product scope gets one pass because no test here can verify it.
    def log_unconverged(product)
      return @log.out("fix", "one pass for unverified product scope; no clean pass") if product

      @log.out("fix", "safety limit #{@max_passes} reached without plateau")
    end

    def product_scope?(files)
      files.any? { |path| PRODUCT_ROOTS.include?(path.split("/").first) }
    end

    def run_pass(index, passes, files, scanned)
      @log.out("fix", "pass #{index + 1}/#{passes} findings #{scanned.findings.size} files #{files.size}")
      outcomes = []
      files.each_slice(CHUNK) { |chunk| @tools.with_write_scope(chunk) { outcomes << ask(chunk, scanned) } }
      current = scan(files)
      @log.out("fix", "pass #{index + 1} after: findings #{current.findings.size}")
      [current, outcomes]
    end

    # A pass where every chunk reports PASS and no finding remains is done; a
    # further pass would only rewrite files that already satisfy the laws.
    def clean_pass?(scanned, outcomes)
      scanned.findings.empty? && !outcomes.empty? && outcomes.all? { |outcome| outcome.status == "PASS" }
    end

    # Equal diff statistics can conceal completely different source contents.
    def measure(scanned)
      identities = scanned.files.map do |path|
        full = File.join(@root, path)
        [path, File.file?(full) ? Digest::SHA256.file(full).hexdigest : nil]
      end
      { findings: scanned.findings.map(&:to_s).sort, identities: identities }
    end

    def ask(chunk, scanned)
      findings = scanned.findings.select { |f| chunk.include?(f.path) }
      task = "/fix\nscope files (touch each, whole file):\n#{chunk.map { |p| "- #{p}" }.join("\n")}\n" \
             "Detector findings (seeds only):\n#{findings.empty? ? 'none' : findings.join("\n")}\n" \
             "#{EXHAUSTIVE}"
      outcome = @agent.call.run(task, scope: chunk.join(" "))
      @log.out("fix", "#{outcome.status} #{chunk.size} files: #{outcome.reason}")
      outcome
    end

    def report(files, outcomes, remaining, converged)
      changed = git_lines("diff", "--name-only", "HEAD", "--", *files)
      @log.out("fix", "could not read the change set; nothing here is verified") if changed.nil?
      # A clean no-op needs no test run; an unreadable diff is not proof that nothing changed.
      verified = changed && (changed.empty? || verify(files))
      log_changes(changed || [], remaining, files)
      verdict(changed || [], verified, remaining, outcomes, converged)
    end

    def log_changes(changed, remaining, files)
      remaining.findings.each { |f| @log.out("law", f.to_s) }
      changed.each { |path| @log.out("fix", "changed #{path}") }
      return if changed.empty? || files.empty?

      stat = git("diff", "--stat", "--", *files).to_s.lines.last.to_s.strip
      @log.out("fix", stat) unless stat.empty?
    end

    def verdict(changed, verified, remaining, outcomes, converged)
      blocker = outcomes.map(&:status).find { |s| %w[REFUSED FAIL].include?(s) }
      return result(blocker, "the model reported #{blocker}") if blocker
      return result("FAIL", "#{remaining.findings.size} findings remain") if remaining.findings.any?
      return result("INCONCLUSIVE", "safety limit reached without plateau") unless converged
      return result("INCONCLUSIVE", "the change set could not be read; nothing here is verified") if verified.nil?
      return result("INCONCLUSIVE", "#{changed.size} files changed; no passing test run") unless verified
      return result("INCONCLUSIVE", "#{remaining.skipped.size} files not scanned") if remaining.skipped.any?

      # The tree is verified now, so a pass excused only for missing verification is not open.
      open = outcomes.find { |o| o.status == "INCONCLUSIVE" && !o.reason.end_with?(Verdict::UNVERIFIED) }
      return result("INCONCLUSIVE", "a repair pass ended INCONCLUSIVE: #{open.reason}") if open

      result("PASS", changed.empty? ? "no findings, nothing changed" : "#{changed.size} files changed and verified")
    end

    def verify(files)
      if files.any? { |path| PRODUCT_ROOTS.include?(path.split("/").first) }
        @log.out("fix", "no runtime-owned verification configured for this product scope")
        return false
      end

      file, entry = verification_for(files)
      unless file
        @log.out("fix", "no test command found (looked for #{VERIFY.keys.join(', ')})")
        return false
      end

      directory, argv = entry
      verified = @tools.run_verification(argv, directory: directory)
      @log.out("fix", "verify #{directory}: #{argv.join(' ')}: #{verified ? 'PASS' : 'FAIL'}")
      verified
    end

    # The changed files' own project owns the check that verifies them. Narrower
    # projects come first in VERIFY, and the root entry covers every path.
    def verification_for(files)
      present = VERIFY.select { |marker, _| File.file?(File.join(@root, marker)) }
      present.find do |_marker, (directory, _)|
        directory == "." || files.any? { |path| path.start_with?("#{directory}/") }
      end || present.first
    end

    def offline(baseline)
      baseline.findings.each { |f| @log.out("law", f.to_s) }
      result("INCONCLUSIVE", "no model configured; #{baseline.findings.size} findings listed, nothing repaired")
    end

    def scan(files) = Scan.new(files, root: @root).run

    def git(*args)
      out, status = Open3.capture2("git", "-C", @root, *args, err: File::NULL)
      status.success? ? out : nil
    end

    # One owner of git's line shape: nil when the command failed, never [].
    def git_lines(*args)
      git(*args)&.lines&.map(&:strip)&.reject(&:empty?)
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
