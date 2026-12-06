# frozen_string_literal: true

require_relative "process_runner"
require "digest"
require "fileutils"
require "shellwords"
require "tempfile"

module Master
  # The only way the model touches the world. Every call leaves a receipt.
  class Tools
    Denied = Class.new(StandardError)

    MAX_LIST_ENTRIES = 200
    DEFAULT_LIST_DEPTH = 4
    MAX_LIST_DEPTH = 8
    MAX_SEARCH_HITS = 200
    MAX_TEXT_BYTES = 1_000_000

    # Normative files: only on explicit operator request (PRESERVE_FIRST / ONE_OWNER).
    DEFAULT_PROTECT = %w[
      constitution.yml
      MASTER/constitution.yml
      laws.yml
      MASTER/laws.yml
      REFERENCE.yml
      MASTER/REFERENCE.yml
      *Constitution::ENTRY_PATHS
    ].freeze

    DESTRUCTIVE = %r{
      \brm\s+-\S*[rRf] | \bgit\s+(push|reset\s+--hard|clean|rebase|filter-branch|update-ref|restore) |
      \bgit\s+checkout\s+(--|\.) | \bmkfs | \bdd\s | \bch(mod|own)\s+-R | \b(doas|sudo|su)\s |
      \bshred\b | \btruncate\b | >\s*/dev/(?!null)
    }x
    AUTO = %r{\A\s*(ls|cat|head|tail|wc|grep|rg|stat|git\s+(status|diff|log|show|ls-files|blame)|
      ruby\s+-w?c\s|sh\s+-n\s|zsh\s+-n\s|(bundle\s+exec\s+)?rake\s+test\b|bin/rails\s+test\b|
      (bundle\s+exec\s+)?rspec\b|(bundle\s+exec\s+)?rubocop\b)}x
    SHELL_META = /[;&|><`$\n\r]|-delete\b|-exec\b/
    GRACE = ProcessRunner::GRACE

    def self.spec(name, description, required = [], **props)
      properties = props.transform_values { |desc| { type: "string", description: desc } }
      { name: name, description: description,
        parameters: { type: "object", properties: properties, required: required.map(&:to_s) } }
    end

    SPECS = [
      spec("read", "Read a whole text file.", [:path], path: "path relative to the project root"),
      spec("write", "Create or replace a file with the given content.", %i[path content],
           path: "path relative to the project root", content: "complete new file content"),
      spec("edit", "Replace one exact, unique passage in a file.", %i[path old new],
           path: "path relative to the project root", old: "exact existing text, unique in the file",
           new: "replacement text"),
      spec("list",
           "List a directory as a bounded tree (dirs first). Optional glob flattens matches.",
           [],
           path: "directory, default the root",
           pattern: "optional glob; when set, list matching paths flat",
           depth: "max directory depth for the tree (default 4, max 8)"),
      spec("search", "Search file contents with a Ruby regular expression.", [:pattern],
           pattern: "regular expression", path: "directory, default the root"),
      spec("run", "Run a shell command in the project root and return exit status and output.", [:command],
           command: "shell command")
    ].freeze

    def initialize(root:, ledger:, protect: DEFAULT_PROTECT, confirm: ->(_cmd) { false }, timeout: 300)
      @root = File.realpath(root)
      @ledger = ledger
      @protect = protect
      @confirm = confirm
      @timeout = timeout
    end

    def call(name, args)
      raise Denied, "unknown tool #{name}" unless SPECS.any? { |s| s[:name] == name }

      public_send("tool_#{name}", args.transform_keys(&:to_s))
    rescue Denied, KeyError, SystemCallError, RegexpError => e
      @ledger.record(tool: name, target: args["path"] || args[:path] || name, ok: false)
      "error: #{e.message}"
    end

    # Repair writes are restricted to the admitted files, not model promises.
    def with_write_scope(paths)
      previous = @write_scope
      @write_scope = paths.map { |path| resolve(path) }.freeze
      yield
    ensure
      @write_scope = previous
    end

    def tool_read(args)
      path = resolve(args.fetch("path"))
      text = File.read(path, encoding: "UTF-8")
      raise Denied, "not valid UTF-8: #{relative(path)}" unless text.valid_encoding?

      receipt("read", path, before: sha(text))
      text
    end

    def tool_write(args)
      path = writable(args.fetch("path"))
      before = File.exist?(path) ? sha(File.binread(path)) : nil
      content = args.fetch("content")
      if before.nil? && (violation = Constitution.automation_violation(relative(path), content))
        raise Denied, violation
      end
      FileUtils.mkdir_p(File.dirname(path))
      replace_file(path, content)
      receipt("write", path, before: before, after: sha(content))
      "wrote #{relative(path)} (#{content.lines.size} lines)"
    end

    def tool_edit(args)
      path = writable(args.fetch("path"))
      text = File.read(path, encoding: "UTF-8")
      old = args.fetch("old")
      count = old.empty? ? 0 : text.scan(old).size
      raise Denied, "old text occurs #{count} times in #{relative(path)}; it must occur exactly once" unless count == 1

      updated = text.sub(old) { args.fetch("new") }
      replace_file(path, updated)
      receipt("edit", path, before: sha(text), after: sha(updated))
      "edited #{relative(path)}"
    end

    def tool_list(args)
      base = resolve(args.fetch("path", "."))
      receipt("list", base)
      pattern = args["pattern"]
      if pattern && !pattern.strip.empty? && pattern != "**/*"
        return list_flat(base, pattern)
      end

      depth = args.fetch("depth", DEFAULT_LIST_DEPTH.to_s).to_i
      depth = DEFAULT_LIST_DEPTH if depth < 1
      depth = MAX_LIST_DEPTH if depth > MAX_LIST_DEPTH
      list_tree(base, depth)
    end

    def tool_search(args)
      regex = Regexp.new(args.fetch("pattern"))
      base = resolve(args.fetch("path", "."))
      hits = []
      text_files(base).each do |file|
        break if hits.size >= MAX_SEARCH_HITS

        File.foreach(file, encoding: "UTF-8").with_index(1) do |line, n|
          break if hits.size >= MAX_SEARCH_HITS

          hits << "#{relative(file)}:#{n}: #{line.strip}" if line.valid_encoding? && regex.match?(line)
        end
      end
      receipt("search", base)
      return "no matches" if hits.empty?

      extra = hits.size >= MAX_SEARCH_HITS ? "\n… truncated at #{MAX_SEARCH_HITS} hits" : ""
      hits.join("\n") + extra
    end

    # Only runtime-owned verification calls this entrypoint; it is not a model tool.
    def run_verification(argv, directory: ".")
      cwd = resolve(directory)
      output, status = capture(argv, cwd: cwd)
      @ledger.record(tool: "run", target: "#{directory}: #{argv.shelljoin}", ok: status.zero?, exit: status, output: output)
      status.zero?
    rescue Denied, SystemCallError => e
      @ledger.record(tool: "run", target: "#{directory}: #{argv.shelljoin}", ok: false, output: e.message)
      false
    end

    def tool_run(args)
      cmd = args.fetch("command").to_s
      enforce_automation_command(cmd)
      raise Denied, "destructive command refused: #{cmd}" if DESTRUCTIVE.match?(cmd)
      argv = repair_command(cmd) if @write_scope
      raise Denied, "operator did not approve: #{cmd}" unless argv || auto?(cmd) || @confirm.call(cmd)

      output, status = capture(argv || ["zsh", "-c", cmd])
      @ledger.record(tool: "run", target: cmd, ok: status.zero?, exit: status, output: output)
      "exit #{status}\n#{output}"
    end

    def enforce_automation_command(cmd)
      # Catch direct interpreter invocations, including common env/path forms.
      # This is a policy check, not a sandbox or complete shell parser.
      command = cmd.lstrip
      return unless command.match?(%r{\A(?:env\s+(?:\w+=\S+\s+)*)?(?:\S*/)?(?:python[0-9.]*|bash)(?=\s|\z)})

      law = command.match?(/\bpython[0-9.]*\b/) ? "RUBY_FIRST: use Ruby" : "STRICT_SHELL: use zsh"
      raise Denied, "#{law} for new automation; preserve existing native contracts"
    end

    def auto?(cmd) = AUTO.match?(cmd) && !SHELL_META.match?(cmd)

    # Only a syntax check can run from an untrusted repair turn. Arbitrary shell
    # commands would bypass the file boundary. Closing tests run separately.
    def repair_command(cmd)
      argv = Shellwords.split(cmd)
      if argv.size == 3 && argv.first(2) == ["ruby", "-c"] && !argv.last.start_with?("-")
        full = canonical(resolve(argv.last))
        return ["ruby", "-c", full] if @write_scope.include?(full)
      end
      raise Denied, "repair shell restricted to ruby -c on an admitted file; use read/edit/write"
    rescue ArgumentError
      raise Denied, "invalid repair command"
    end

    def relative(path) = path.delete_prefix(@root).delete_prefix("/")

    def text_files(base)
      Dir.glob(File.join(base, "**/*")).select do |f|
        !f.include?("/.git/") && File.file?(f) && File.size(f) < MAX_TEXT_BYTES &&
          !File.binread(f, 4096).include?("\0")
      end
    end

    private

    # An exclusive temporary file avoids following a pre-existing temporary
    # symlink. Rename commits either the entire new file or none of it.
    def replace_file(path, content)
      mode = File.exist?(path) ? File.stat(path).mode & 0o777 : 0o666 & ~File.umask
      Tempfile.create([".master-", ".tmp"], File.dirname(path)) do |file|
        file.binmode
        file.write(content)
        file.flush
        file.chmod(mode)
        file.fsync
        File.rename(file.path, path)
      end
    end

    def list_flat(base, pattern)
      files = Dir.glob(File.join(base, pattern)).reject { |f| f.include?("/.git/") }
      shown = files.sort.first(MAX_LIST_ENTRIES).map { |f| relative(f) }
      extra = files.size - shown.size
      (shown + (extra.positive? ? ["… #{extra} more"] : [])).join("\n")
    end

    def list_tree(base, max_depth)
      label = relative(base)
      label = "." if label.empty?
      lines = ["#{label}/"]
      count = { n: 0 }
      walk_tree(base, "", max_depth, 1, lines, count)
      lines << "… truncated at #{MAX_LIST_ENTRIES} entries" if count[:n] >= MAX_LIST_ENTRIES
      lines.join("\n")
    end

    def walk_tree(dir, prefix, max_depth, depth, lines, count)
      return if count[:n] >= MAX_LIST_ENTRIES
      return if depth > max_depth

      entries = Dir.children(dir).reject { |name| name == ".git" || name.start_with?(".") && name != ".gitignore" }
      entries = entries.sort_by { |name| [File.directory?(File.join(dir, name)) ? 0 : 1, name.downcase] }

      entries.each_with_index do |name, i|
        break if count[:n] >= MAX_LIST_ENTRIES

        path = File.join(dir, name)
        last = i == entries.size - 1
        branch = last ? "└── " : "├── "
        cont = last ? "    " : "│   "
        if File.directory?(path)
          lines << "#{prefix}#{branch}#{name}/"
          count[:n] += 1
          walk_tree(path, "#{prefix}#{cont}", max_depth, depth + 1, lines, count)
        else
          lines << "#{prefix}#{branch}#{name}"
          count[:n] += 1
        end
      end
    end

    def capture(argv, cwd: @root) = ProcessRunner.capture(argv, cwd: cwd, timeout: @timeout)

    def receipt(tool, path, before: nil, after: nil)
      @ledger.record(tool: tool, target: relative(path), ok: true, before: before, after: after)
    end

    def sha(bytes) = Digest::SHA256.hexdigest(bytes)

    def writable(path)
      full = resolve(path)
      target = canonical(full)
      if @write_scope && (!@write_scope.include?(full) || full != target)
        raise Denied, "outside admitted repair scope: #{relative(full)}"
      end
      [relative(full), relative(target)].each do |rel|
        raise Denied, "#{rel} is written only on an explicit operator request" if @protect.include?(rel)
        raise Denied, "the .git directory is not writable" if rel == ".git" || rel.start_with?(".git/")
      end
      full
    end

    def resolve(path)
      full = File.expand_path(path.to_s, @root)
      inside = [full, canonical(full)].all? { |p| p == @root || p.start_with?("#{@root}/") }
      raise Denied, "#{path} is outside the project root" unless inside

      full
    end

    def canonical(full)
      anchor = full
      anchor = File.dirname(anchor) until File.exist?(anchor) || File.symlink?(anchor)
      "#{File.realpath(anchor)}#{full.delete_prefix(anchor)}"
    end
  end
end
