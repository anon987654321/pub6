# frozen_string_literal: true

require_relative "process_runner"
require "digest"
require "fileutils"
require "shellwords"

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
      replace(path, content)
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
      replace(path, updated)
      receipt("edit", path, before: sha(text), after: sha(updated))
      "edited #{relative(path)}"
    end

    def tool_list(args)
      base = resolve(args.fetch("path", "."))
      receipt("list", base)
      pattern = args["pattern"]
      return list_flat(base, pattern) if pattern && !pattern.strip.empty? && pattern != "**/*"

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
      raise Denied, "destructive command refused: #{cmd}" if DESTRUCTIVE.match?(cmd)
      argv = repair_command(cmd) if @write_scope
      raise Denied, "operator did not approve: #{cmd}" unless argv || auto?(cmd) || @confirm.call(cmd)

      output, status = capture(argv || ["zsh", "-c", cmd])
      @ledger.record(tool: "run", target: cmd, ok: status.zero?, exit: status, output: output)
      "exit #{status}\n#{output}"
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

    # One atomic replacement, so an interrupted write never truncates the file.
    def replace(path, content)
      FileUtils.mkdir_p(File.dirname(path))
      tmp = "#{path}.master-tmp"
      File.write(tmp, content)
      File.chmod(File.stat(path).mode, tmp) if File.exist?(path)
      File.rename(tmp, path)
    end

    def list_flat(base, pattern)
      files = Dir.glob(File.join(base, pattern)).reject { |f| f.include?("/.git/") }
      shown = files.sort.first(MAX_LIST_ENTRIES).map { |f| relative(f) }
      extra = files.size - shown.size
      (shown + (extra.positive? ? ["… #{extra} more"] : [])).join("\n")
    end

    # The entry count is the line count: one line per entry, so there is one owner.
    def list_tree(base, max_depth)
      label = relative(base)
      label = "." if label.empty?
      lines = ["#{label}/"]
      walk = lambda do |dir, prefix, depth|
        return if depth > max_depth || lines.size > MAX_LIST_ENTRIES

        entries = tree_entries(dir)
        entries.each_with_index do |name, index|
          break if lines.size > MAX_LIST_ENTRIES

          path = File.join(dir, name)
          last = index == entries.size - 1
          branch = last ? "└── " : "├── "
          if File.directory?(path)
            lines << "#{prefix}#{branch}#{name}/"
            walk.call(path, "#{prefix}#{last ? '    ' : '│   '}", depth + 1)
          else
            lines << "#{prefix}#{branch}#{name}"
          end
        end
      end
      walk.call(base, "", 1)
      lines << "… truncated at #{MAX_LIST_ENTRIES} entries" if lines.size > MAX_LIST_ENTRIES
      lines.join("\n")
    end

    # Directories first, then names; a dotfile is internal unless it is .gitignore.
    def tree_entries(dir)
      names = Dir.children(dir).reject { |name| name.start_with?(".") && name != ".gitignore" }
      names.sort_by { |name| [File.directory?(File.join(dir, name)) ? 0 : 1, name.downcase] }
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
      raise Denied, "#{path} is outside the project root" unless inside?(full)

      full
    end

    # One owner of the containment rule, for both a request and a glob result.
    def inside?(full) = [full, canonical(full)].all? { |p| p == @root || p.start_with?("#{@root}/") }

    def canonical(full)
      anchor = full
      anchor = File.dirname(anchor) until File.exist?(anchor) || File.symlink?(anchor)
      "#{File.realpath(anchor)}#{full.delete_prefix(anchor)}"
    end
  end
end
