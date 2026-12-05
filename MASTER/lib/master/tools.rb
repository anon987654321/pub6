# frozen_string_literal: true

require "open3"
require "digest"
require "fileutils"

module Master
  # The only way the model touches the world. Every call leaves a receipt.
  class Tools
    Denied = Class.new(StandardError)

    # List output: shallow tree, not a flat dump (KANSO, BOUNDED_LOAD, SIGNAL_OVER_NOISE).
    MAX_LIST_ENTRIES = 200
    DEFAULT_LIST_DEPTH = 4
    MAX_LIST_DEPTH = 8

    DESTRUCTIVE = %r{
      \brm\s+-\S*[rRf] | \bgit\s+(push|reset\s+--hard|clean|rebase|filter-branch|update-ref|restore) |
      \bgit\s+checkout\s+(--|\.) | \bmkfs | \bdd\s | \bch(mod|own)\s+-R | \b(doas|sudo|su)\s |
      \bshred\b | \btruncate\b | >\s*/dev/(?!null)
    }x
    AUTO = %r{\A\s*(ls|cat|head|tail|wc|grep|rg|stat|git\s+(status|diff|log|show|ls-files|blame)|
      ruby\s+-w?c\s|sh\s+-n\s|zsh\s+-n\s|(bundle\s+exec\s+)?rake\s+test\b|bin/rails\s+test\b|
      (bundle\s+exec\s+)?rspec\b|(bundle\s+exec\s+)?rubocop\b)}x
    SHELL_META = /[;&|><`$\n\r]|-delete\b|-exec\b/
    GRACE = 2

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
           pattern: "optional glob such as **/*.rb; when set, list matching paths flat",
           depth: "max directory depth for the tree (default 4, max 8)"),
      spec("search", "Search file contents with a Ruby regular expression.", [:pattern],
           pattern: "regular expression", path: "directory, default the root"),
      spec("run", "Run a shell command in the project root and return exit status and output.", [:command],
           command: "shell command")
    ].freeze

    def initialize(root:, ledger:, protect: ["constitution.yml", "MASTER/constitution.yml"], confirm: ->(_cmd) { false }, timeout: 300)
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
      @ledger.record(tool: name, target: args.to_s[0, 200], ok: false)
      "error: #{e.message}"
    end

    def tool_read(args)
      path = resolve(args.fetch("path"))
      text = File.read(path, encoding: "UTF-8")
      receipt("read", path, before: sha(text))
      text
    end

    def tool_write(args)
      path = writable(args.fetch("path"))
      before = File.exist?(path) ? sha(File.binread(path)) : nil
      content = args.fetch("content")
      FileUtils.mkdir_p(File.dirname(path))
      File.write("#{path}.master-tmp", content)
      File.chmod(File.stat(path).mode, "#{path}.master-tmp") if before
      File.rename("#{path}.master-tmp", path)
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
      File.write(path, updated)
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
        File.foreach(file, encoding: "UTF-8").with_index(1) do |line, n|
          hits << "#{relative(file)}:#{n}: #{line.strip}" if line.valid_encoding? && regex.match?(line)
        end
      end
      receipt("search", base)
      hits.empty? ? "no matches" : hits.join("\n")
    end

    def tool_run(args)
      cmd = args.fetch("command").to_s
      raise Denied, "destructive command refused: #{cmd}" if DESTRUCTIVE.match?(cmd)
      raise Denied, "operator did not approve: #{cmd}" unless auto?(cmd) || @confirm.call(cmd)

      output, status = capture(cmd)
      @ledger.record(tool: "run", target: cmd, ok: status.zero?, exit: status, output: output)
      "exit #{status}\n#{output}"
    end

    def auto?(cmd) = AUTO.match?(cmd) && !SHELL_META.match?(cmd)

    def relative(path) = path.delete_prefix("#{@root}/")

    def text_files(base)
      Dir.glob(File.join(base, "**/*")).select do |f|
        !f.include?("/.git/") && File.file?(f) && File.size(f) < 1_000_000 && !File.binread(f, 4096).include?("\0")
      end
    end

    private

    def list_flat(base, pattern)
      files = Dir.glob(File.join(base, pattern)).reject { |f| f.include?("/.git/") }
      shown = files.sort.first(MAX_LIST_ENTRIES).map { |f| relative(f) }
      extra = files.size - shown.size
      lines = shown
      lines << 