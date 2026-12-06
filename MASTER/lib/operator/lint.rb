# frozen_string_literal: true

require "fix/change_scope"
require "fix/method_debt"
require "fix/scan/source_override"
require_relative "self_findings"

module Operator

  # The checkout's git, quiet on stderr: a path git does not hold is an answer here.
  LintRepo = Data.define(:root) do
    def git(*args) = Master::Io::Exec.capture2("git", "-C", root, *args, err: File::NULL)

    def relative(path) = File.expand_path(path).delete_prefix("#{root}/")

    # The text at +revision+ ("" for the index), or nil where git holds none.
    def blob(revision, path)
      out, status = git("show", "#{revision}:#{relative(path)}")
      status.success? ? out : nil
    end
  end

  # `bin/operator lint`: the house rules over the files a change touched. Paths
  # given are scanned as named; with none, the files the diff names are.
  # --staged judges what the commit will hold, and --changed-lines only what
  # the diff changed; each is explained where it is read below.
  class Lint
    BASE = "HEAD"

    # +root+ is the git checkout; +scanner+ answers scan(path, depth:).
    def initialize(root:, scanner:, staged: false, changed_only: false)
      @repo = LintRepo.new(root:)
      @scanner = scanner
      @staged = staged
      @changed_only = changed_only
      @diff_base = staged ? "--cached" : BASE
    end

    # Absolute paths of the files to judge: +paths+ as named, directories walked,
    # or with none, every file the diff names that the scan can read.
    def targets(paths = [])
      return named(paths) unless paths.empty?

      out, = @repo.git("diff", "--name-only", "--diff-filter=d", @diff_base)
      out.lines.map { |line| File.join(@repo.root, line.chomp) }.select { |path| @staged || File.file?(path) }
    end

    # [[path, finding], ...] for +files+, each finding kept as the mode says.
    # Generated and vendored files (db/schema.rb, precompiled assets) are not
    # judged: SelfFindings::THIRD_PARTY and its generated face bundles are the
    # lists of code nobody typed (a rebuilt face.modules.bundle.js was refused).
    def findings(files)
      files.reject { |path| SelfFindings.generated?(path) }.flat_map do |path|
        source = staged_source(path)
        rows = scan(path, source)
        rows = in_diff(path, rows, source:) if @changed_only
        (rows + guarded(path, source)).map { |finding| [path, finding] }
      end
    end

    private

    def named(paths)
      expanded = paths.flat_map do |target|
        target = File.expand_path(target)
        File.directory?(target) ? Dir.glob(File.join(target, "**/*")) : [target]
      end
      expanded.select { |path| File.file?(path) || (@staged && staged_source(path)) }
    end

    # With --staged the text judged is the staged blob, never the working-tree
    # file, because the line ranges come from the index's diff: in a shared
    # checkout another session's unstaged edits to the same file shifted every
    # line and leaked its findings into this commit. The blob is scanned under
    # the real path (Fix::Scan::SourceOverride), so path guards still apply.
    def staged_source(path)
      return unless @staged

      @staged_sources ||= {}
      @staged_sources.fetch(path) { @staged_sources[path] = @repo.blob("", path) }
    end

    # soul.yml, laws.yml, models.yml and the other guarded files must pass ConfigurationGuard whatever
    # lines changed: soul.yml carried fields its own validator refuses, unnoticed, for weeks.
    def guarded(path, source)
      return [] unless Master::ConfigurationGuard.kind_for(path)

      reason = Master::ConfigurationGuard.validate(path:, content: source || File.read(path, encoding: "UTF-8"))
      reason ? [{ line: 1, message: reason }] : []
    end

    def scan(path, source)
      result = if source
                 Master::Fix::Scan::SourceOverride.with(path => source) { @scanner.scan(path, depth: :deep) }
               else
                 @scanner.scan(path, depth: :deep)
               end
      result.ok? ? Array(result.value!) : []
    end

    # --changed-lines keeps what the diff changed, read through Fix::ChangeScope as
    # /fix's own per-fix checks read it. A finding on a `def` line counts when the
    # diff touches that method and the method is worse than at HEAD
    # (Fix::MethodDebt). Any other finding counts when its line changed and the file
    # now holds more findings of its kind than at HEAD: editing one word of a line
    # that was already 596 characters long once demanded the whole line be rebuilt.
    def in_diff(path, rows, source:)
      scope = scope_of(path, source)
      text = source || File.read(path, encoding: "UTF-8")
      grown = grown_kinds(path, rows)

      methods = methods_of(path, text)
      rows.select do |finding|
        method = methods[finding[:line].to_i]
        next scope.covers?(finding) && grown.include?(kind_of(finding)) unless method

        scope.touches?(method.range) && method_debt(path, text).worse?(finding)
      end
    end

    # The kinds of finding (law and message, numbers aside) the file holds more of than at HEAD.
    def grown_kinds(path, rows)
      before = base_findings(path).map { |finding| kind_of(finding) }.tally
      rows.map { |finding| kind_of(finding) }.tally.select { |kind, count| count > before.fetch(kind, 0) }.keys
    end

    def kind_of(finding)
      law = (finding[:law] || finding["law"]).to_s
      [law, (finding[:message] || finding["message"]).to_s.gsub(/\d+(?:\.\d+)?/, "#")]
    end

    def methods_of(path, text)
      Master.language_for(path) == "ruby" ? Master::Fix::MethodDebt.methods_by_line(text) : {}
    end

    # HEAD's findings, scanned under the same path, for the comparison MethodDebt
    # makes, once a file. A file new since HEAD has none.
    def method_debt(path, text)
      @debts ||= {}

      @debts[path] ||= Master::Fix::MethodDebt.new(source: text, base_source: base_source(path),
                                                   base_findings: base_findings(path))
    end

    def base_source(path) = @repo.blob(BASE, path).to_s

    def base_findings(path)
      @base_findings ||= {}
      @base_findings.fetch(path) do
        text = base_source(path)
        @base_findings[path] = text.empty? ? [] : scan(path, text)
      end
    end

    # A path the diff does not name is unchanged, unless git does not hold it at
    # the base: then every line of it is new.
    def scope_of(path, source)
      @scopes ||= Master::Fix::ChangeScope.from_diff(@repo.git("diff", "-U0", @diff_base).first)

      @scopes.fetch(@repo.relative(path)) do
        held = !@repo.blob(@staged ? "" : BASE, path).nil?
        Master::Fix::ChangeScope.between("", held ? "" : (source || File.read(path)))
      end
    end
  end
end
