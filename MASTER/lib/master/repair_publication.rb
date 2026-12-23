# frozen_string_literal: true

require "tmpdir"
require "open3"
require "digest"

module Master
  # Keep the journal's base and the operator's index intact across missions.
  class RepairPublication
    Error = Class.new(StandardError)
    ORIGIN = %r{\A(?:https://github\.com/|git@github\.com:)anon987654321/pub6(?:\.git)?\z}

    MAX_INTEGRATIONS = 3

    # retest proves the integrated tree after origin moved; gap names the review
    # a tested repair still lacks.
    def initialize(root, journal, ledger, retest: nil, gap: nil)
      @root = root
      @journal = journal
      @ledger = ledger
      @retest = retest
      @gap = gap
      @head = journal.state.fetch("head")
      @ref = "refs/heads/main"
    end

    def publish
      return if @ledger.latest_writes.empty?
      return unless git("remote").lines.map(&:strip).include?("origin")
      return unless ORIGIN.match?(git("remote", "get-url", "--push", "--all", "origin"))
      raise Error, "origin fetch URL differs" unless ORIGIN.match?(git("remote", "get-url", "--all", "origin"))

      push_snapshot
    end

    private

    def push_snapshot
      raise Error, "checkout advanced" unless git("rev-parse", "HEAD") == @head
      raise Error, "expected main checkout" unless git("symbolic-ref", "HEAD") == "refs/heads/main"

      integrate_origin
      tree = snapshot
      return if tree == git("rev-parse", "#{@head}^{tree}")

      owner = @ledger.latest_writes.first.target.split("/").first
      commit = git("commit-tree", tree, "-p", @head, "-m", message(owner))
      git("update-ref", @ref, commit, @head)
      advance_index(commit)
      @ledger.record(tool: "git_commit", target: @ref, ok: true, output: commit)
      git("push", "origin", "#{commit}:#{@ref}")
      raise Error, "remote main unconfirmed" unless remote_tip(@ref) == commit

      @ledger.record(tool: "git_push", target: @ref, ok: true, output: commit)
      "#{@ref} #{commit}"
    end

    def message(owner)
      return "Apply verified #{owner} repairs" unless @gap

      "Apply tested #{owner} repairs\n\nChecks pass and no finding remains. Review still open: #{@gap}"
    end

    # Move only the paths this commit changes. A foreign staged path keeps its
    # index entry, and the working tree already holds the verified bytes.
    def advance_index(commit)
      changed = git("diff-tree", "--no-commit-id", "--name-only", "-r", @head, commit).lines.map(&:strip)
      changed.each do |path|
        mode, type, oid = git("ls-tree", commit, "--", path).split
        if type.nil?
          git("update-index", "--force-remove", "--", path)
        elsif type == "blob"
          git("update-index", "--cacheinfo", mode, oid, path)
        else
          raise Error, "unsupported published path #{path}"
        end
      end
    end

    # Another session may publish while this one repairs. Take its commits by
    # fast-forward when they touch none of the same files, prove the combined
    # tree, and look again. Anything else needs a person.
    def integrate_origin
      MAX_INTEGRATIONS.times do
        git("fetch", "--no-tags", "origin", "refs/heads/main")
        upstream = git("rev-parse", "FETCH_HEAD")
        raise Error, "origin/main moved during fetch" unless remote_tip("refs/heads/main") == upstream
        return if upstream == @head

        fast_forward(upstream)
        raise Error, "tests fail after integrating origin/main #{upstream[0, 7]}" unless @retest&.call
      end
      raise Error, "origin/main kept advancing through #{MAX_INTEGRATIONS} integrations"
    end

    def fast_forward(upstream)
      raise Error, "local main holds unpublished commits" unless git("merge-base", @head, upstream) == @head

      incoming = git("diff", "--name-only", "--no-renames", "-z", @head, upstream).split("\0")
      shared = incoming & @ledger.latest_writes.map(&:target)
      raise Error, "origin/main changed the same files: #{shared.join(', ')}" if shared.any?

      git("merge", "--ff-only", "--quiet", upstream)
      @head = upstream
      @ledger.record(tool: "git_integrate", target: @ref, ok: true, output: upstream)
    end

    def remote_tip(ref)
      git("ls-remote", "--refs", "origin", ref).split.first
    end

    def snapshot
      Dir.mktmpdir do |dir|
        index = { "GIT_INDEX_FILE" => File.join(dir, "index") }
        git("read-tree", @head, env: index)
        @ledger.latest_writes.each { |write| stage(write, index) }
        git("write-tree", env: index)
      end
    end

    def stage(write, index)
      path = write.target
      before = @journal.state.fetch("identities").fetch(path)
      mode, type, oid = git("ls-tree", @head, "--", path).split
      raise Error, "unsupported path #{path}" unless type == "blob" && %w[100644 100755].include?(mode)
      raise Error, "pre-existing edits in #{path}" unless Digest::SHA256.hexdigest(blob(oid)) == before

      file = File.join(@root, path)
      if write.after.nil?
        raise Error, "removed file reappeared: #{path}" if File.exist?(file) || File.symlink?(file)

        return git("update-index", "--force-remove", "--", path, env: index)
      end

      raise Error, "unsafe path #{path}" unless File.realpath(file) == file && File.file?(file)
      bytes = File.binread(file)
      raise Error, "unverified bytes in #{path}" unless Digest::SHA256.hexdigest(bytes) == write.after

      object = git("hash-object", "-w", "--stdin", input: bytes)
      git("update-index", "--cacheinfo", mode, object, path, env: index)
    end

    def blob(oid)
      git("cat-file", "blob", oid, raw: true)
    end

    def git(*args, env: {}, input: "", raw: false)
      settings = { "GIT_TERMINAL_PROMPT" => "0", "GIT_LITERAL_PATHSPECS" => "1" }
      output, _, status = Open3.capture3(settings.merge(env), "git", *args, chdir: @root, stdin_data: input, binmode: true)
      raise Error, "git #{args.first} failed (#{status.exitstatus}) for #{@ref}" unless status.success?

      raw ? output : output.chomp
    end
  end
end
