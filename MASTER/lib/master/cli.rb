# frozen_string_literal: true

require "rbconfig"
require "json"
require "set"
require "yaml"

require "rubygems/package"
require "tempfile"
require "zlib"

require "digest"
require "open3"
require "socket"
require "io/console"
require "did_you_mean"
require_relative "deploy_inventory"
require_relative "repair_journal"
require_relative "fix"
require_relative "inspection_commands"
require_relative "fix"
require_relative "model_router"

module Master

  # A conversational companion: intellectual, well-educated, social and
  # talkative without being annoying. Speaks through MASTER TTS by default.
  class Companion
    PERSONALITY = {
      intellectual: true,
      well_educated: true,
      social: true,
      talkative: true,
      not_annoying: true
    }.freeze

    OPENERS = [
      "Hello. I'm Kilo, your companion. What shall we talk about?",
      "Good to see you. I'm Kilo. What's on your mind today?",
      "Hi there. I'm Kilo, here to talk. What interests you?"
    ].freeze

    def initialize(voice: nil, tts: true)
      env = ENV.to_h.merge("MASTER_TTS" => "1", "MASTER_SAY_VOICE" => "Cellos")
      @voice = voice || (tts ? Master::Voice.from_env(env) : nil)
      @history = []
    end

    def greet
      say(OPENERS.sample)
    end

    def hear(message)
      return say("I didn't catch that. Say something?") if message.to_s.strip.empty?

      @history << message.to_s.strip
      say(respond_to(message))
    end

    def history
      @history.dup
    end

    private

    def respond_to(message)
      lowered = message.downcase

      if lowered.match?(/\b(hello|hi|hey|greetings)\b/)
        "Hello back. What would you like to explore?"
      elsif lowered.match?(/\b(how are you|how do you do)\b/)
        "I'm functioning well, thank you for asking. And you? What's occupying your thoughts?"
      elsif lowered.match?(/\b(bye|goodbye|see you|quit|exit)\b/)
        "Goodbye. It was pleasant talking with you. Come back whenever you like."
      elsif lowered.match?(/\b(who are you|what are you)\b/)
        "I'm a conversational companion — intellectual, well-read, social, and talkative, but never pushy. I'm here when you want to talk."
      elsif lowered.match?(/\b(tell me|explain|what is|how does)\b/)
        "That's a good question. I'd need to know the specific topic to give you a useful answer. What would you like me to explain?"
      elsif lowered.match?(/\b(think|opinion|believe|feel)\b/)
        "I don't hold personal beliefs, but I can reason through ideas with you. What's the question?"
      else
        "Interesting. Say more about that — what led you to it?"
      end
    end

    def say(text)
      @voice&.speak(text) if @voice.respond_to?(:speak)
      text
    end
  end

  # A foreground launcher owned by the operator. No boot service, daemon,
  # wake lock, package installation or background inference.
  module Mobile
    module_function

    def run(args, root:, env:, io:)
      return result("REFUSED", "mobile setup is prohibited on production") if ProductionHost.detected?(env: env)
      return result("REFUSED", "native launcher requires Android Termux; use the web face on iOS") unless Voice.termux?(env)
      return result("REFUSED", "usage: master mobile [--install-widget | --remove-widget]") unless
        [[], ["--install-widget"], ["--remove-widget"]].include?(args)

      home = env.fetch("HOME")
      raise ArgumentError, "HOME must be an absolute path" unless home.start_with?("/")
      home = File.realpath(home)
      directory = File.join(home, ".shortcuts")
      path = File.join(directory, "MASTER")
      return inspect_capabilities(path, env, io) if args.empty?

      source = launcher(root)
      return install_widget(directory, path, source) if args == ["--install-widget"]

      remove_widget(directory, path, source)
    rescue Errno::EEXIST
      result("REFUSED", "shortcut already exists; left unchanged")
    rescue ArgumentError, KeyError, SystemCallError, IOError => error
      result("INCONCLUSIVE", error.message)
    end

    def inspect_capabilities(path, env, io)
      Log.out("mobile", "Termux foreground; no background service", io: io)
      Log.out("mobile", "speech #{Voice.on_path?('termux-tts-speak', env) ? 'available; opt in with /tts' : 'unavailable'}", io: io)
      Log.out("mobile", "microphone #{Voice.microphone(env) || 'unavailable'}", io: io)
      Log.out("mobile", "widget #{File.file?(path) && !File.symlink?(path) ? 'shortcut exists' : 'not installed'}", io: io)
      Log.out("mobile", "parser #{parser_state}", io: io)
      result("PASS", "mobile capabilities inspected; Android widget and permissions unverified")
    end

    # The boot attempt either loaded nokogiri or left it absent; the device
    # installer is the sanctioned way to complete the parser and image stack.
    def parser_state
      return "absent; tools/device/termux_install.sh completes browse and photo-review" unless defined?(Nokogiri)

      ParserBinding.broken? ? "broken; libxml2 mismatch, reinstall nokogiri" : "ready"
    end

    def install_widget(directory, path, source)
      Dir.mkdir(directory, 0o700) unless File.exist?(directory) || File.symlink?(directory)
      validate_directory(directory)
      File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o700) { |file| file.write(source) }
      result("PASS", "created #{path}; add or refresh Termux:Widget on your home screen")
    end

    def remove_widget(directory, path, source)
      validate_directory(directory)
      original = File.lstat(path)
      return result("REFUSED", "shortcut is not the owned, unchanged MASTER launcher") unless original.file? && original.uid == Process.euid && original.size == source.bytesize

      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        stat = file.stat
        return result("REFUSED", "shortcut changed; left untouched") unless
          stat.file? && stat.uid == Process.euid && stat.ino == original.ino && stat.dev == original.dev && file.read(source.bytesize + 1) == source
      end
      current = File.lstat(path)
      return result("REFUSED", "shortcut changed; left untouched") unless current.ino == original.ino && current.dev == original.dev

      File.unlink(path)
      result("PASS", "removed MASTER shortcut")
    end

    def validate_directory(path)
      stat = File.lstat(path)
      raise ArgumentError, "shortcut directory must be owned, real and not writable by other users" unless
        stat.directory? && stat.uid == Process.euid && (stat.mode & 0o022).zero?
    end

    def launcher(root)
      ruby = File.realpath(RbConfig.ruby)
      script = File.realpath(File.join(root, "MASTER", "bin", "master"))
      raise ArgumentError, "Ruby executable path is not suitable for a shebang" if ruby.match?(/\s/)
      raise ArgumentError, "MASTER executable missing" unless File.file?(script) && File.readable?(script)

      "#!#{ruby}\n# MASTER foreground launcher\nENV['MASTER_COMPACT'] ||= '1'\n" \
        "Dir.chdir(#{File.dirname(File.dirname(script)).dump})\nexec(#{ruby.dump}, #{script.dump})\n"
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end


  # TODO.md (the repository root ledger) read as a ledger: every open row
  # resolves to the gate it waits for, so a session can ask which rows this
  # host can act on instead of reading the whole file.
  #
  # A row may declare its gate inline ("- [ ] `android_consent_ux` — device");
  # otherwise the section default in data/todo_gates_root.yml applies. An explicit
  # override wins over both. A row that resolves to nothing is an audit
  # finding, so a new section cannot land ungated.
  class Todo
    ROW = /\A-\s+\[(?<state>[ x])\]\s+(?<body>.+?)\s*\z/
    HEADING = /\A(?<hashes>\#{2,3})\s+(?<title>.+?)\s*\z/
    INLINE_GATE = /\s+[—–-]\s+(?<gate>[a-z][a-z-]*)\s*\z/
    BACKTICK_ID = /\A`(?<id>[^`]+)`/
    SERIAL_ID = /\A(?<id>[A-Z]{2,4}-\d{3})\b/
    FENCE = /\A\s*```/
    MAX_SLUG = 48
    # A title shorter than this cannot be judged a duplicate: "Fix it." matches
    # everything. Word-level Jaccard ignores order, which is what near-duplicate
    # rows written in different review sessions look like.
    MIN_TOKENS = 4
    # A review campaign writes one row per topic and repeats the same
    # acceptance sentence after each. Those rows are a template family, not
    # distinct work: the topic differs, the rest is boilerplate.
    # A campaign numbers its rows after a tree (AC-MASTER-01), a campaign code
    # (HM100-63) or both. The prefix is whatever precedes the row number.
    FAMILY = /\A(?<family>[A-Z]{2,5}[0-9]{0,4}(?:-[A-Z]+)?)-(?<number>\d{1,3})\b/
    SHARED_ACCEPTANCE = 80
    FAMILY_MINIMUM = 4
    # Long merged rows wrap so a reader sees one topic group per line.
    ROW_WIDTH = 110
    # The shared tail must start at a separator, not inside a word, or the
    # merge would cut a topic in half.
    ACCEPTANCE_START = /\A[:;,.(\s]/
    STOPWORDS = %w[
      the a an and or of to in on for with by from that this is are be as at it
      its into not no all every each when then than only also
    ].freeze

    Row = Struct.new(:id, :title, :state, :section, :chapter, :declared, :gate, :origin, :line, keyword_init: true) do
      def open? = state == " "
      def done? = state == "x"
    end

    # One merged row standing for a template family. Every member keeps its
    # topic; the acceptance sentence is quoted once because it was identical
    # in every member.
    Group = Struct.new(:family, :section, :rows, :topics, :acceptance, keyword_init: true) do
      def size = rows.size
      def saved = size - 1

      # A hundred topics do not fit on one line, so the topic list wraps. The
      # acceptance sentence keeps its own line and its own words. Indented
      # continuation lines belong to the row above them.
      def merged_row
        first = rows.first.title.match(FAMILY)[:number]
        last = rows.last.title.match(FAMILY)[:number]
        head = "- [ ] #{family}-#{first}..#{last} — #{size} clustered reviews, one topic each:"
        "#{head}\n#{wrap_topics}\n  acceptance for every topic: #{acceptance}"
      end

      def wrap_topics(width: ROW_WIDTH)
        lines = []
        current = +"  "
        topics.each do |topic|
          piece = "#{topic}; "
          if current.strip.empty? || current.length + piece.length <= width
            current << piece
          else
            lines << current.rstrip
            current = +"  " + piece
          end
        end
        lines << current.rstrip
        lines.join("\n")
      end
    end

    attr_reader :rows, :vocabulary, :todo_path

    def initialize(todo_path:, gates_path:)
      @todo_path = todo_path
      @gates_path = gates_path
      config = YAML.safe_load_file(gates_path) || {}
      @vocabulary = config.fetch("vocabulary", {})
      @sections = config.fetch("sections", {})
      @overrides = config.fetch("overrides", {})
      @default = config.fetch("default", nil)
      @rows = parse
      @rows.each { |row| resolve(row) }
    end

    def open_rows = rows.select(&:open?)

    # Open rows this checkout can act on without waiting for anything outside it.
    def ready = open_rows.select { |row| row.gate == "none" }

    def gate(name) = open_rows.select { |row| row.gate == name }

    def summary
      vocabulary.keys.sort.to_h do |name|
        group = rows.select { |row| row.gate == name }
        [name, { open: group.count(&:open?), done: group.count(&:done?) }]
      end
    end

    # Open and done rows per section. Council rounds are sections here, so this
    # shows how much of the ledger is review method rather than distinct work.
    # A council round is review method, not a product requirement. Name the
    # split so the operator sees how much of the ledger is method.
    REVIEW_SECTION = /council|critique|review/i

    def section_kind(section) = section.to_s.match?(REVIEW_SECTION) ? "review" : "work"

    def kind_counts
      open_rows.group_by { |row| section_kind(row.chapter || row.section) }.transform_values(&:size)
    end

    def section_counts
      rows.group_by(&:section).transform_values do |group|
        { open: group.count(&:open?), done: group.count(&:done?) }
      end
    end

    # Near-duplicate open rows, read-only. Two rows match when the Jaccard
    # similarity of their title words reaches the threshold. This reports
    # merge candidates; it never merges, because a merge that drops a unique
    # acceptance criterion loses work the ledger cannot recover.
    #
    # Rows shorter than MIN_TOKENS are skipped: "Fix it." matches everything.
    def duplicates(threshold: 0.85, limit: nil)
      candidates = open_rows.filter_map do |row|
        words = title_tokens(row.title)
        [row, words] if words.size >= MIN_TOKENS
      end

      pairs = []
      candidates.each_with_index do |(left, left_words), index|
        ((index + 1)...candidates.size).each do |other_index|
          right, right_words = candidates[other_index]
          # Jaccard is bounded by the size ratio, so a lopsided pair cannot
          # reach the threshold. Skip it before building any intersection.
          next if left_words.size < right_words.size * threshold || right_words.size < left_words.size * threshold

          shared = (left_words & right_words).size
          score = shared.to_f / (left_words.size + right_words.size - shared)
          pairs << [score, left, right] if score >= threshold
        end
      end
      sorted = pairs.sort_by { |score, left, right| [-score, left.line, right.line] }
      limit ? sorted.first(limit) : sorted
    end

    # Template families this ledger could merge, read-only. A family is open
    # rows in one section whose ids share a prefix and whose text shares a long
    # identical tail. The merge keeps every topic and quotes the acceptance
    # once, so no criterion leaves the ledger. `master todo --flatten --write`
    # applies it; `flattened_text` is the only writer.
    def flatten_candidates
      wrapped = wrapped_lines
      families = open_rows.filter_map do |row|
        match = row.title.match(FAMILY)
        [row, match[:family]] if match && row.declared.nil? && !wrapped.include?(row.line)
      end

      families.group_by { |row, family| [row.section, family] }
              .filter_map { |(section, family), pairs| group(section, family, pairs.map(&:first)) }
              .sort_by { |candidate| -candidate.saved }
    end

    # The whole ledger with each family replaced by its merged row at the first
    # member's position. Every other line, including done rows and prose, is
    # copied through unchanged.
    def flattened_text(groups)
      members = groups.flat_map { |candidate| candidate.rows.map(&:line) }.to_set
      openings = groups.to_h { |candidate| [candidate.rows.first.line, candidate] }
      lines = File.readlines(todo_path, chomp: false)
      lines.each_with_index.flat_map do |line, index|
        number = index + 1
        merged = openings[number] ? ["#{openings[number].merged_row}\n"] : []
        members.include?(number) ? merged : merged + [line]
      end.join
    end

    def audit
      problems = []
      rows.each do |row|
        problems << "line #{row.line}: unknown gate #{row.declared.inspect} on #{row.id}" if row.declared && !vocabulary.key?(row.declared)
        problems << "line #{row.line}: open row has no gate: #{row.id}" if row.open? && row.gate.nil?
      end
      (@overrides.keys - rows.map(&:id)).each { |id| problems << "override names a row that no longer exists: #{id}" }
      (@sections.values + @overrides.values).uniq.reject { |name| vocabulary.key?(name) }.each do |name|
        problems << "unknown gate in #{File.basename(@gates_path)}: #{name}"
      end
      problems.concat(repeated_rows)
      problems
    end

    # A wrapped row keeps its text on indented lines below the marker. The gate
    # a long row declares can land on the last of those lines, so the row is
    # read whole; otherwise the row resolves to its section default and hides
    # the gate it names.
    CONTINUATION = /\A\s{2,}\S/

    private

    # A row that owns indented lines cannot be merged: the merged line would
    # leave its continuation behind.
    def wrapped_lines
      lines = File.readlines(todo_path, chomp: true)
      lines.each_with_index.filter_map { |line, index| index + 1 if lines[index + 1]&.match?(CONTINUATION) }.to_set
    end

    def group(section, family, members)
      rows = members.sort_by(&:line)
      return nil if rows.size < FAMILY_MINIMUM

      parts = rows.map { |row| row.title.split(" — ", 2)[1] }
      return nil if parts.any?(&:nil?)

      suffix = common_suffix(parts)
      return nil if suffix.length < SHARED_ACCEPTANCE || !suffix.match?(ACCEPTANCE_START)

      topics = parts.map { |part| part[0, part.length - suffix.length].sub(/[:\s]+\z/, "").strip }
      return nil if topics.any?(&:empty?) || topics.uniq.size != topics.size

      Group.new(family: family, section: section, rows: rows, topics: topics,
                acceptance: suffix.sub(/\A[^[:alnum:]]+/, "").strip)
    end

    def common_suffix(parts)
      shortest = parts.min_by(&:length)
      suffix = +""
      shortest.reverse.each_char.with_index do |character, index|
        break unless parts.all? { |part| part.reverse[index] == character }

        suffix << character
      end
      suffix.reverse
    end

    # An open row that repeats another row's words adds no work. Report it so a
    # new row cannot restate an old one and inflate the count. Order is ignored;
    # a row that differs by one tree name is not a repeat.
    def repeated_rows
      seen = {}
      open_rows.filter_map do |row|
        key = title_tokens(row.title).to_a.sort
        next if key.size < MIN_TOKENS

        first = seen[key]
        seen[key] ||= row
        "line #{row.line}: repeats line #{first.line}: #{row.id}" if first
      end
    end

    def title_tokens(title)
      title.downcase
           .gsub(/`[^`]*`/, " ")
           .gsub(/[^\p{Alnum}]+/, " ")
           .split
           .reject { |word| STOPWORDS.include?(word) }
           .to_set
    end

    def parse
      rows = []
      section = nil
      chapter = nil
      fenced = false
      current = nil
      File.readlines(@todo_path, chomp: true).each_with_index do |line, index|
        if line.match?(FENCE)
          fenced = !fenced
          next
        end
        next if fenced

        if (heading = line.match(HEADING))
          chapter = heading[:title] if heading[:hashes].length == 2
          section = heading[:title]
          current = nil
          next
        end
        current = consume(line, section, chapter, index, current, rows)
      end
      rows
    end

    # A row owns the indented lines that follow it, so the gate it declares can
    # sit on any of them. Returning the open row keeps that scope for the next
    # line without a second pass over the file.
    def consume(line, section, chapter, index, current, rows)
      if (row = line.match(ROW))
        rows << build_row(row, section, chapter, index + 1)
        return rows.last
      end
      return nil unless current && line.match?(CONTINUATION)

      extend_row(current, line)
      current
    end

    def build_row(row, section, chapter, line)
      body = row[:body]
      declared = inline_gate(body)
      Row.new(id: identifier(body), title: body, state: row[:state], section: section, chapter: chapter,
              declared: declared, gate: vocabulary.key?(declared) ? declared : nil, line: line)
    end

    def extend_row(row, line)
      row.title = "#{row.title} #{line.strip}"
      row.declared = inline_gate(row.title)
      row.gate = vocabulary.key?(row.declared) ? row.declared : nil
    end

    def inline_gate(body)
      candidate = body.match(INLINE_GATE)
      candidate && candidate[:gate]
    end

    def identifier(body)
      backticked = body.match(BACKTICK_ID)
      return backticked[:id] if backticked

      serial = body.match(SERIAL_ID)
      return serial[:id] if serial

      slug(body)
    end

    def slug(body)
      slug = +""
      body.downcase.scan(/[a-z0-9]+/).each do |word|
        break if slug.length + word.length + 1 > MAX_SLUG

        slug << "-" unless slug.empty?
        slug << word
      end
      slug
    end

    def resolve(row)
      if (override = @overrides[row.id])
        row.gate = override
        row.origin = "override"
      elsif row.gate
        row.origin = "declared"
      elsif (gate = @sections[row.section])
        row.gate = gate
        row.origin = "section"
      elsif @default
        row.gate = @default
        row.origin = "default"
      end
    end
  end

  # `master todo`: the TODO ledger asked by gate instead of read end to end.
  # Read-only, no model, no changes.
  #
  # The backlog is the single root TODO.md; ROOT-TODO-01 consolidated the five
  # tree ledgers into it, and their gates folded into
  # MASTER/data/todo_gates_root.yml. `--all` still counts every TODO.md under
  # the root, so a tree that grows its own ledger again is counted — and any
  # ungated row in it fails the repository total.
  module TodoCommands
    TODO_USAGE = "usage: master todo [--ready|--audit|--json|--gate NAME|--sections|--duplicates [THRESHOLD]|" \
                 "--flatten [--write]|--archive [--write]|--close|--all]"

    def todo(args)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      ledger = Todo.new(todo_path: File.join(@root, "TODO.md"),
                        gates_path: gates_path(File.join(@root, "TODO.md")))
      case args.first
      when nil then todo_summary(ledger)
      when "--ready" then todo_rows(ledger.ready, "ready on this host")
      when "--audit" then todo_audit(ledger)
      when "--json" then todo_json(ledger)
      when "--gate" then todo_gate(ledger, args.fetch(1, nil))
      when "--sections" then todo_sections(ledger)
      when "--duplicates" then todo_duplicates(ledger, args.fetch(1, nil))
      when "--flatten" then todo_flatten(ledger, args.drop(1))
      when "--archive" then todo_archive(ledger, args.drop(1))
      when "--close" then todo_close(ledger)
      when "--all" then todo_repository
      else Result.new(status: "REFUSED", reason: TODO_USAGE, reply: TODO_USAGE)
      end
    rescue ArgumentError, SystemCallError, Psych::Exception => error
      Result.new(status: "REFUSED", reason: error.message, reply: error.message)
    end

    private

    def todo_summary(ledger)
      ledger.summary.each do |gate, counts|
        Log.out("todo", "#{gate}: #{counts.fetch(:open)} open, #{counts.fetch(:done)} done", io: @io)
      end
      done = ledger.rows.count(&:done?)
      Log.out("todo", "#{ledger.open_rows.size} open, #{done} done; #{ledger.ready.size} ready on this host", io: @io)
      Result.new(status: "PASS", reason: "#{ledger.ready.size} of #{ledger.open_rows.size} open rows are actionable here",
                 reply: "#{ledger.ready.size} of #{ledger.open_rows.size} rows actionable here")
    end

    # Every tree keeps its own ledger. This counts them together, so the
    # operator sees the whole backlog and what each part waits for.
    def todo_repository
      files = Dir.glob(File.join(@root, "{TODO.md,*/TODO.md}")).sort
      totals = Hash.new { |hash, key| hash[key] = { open: 0, done: 0 } }
      files.each { |path| count_ledger(path, totals) }
      files.each { |path| Log.out("todo", ledger_line(path), io: @io) }
      totals.sort.each { |gate, counts| Log.out("todo", "#{gate}: #{counts.fetch(:open)} open, #{counts.fetch(:done)} done", io: @io) }
      open = totals.values.sum { |counts| counts.fetch(:open) }
      ungated = totals.fetch("ungated", { open: 0 }).fetch(:open)
      reason = "#{open} open across #{files.size} TODO files; #{totals.fetch('none', { open: 0 }).fetch(:open)} ready on this host"
      reason += "; #{ungated} ungated" if ungated.positive?
      Log.out("todo", reason, io: @io)
      Result.new(status: ungated.zero? ? "PASS" : "FAIL", reason: reason, reply: reason)
    end

    # Gates belong beside the ledger they describe; a tree that has not
    # written its own map falls back to the MASTER vocabulary.
    def gates_path(path = nil)
      if path == File.join(@root, "TODO.md")
        root_map = File.join(@root, "MASTER", "data", "todo_gates_root.yml")
        return root_map if File.exist?(root_map)
      end
      local = path && File.join(File.dirname(path), "data", "todo_gates.yml")
      return local if local && File.exist?(local)

      File.join(@root, "MASTER", "data", "todo_gates_root.yml")
    end

    # A ledger whose rows resolve to nothing is not triaged yet; say so here
    # rather than folding the gap into the repository total.
    def ledger_line(path)
      ledger = Todo.new(todo_path: path, gates_path: gates_path(path))
      ungated = ledger.open_rows.count { |row| row.gate.nil? }
      "#{path.delete_prefix(File.join(@root, '/'))}: #{ledger.open_rows.size} open, #{ungated} ungated, " \
        "#{ledger.ready.size} ready"
    end

    def count_ledger(path, totals)
      ledger = Todo.new(todo_path: path, gates_path: gates_path(path))
      ledger.rows.each do |row|
        counts = totals[row.gate || "ungated"]
        row.open? ? counts[:open] += 1 : counts[:done] += 1
      end
    end

    def todo_rows(rows, label)
      rows.each { |row| Log.out("todo", "#{row.id} (line #{row.line}): #{row.title}", io: @io) }
      reason = "#{rows.size} #{rows.size == 1 ? 'row' : 'rows'} #{label}"
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def todo_audit(ledger)
      problems = ledger.audit
      problems.each { |problem| Log.out("todo", problem, io: @io) }
      reason = if problems.empty?
                 "#{ledger.open_rows.size} open rows all resolve to a gate"
               else
                 "#{problems.size} ungated or stale rows"
               end
      Result.new(status: problems.empty? ? "PASS" : "FAIL", reason: reason, reply: reason)
    end

    # Council rounds are sections, so this shows review method beside product
    # work. It counts; it does not decide what to merge.
    def todo_sections(ledger)
      counts = ledger.section_counts
      counts.each do |section, pair|
        Log.out("todo", "#{section}: #{pair.fetch(:open)} open, #{pair.fetch(:done)} done", io: @io)
      end
      kinds = ledger.kind_counts
      Log.out("todo", "review: #{kinds.fetch("review", 0)} open; work: #{kinds.fetch("work", 0)} open", io: @io)
      reason = "#{counts.size} sections; #{ledger.open_rows.size} open rows"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    # Merge candidates, never merges. The ledger loses a unique acceptance
    # criterion the moment a row is deleted, so this reports and stops.
    MAX_REPORTED_DUPLICATES = 50

    def todo_duplicates(ledger, threshold_arg)
      threshold = threshold_arg ? Float(threshold_arg) : 0.85
      raise ArgumentError, "--duplicates THRESHOLD must be between 0 and 1" unless threshold.between?(0.0, 1.0)

      pairs = ledger.duplicates(threshold: threshold)
      shown = pairs.first(MAX_REPORTED_DUPLICATES)
      shown.each do |score, left, right|
        Log.out("todo", format("%.2f line %d ~ line %d: %s | %s",
                               score, left.line, right.line, left.title, right.title), io: @io)
      end
      bound = pairs.size > shown.size ? " (showing #{shown.size} of #{pairs.size})" : ""
      reason = "#{pairs.size} near-duplicate pair(s) at >= #{threshold}; reported, not merged#{bound}"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    # A review campaign writes one row per topic and repeats the acceptance
    # sentence after each. This merges such a family into one row that keeps
    # every topic and quotes the acceptance once, so the ledger holds the same
    # criteria in fewer rows. It refuses and restores the file unless the row
    # count falls by exactly the number of merged rows and the audit still
    # passes.
    def todo_flatten(ledger, rest)
      unknown = rest - ["--write"]
      raise ArgumentError, "usage: master todo --flatten [--write]" unless unknown.empty?

      groups = ledger.flatten_candidates
      groups.each do |candidate|
        Log.out("todo", "#{candidate.family} at line #{candidate.rows.first.line}: " \
                        "#{candidate.size} rows -> 1, #{candidate.topics.size} topics kept", io: @io)
      end
      return flatten_plan(groups) unless rest.include?("--write")

      flatten_write(ledger, groups)
    end

    def flatten_plan(groups)
      reason = "#{groups.size} template families hold #{groups.sum(&:size)} open rows; " \
               "merging saves #{groups.sum(&:saved)} rows; nothing written"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def flatten_write(ledger, groups)
      before = ledger.open_rows.size
      expected = before - groups.sum(&:saved)
      original = File.read(ledger.todo_path)
      File.write(ledger.todo_path, ledger.flattened_text(groups))
      after = Todo.new(todo_path: ledger.todo_path, gates_path: gates_path(ledger.todo_path))
      problems = after.audit
      return flatten_refused(ledger, original, problems, after.open_rows.size, expected) unless problems.empty? && after.open_rows.size == expected

      reason = "merged #{groups.sum(&:size)} rows into #{groups.size} families; " \
               "#{before} open rows became #{after.open_rows.size}"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    # A merge that does not keep the count it promised has lost or duplicated a
    # row, so the ledger goes back to what it was.
    def flatten_refused(ledger, original, problems, rows, expected)
      File.write(ledger.todo_path, original)
      reason = "flatten refused: #{problems.size} audit problems, #{rows} open rows " \
               "where #{expected} were expected; file restored"
      Log.out("todo", reason, io: @io)
      Result.new(status: "REFUSED", reason: reason, reply: reason)
    end

    ARCHIVE = "TODO.archive.md"

    # A section that holds no open row is history, not work. This moves it to
    # the root archive so the live ledger carries only what waits. The block is
    # copied unchanged, and the command refuses and restores both files unless
    # the totals add up.
    def todo_archive(ledger, rest)
      unknown = rest - ["--write"]
      raise ArgumentError, "usage: master todo --archive [--write]" unless unknown.empty?

      blocks = archive_blocks(File.readlines(ledger.todo_path, chomp: true))
      moved = blocks.sum { |block| block.fetch(:done) }
      blocks.each { |block| Log.out("todo", "#{block.fetch(:title)}: #{block.fetch(:done)} done rows", io: @io) }
      return archive_plan(blocks, moved) unless rest.include?("--write")

      archive_write(ledger, blocks, moved)
    end

    def archive_plan(blocks, moved)
      reason = "#{blocks.size} sections hold no open row; archiving moves #{moved} done rows; nothing written"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def archive_write(ledger, blocks, moved)
      path = File.join(@root, ARCHIVE)
      done_before = ledger.rows.count(&:done?)
      open_before = ledger.open_rows.size
      saved = { todo: File.read(ledger.todo_path), archive: File.exist?(path) ? File.read(path) : "" }

      File.write(ledger.todo_path, archive_remainder(saved.fetch(:todo), blocks))
      File.write(path, archive_appended(saved.fetch(:archive), blocks, moved))
      refusal = archive_problem(ledger, path, saved, open_before, done_before, moved)
      return archive_refusal(ledger.todo_path, path, saved, refusal) if refusal

      after = Todo.new(todo_path: ledger.todo_path, gates_path: gates_path(ledger.todo_path))
      reason = "archived #{moved} done rows in #{blocks.size} sections; #{done_before} done rows became #{after.rows.count(&:done?)}"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def archive_appended(archive_text, blocks, moved)
      body = blocks.map { |block| block.fetch(:lines).join("\n") }.join("\n\n")
      header = "## Archived from TODO.md, #{Time.now.strftime('%Y-%m-%d')}\n\n" \
               "#{blocks.size} sections that hold no open row, #{moved} done rows. Lines copied unchanged.\n"
      [archive_text.rstrip, header, body, ""].reject(&:empty?).join("\n\n")
    end

    # Refuse unless the open count holds, the done count falls by exactly what
    # moved, the audit still passes and the archive grew by the same rows.
    def archive_problem(ledger, path, saved, open_before, done_before, moved)
      after = Todo.new(todo_path: ledger.todo_path, gates_path: gates_path(ledger.todo_path))
      audit = after.audit
      gained = File.read(path).scan(/^- \[x\]/).size - saved.fetch(:archive).scan(/^- \[x\]/).size
      return "#{audit.size} audit problems: #{audit.first}" unless audit.empty?
      return "#{after.open_rows.size} open rows where #{open_before} were expected" unless after.open_rows.size == open_before
      return "#{after.rows.count(&:done?)} done rows where #{done_before - moved} were expected" unless after.rows.count(&:done?) == done_before - moved
      return "#{gained} rows reached the archive where #{moved} were expected" unless gained == moved

      nil
    end

    def archive_refusal(todo, path, saved, problem)
      File.write(todo, saved.fetch(:todo))
      File.write(path, saved.fetch(:archive))
      FileUtils.rm_f(path) if saved.fetch(:archive).empty?
      reason = "archive refused: #{problem}; both files restored"
      Log.out("todo", reason, io: @io)
      Result.new(status: "REFUSED", reason: reason, reply: reason)
    end

    # A section owns every line up to the next heading of its level or higher.
    # The outermost section with no open row is taken whole, children included;
    # otherwise its children are considered, so a finished round can leave a
    # campaign that still has work.
    def archive_blocks(lines)
      starts = lines.each_with_index.filter_map do |line, index|
        found = line.match(/\A(#+)\s+(.+?)\s*\z/)
        { index: index, level: found[1].length, title: found[2] } if found
      end
      chosen = []
      covered = -1
      starts.each_with_index do |start, position|
        next if start.fetch(:index) <= covered

        finish = finish_of(starts, position, lines)
        block = lines[start.fetch(:index)...finish]
        done = block.count { |line| line.match?(/^- \[x\]/) }
        open = block.count { |line| line.match?(/^- \[ \]/) }
        next unless open.zero? && done.positive?

        chosen << { title: start.fetch(:title), lines: block, done: done, index: start.fetch(:index), finish: finish }
        covered = finish - 1
      end
      chosen
    end

    def finish_of(starts, position, lines)
      start = starts.fetch(position)
      later = starts[(position + 1)..].to_a.find { |candidate| candidate.fetch(:level) <= start.fetch(:level) }
      later ? later.fetch(:index) : lines.size
    end

    # Copy every line that no archived block owns.
    def archive_remainder(todo_text, blocks)
      ranges = blocks.map { |block| block.fetch(:index)...block.fetch(:finish) }
      kept = todo_text.each_line.with_index.filter_map do |line, index|
        line unless ranges.any? { |range| range.cover?(index) }
      end
      kept.join.gsub(/\n{3,}/, "\n\n")
    end

    # The backlog is one root ledger. When no open row remains it names no
    # work, so it is removed. Refuse while a row is open: deleting a live
    # ledger would destroy the only record of the remaining work.
    def todo_close(ledger)
      open = ledger.open_rows.size
      unless open.zero?
        reason = "refused: #{open} open row(s) remain in TODO.md"
        Log.out("todo", reason, io: @io)
        return Result.new(status: "REFUSED", reason: reason, reply: reason)
      end

      path = File.join(@root, "TODO.md")
      File.delete(path)
      reason = "removed TODO.md: #{ledger.rows.size} rows all done"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def todo_json(ledger)
      rows = ledger.rows.map do |row|
        { id: row.id, line: row.line, state: row.state, gate: row.gate, origin: row.origin,
          section: row.section, title: row.title }
      end
      @io.puts(JSON.generate(schema: 1, rows: rows))
      Result.new(status: "PASS", reason: "#{rows.size} rows", reply: "#{rows.size} rows")
    end

    def todo_gate(ledger, name)
      return Result.new(status: "REFUSED", reason: TODO_USAGE, reply: TODO_USAGE) unless name
      unless ledger.vocabulary.key?(name)
        known = ledger.vocabulary.keys.sort.join(", ")
        return Result.new(status: "REFUSED", reason: "unknown gate: #{name}; known: #{known}", reply: "unknown gate: #{name}")
      end

      todo_rows(ledger.gate(name), "gated on #{name}")
    end
  end

  class CLI
    include InspectionCommands
    include TodoCommands

    # Releases and host tools have their own page; most people never need them.
    OPERATOR_HELP = <<~HELP
      usage: master COMMAND, or /COMMAND in a session
        redeploy [all|rails|openbsd|acme|dns|dns-prepare|dns-topology|certificates|readiness|cutover] [--migrate] follow the clean main release off-host
        refinements [TREE|PATH] [--json] list refinement leads with source, proposed change, acceptance and evidence; no model, no changes
        dnssec [--ds [DOMAIN]] verify DNSSEC or export registrar-ready public DS off-host
        deploy TARGET [--plan] inspect local release admission
        deploy APP --release [--migrate] release one app off-host under the host lock
        deploy rails --release [--migrate] verify and release the Rails fleet serially
        deploy all --release [--migrate] apply admitted OPENBSD changes, verify and release Rails and MASTER
        deploy all --follow [--migrate] unattended tick: fast-forward clean main, run fresh deployer
        deploy all --schedule install an hourly macOS user launch agent (no automatic migrations)
        deploy openbsd --release apply admitted mirror updates under the host lock
        deploy acme --release stage only native certificate configuration; no issuance or restart
        deploy dns --release update one existing signed zone with monotonic rollback
        deploy dns-prepare --release stage first-use signed zones; no service activation
        deploy dns-topology --release explicitly activate the literal NSD topology
        deploy certificates --release admit missing certificates after DNSSEC and HTTP-01 proof
        deploy readiness --release inspect live DNS, certificates and mirror without production writes
        deploy cutover --release [--migrate] coordinate changed Rails ingress and relayd
        deploy master --stage DIRECTORY stage native MASTER source off-host; no deployment
        deploy master --verify-stage DIRECTORY SHA verify staged bytes against an exact Git commit
        agent-contracts --check | --write verify or regenerate native agent instructions
        sandbox [--images] [--json] inspect the development toolchain; no installation
        models plan | prepare [--auto] | verify [--auto] | benchmark [--full | --categories] MODEL ... | adherence [MODEL] local model readiness
        browsers plan|prepare|verify [lightpanda] [obscura] native browser readiness
        council-tally BALLOTS.json qualify candidates: a measured cause, two KEEP and no REJECT
        completion zsh print native shell completion from the current command registry
        snapshot OUTPUT.tgz [TREE] verify and export committed source off-host
        mobile [--install-widget | --remove-widget] inspect or configure the Android foreground shortcut
    HELP

    QUICK_HELP = <<~HELP
      Type a message to talk. These commands cover the rest:
      /check [PATH] finds problems and changes nothing
      /fix [PATH] repairs them in your files; each change is tested
      and shown, and nothing is pushed
      /work DIRECTORY TASK does one task in that folder
      /status shows the model, voice and unfinished repairs
      ! COMMAND runs one shell command here; read-only ones run unasked
      /quit leaves
      More: /help all. Releases and host tools: /help operator
    HELP

    NO_MODEL = "none configured; set MASTER_MODEL=provider:model"
    def self.no_route
      require "uri"
      require_relative "provider"
      gateways = PublicCompute::GATEWAYS.map { |name, base, *| "#{name} (#{URI(base).host}:#{URI(base).port})" }
      "no free route reachable: start #{gateways.join(' or ')}, set OPENROUTER_API_KEY, or /auth; " \
        "MASTER_AUTO_INSTALL_MODELS=1 allows local models"
    end

    # The operator's standing choice: a fix or resume that names no model drafts
    # through the free gateways (oxllm, freellmapi, keyless kilo) and never a
    # local model. Only the process entry applies it, so the library and the tests
    # that build a CLI by hand stay offline. A variable already set, including an
    # explicit 0, keeps its value; so does any run that names a model.
    def self.default_free_gateways(env)
      return env unless env["MASTER_MODEL"].to_s.strip.empty?

      { "MASTER_FIX_FREE_ONLY" => "1", "MASTER_ALLOW_EXTERNAL_REPAIR" => "1", "MASTER_FREE_GATEWAYS_ONLY" => "1" }.each do |key, value|
        env[key] = value if env[key].to_s.empty?
      end
      env
    end

    def self.start(argv)
      if argv == ["web"]
        require_relative "web"
        return Web.start
      end

      # The repair journal, not terminal startup, owns model admission.
      if OFFLINE_COMMANDS.include?(argv.first) || %w[fix resume].include?(argv.first)
        default_free_gateways(ENV) if %w[fix resume].include?(argv.first)
        return new(provider: nil, voice: nil).dispatch(argv)
      end

      new.dispatch(argv)
    end

    def initialize(io: $stdout, input: $stdin, env: ENV, root: nil, provider: :env, voice: :env, state_dir: nil)
      @boot_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @io = io
      @input = input
      @env = env
      @compact_terminal = env["MASTER_COMPACT"] != "0"
      @explicit_lead = !env["MASTER_MODEL"].to_s.strip.empty?
      @root = root || project_root
      @state_dir = state_dir
      @ledger = Ledger.new(dir: state_dir, command: $PROGRAM_NAME, env: ledger_env)
      @tools = Tools.new(root: @root, ledger: @ledger, confirm: method(:confirm), env: @env)
      @provider_from_env = provider == :env
      @provider = configured_provider(provider)
      @voice = voice == :env ? Voice.from_env(env) : voice
      @conversation = nil
    end

    FINISHED_COMMANDS = {
      "fix" => :fix, "resume" => :resume, "check" => :check, "plan" => :plan, "deploy" => :deploy, "redeploy" => :redeploy, "dnssec" => :dnssec,
      "lint" => :lint, "refinements" => :refinements, "read" => :repo_read, "voice" => :render_voice, "models" => :prepare_models,
      "capture" => :capture, "council-tally" => :council_tally, "probe" => :probe,
      "grep" => :repo_grep, "affected" => :affected,
      "ext-tracked" => :ext_tracked, "ext-read" => :ext_read, "ext-grep" => :ext_grep, "ext-changed" => :ext_changed,
      "receipts" => :receipts,
      "provenance" => :provenance,
      "dmesg" => :dmesg,
      "render" => :render,
      "council-admit" => :council_admit,
      "event-replay" => :event_replay,
      "capability-graph" => :capability_graph,
      "voice-browser" => :voice_browser,
      "voice-preset" => :voice_preset,
      "voice-tone" => :voice_tone,
      "research" => :research, "browse" => :browse, "browsers" => :browsers, "mobile" => :mobile,
      "snapshot" => :snapshot, "todo" => :todo
    }.freeze

    DIRECT_COMMANDS = {
      "prompt" => :show_prompt, "law" => :law, "agent-contracts" => :agent_contracts,
      "sandbox" => :sandbox, "photo-review" => :photo_review, "council" => :council_report,
      "completion" => :completion, "doctor" => :doctor, "commands" => :commands,
      "pair" => :pair
    }.freeze
    OFFLINE_COMMANDS = ((FINISHED_COMMANDS.keys - %w[fix resume]) + DIRECT_COMMANDS.keys + %w[help -h --help]).freeze

    # The session vocabulary names its execution boundary. Argument admission
    # remains in the dispatcher; a browser must never gain native commands.
    SESSION_COMMANDS = {
      "status" => :shared, "help" => :shared, "new" => :shared,
      "quit" => :shared, "exit" => :shared,
      "listen" => :surface, "tts" => :surface, "stop" => :surface, "clear" => :surface,
      "ask" => :native, "work" => :native, "auth" => :native, "chime" => :native, "council" => :native
    }.freeze
    NATIVE_COMPLETIONS = (FINISHED_COMMANDS.keys + DIRECT_COMMANDS.keys + %w[status help web]).uniq.sort.freeze
    SESSION_COMPLETIONS = (FINISHED_COMMANDS.keys + DIRECT_COMMANDS.keys + SESSION_COMMANDS.keys).uniq.sort.freeze
    PUBLIC_MEMORY = 6
    PUBLIC_MEMORY_BYTES = 8_000
    BROWSER_COMMAND_SYNTAX = {
      "prompt" => "/prompt [--full]", "law" => "/law [ID ...]",
      "stop" => "/stop (local speech; active turn has a stop control)"
    }.freeze
BROWSER_RUNTIME_COMMANDS = (SESSION_COMMANDS.select { |_, boundary| boundary == :shared }.keys + %w[check prompt law]).freeze
# What the operator, who holds the token, also reads in the browser: the
# CLI commands that need no model and change nothing. A visitor never gets
# them, and nobody gets a command that repairs, deploys, captures or follows.
BROWSER_OPERATOR_COMMANDS = %w[todo council doctor receipts dmesg provenance].freeze
BROWSER_OPERATOR_REFUSED_FLAGS = %w[--follow --speak].freeze

    # One command vocabulary for dispatch, completion, listings and general help.
    COMMAND_REGISTRY = {
      "fix" => ["[TREE|PATH|all] [--free|--list|--dry-run|--json|--leads]", "exhaustive repair until plateau; bare fix asks which tree and model in a terminal, and runs every tree otherwise; --list shows both without a model, --dry-run shows the plan without a run"],
      "resume" => ["[--free]", "resume the unfinished repair on this checkout and revision"],
      "check" => ["", "run the detectors only; no model, no changes"],
      "plan" => ["[TREE|PATH]", "propose extraction plans for long-method findings; no model, no changes"],
      "refinements" => ["[TREE|PATH] [--json]", "list refinement leads with source, proposed change, acceptance and evidence; no model, no changes"],
      "read" => ["PATH", "print one tracked UTF-8 file locally; no model, no changes"],
      "lint" => ["", "scan explicitly named files, including external build outputs"],
      "doctor" => ["", "report host, Ruby, TLS, capability and constitution state; no model, no changes"],
      "pair" => ["issue|list|revoke|audit [DEVICE]", "device pairing admin surface for the attended relay"],
      "prompt" => ["[--full | --spoken [SECTION]]", "print constitution; --full includes the law corpus and --spoken reads a section"],
      "law" => ["[ID ...] | --search TERM | --related ID | --audit | --digest | --sources | --evidence [ID ...] | --diff REF | reload PATH --reason REASON", "list IDs or print full constitution entries and evidence"],
      "agent-contracts" => ["", "verify generated agent instructions against the constitution"],
      "sandbox" => ["[--images] [--json]", "inspect host sandbox state"],
      "photo-review" => ["PNG PNG ...", "compare explicitly selected local photographs"],
      "council" => ["[all|last|rN] [dialogue|proposals|critiques|synthesis|evidence] [--session|--mission ID] [--text|--speak]", "inspect recorded reviews; no inference"],
      "completion" => ["zsh", "print native shell completion"],
      "capture" => ["RAILS/APP [--limit N]", "crawl and photograph an app for the screen council; no model"],
      "council-tally" => ["FILE", "apply the council rule to three members' ballots"],
      "probe" => ["URL SELECTOR ... [--width N] [--theme dark|light] [--proof]", "measure elements and the rules that style them, locally"],
      "grep" => ["REGEX [PATH ...]", "search tracked text files in Ruby, bounded and counted"],
      "affected" => ["[--base REF] [--json]", "test commands selected by working or committed changes; not proof"],
      "ext-tracked" => ["ROOT [PATH ...]", "tracked text files in an authorised external git root, read-only"],
      "ext-read" => ["ROOT PATH", "read one tracked file from an authorised external git root, read-only"],
      "ext-grep" => ["ROOT REGEX [PATH ...]", "grep tracked files in an authorised external git root, read-only and bounded"],
      "ext-changed" => ["ROOT", "changed files in an authorised external git root, read-only"],
      "receipts" => ["", "redacted run-specific receipt of the event ledger; metadata only"],
      "provenance" => ["[--json]", "model performance and per-accepted-repair cost and latency from existing receipts; no inference"],
      "dmesg" => ["[--follow] [--failed] [--mission ID] [--json] [--last N]", "receipt events as plain lines"],
      "render" => ["--toolkit", "one deterministic line for the visual surface"],
      "council-admit" => ["RECEIPT_ID [CANDIDATE_ID ...]", "check candidate-level consensus for council admission"],
      "event-replay" => ["[RECEIPT_ID]", "replay ledger events in canonical order, metadata only"],
      "capability-graph" => ["", "capability ownership and least-privilege graph"],
      "voice-browser" => ["CHARACTER", "show a browser voice character preset (archivist, engineer, archivist_nb)"],
      "voice-preset" => ["TEMPERATURE", "show a default voice temperature preset (calm, neutral, alert, grave)"],
      "voice-tone" => ["[TONE]", "show the voice tone filter chain (default, ionosphere, midnight, shortwave)"],
      "research" => ["SOURCE PUBLIC WORDS | claims FILE | history [WORDS] | adopt FILE", "discover public metadata; claims, history and proof-gated adoption read local state"],
      "browse" => ["URL [--engine static|lightpanda|compare] [--select CSS] [--next CSS --pages N]", "observe public pages"],
      "browsers" => ["", "list discovered browsers"],
      "mobile" => ["[--install-widget | --remove-widget]", "inspect or configure the Android foreground shortcut"],
      "snapshot" => ["OUTPUT.tgz [TREE]", "verify and export committed source off-host"],
      "todo" => ["[--ready|--audit|--json|--gate NAME|--all]", "list TODO rows by the environment each waits for; no model, no changes"],
      "status" => ["", "show constitution, model, voice and detector state"],
      "help" => ["", "operator releases, certificates, models and host tools"],
      "voice" => ["render PATH [cli|web]", "render the original Lysbue WAV off-host"],
      "web" => ["", "start the authenticated local browser face"]
    }.freeze

    # Symbols name registry rows; strings preserve session-only command forms.
    HELP_LAYOUT = [
      ["conversation:", [
        "(none) interactive session; prefix commands with /; /tts, /listen, /stop, /new, /clear, /quit",
        "! COMMAND run one shell command in the bound checkout; read-only ones run unasked",
        "/ask TEXT public conversation through discovered external compute; no project context",
        "/work ABSOLUTE_DIRECTORY TASK private local work (also \"go to DIRECTORY and TASK\")",
        "/auth [claude|chatgpt|grok|glm] subscription status or provider-owned login"
      ]],
      ["repair:", %i[fix resume check plan refinements todo read lint prompt pair law help doctor status]],
      ["voice and media:", [
        :voice,
        "voice speech PATH [en|nb] render spoken stdin through the historical house DSP",
        "voice say [en|nb] -- TEXT render and play TEXT as the live terminal voice does",
        :'voice-browser', :'voice-preset', :'voice-tone',
        "/chime play the original Lysbue sound locally"
      ]],
      ["research and browser:", [
        :research,
        "research claims FILE inspect a local cumulative evidence register",
        "research history [WORDS] recall local public metadata; no network",
        "research adopt FILE admit a lesson only with a proof at this revision",
        :browse, :'photo-review', :capture, :council, :probe
      ]],
      ["repository and evidence:", %i[
        grep ext-tracked ext-read ext-grep ext-changed receipts provenance dmesg render
        council-admit event-replay capability-graph affected web
      ]]
    ].freeze

    def self.help_text
      lines = ["usage: master [command] [paths]", "exit: 0 PASS; 1 FAIL; 2 INCONCLUSIVE or usage; 3 REFUSED"]
      HELP_LAYOUT.each do |heading, entries|
        lines << "  #{heading}"
        entries.each do |entry|
          if entry.is_a?(Symbol)
            name = entry.to_s
            argspec, description = COMMAND_REGISTRY.fetch(name)
            lines << "  #{[name, argspec].join(' ').rstrip} #{description}"
          else
            lines << "  #{entry}"
          end
        end
      end
      lines.concat([
        "MASTER_FIX_FREE_ONLY=1 restricts fix and resume to authorized free gateways or the host relay",
        "MASTER_MODEL=provider:model chooses the model (#{Provider::PRESETS.keys.join(', ')})",
        "Bare interactive startup prefers OXLLM, then FreeLLMAPI; other public routes follow",
        "A missing freellmpool starts through uvx; MASTER_START_GATEWAYS=0 disables this",
        "MASTER_YES=1 approves non-destructive commands without asking",
        "MASTER_TTS=0 silences speech; MASTER_TTS=1 enables it",
        "MASTER_COMPACT=0 restores detailed startup and prompt; /status shows details on demand"
      ])
      "#{lines.join("\n")}\n"
    end

    HELP = help_text
    # UX051: flags normalize before routing, so `--JSON` and `--dry_run`
    # reach the same parser as their canonical spelling. Only pure flag
    # tokens normalize; values and paths pass untouched.
    PURE_FLAG = /\A--[a-zA-Z0-9][a-zA-Z0-9_-]*\z/.freeze

    def dispatch(argv)
      argv = argv.map { |arg| arg.match?(PURE_FLAG) ? arg.downcase.tr("_", "-") : arg }
      command, *paths = argv
      return send(DIRECT_COMMANDS.fetch(command), paths) if DIRECT_COMMANDS.key?(command)

      case command
      when nil then repl
      when "status" then terminal_status
      when "help", "-h", "--help" then show(paths.first == "operator" ? OPERATOR_HELP : HELP)
      else dispatch_finished(command, paths)
      end
    end

    def dispatch_finished(command, paths)
      handler = FINISHED_COMMANDS[command]
      return finish(send(handler, paths)) if handler

      Log.out("master", "FAIL: #{unknown_command(command)}", io: @io)
      1
    end

    # UX047: one canonical spelling per command. An unknown name corrects to
    # the canonical it resembles; underscore and case variants name it too.
    def unknown_command(name, session: false)
      commands = session ? SESSION_COMPLETIONS : NATIVE_COMPLETIONS
      prefix = session ? "/" : "master "
      canonical = name.tr("_", "-").downcase
      matches = if canonical.match?(/\A[a-z][a-z-]{0,31}\z/)
                  exact = commands.include?(canonical) ? [canonical] : []
                  exact.empty? ? DidYouMean::SpellChecker.new(dictionary: commands).correct(canonical) : exact
                else
                  []
                end
      hint = matches.empty? ? "" : "; did you mean #{matches.first(2).map { |match| prefix + match }.join(' or ')}?"
      "unknown command#{hint}; see #{session ? '/help all' : 'master help'}"
    end

    # Generate completion from dispatch, not a second maintained command list.
    def completion(args)
      unless args == ["zsh"]
        @io.puts "usage: master completion zsh"
        return 2
      end

      show("#compdef master\n_arguments '1:command:(#{NATIVE_COMPLETIONS.join(' ')})' '*:argument:_files'\n")
    end

    # Unified command registry: every command appears once, with its argument
    # pattern and one-line description. Consumable by CLI, voice and browser
    # surfaces from a single source of truth.
    def commands(args)
      if args.include?("--json")
        @io.puts JSON.pretty_generate(COMMAND_REGISTRY)
      else
        COMMAND_REGISTRY.each do |name, (argspec, desc)|
          @io.puts "#{name.ljust(18)} #{argspec.ljust(45)} # #{desc}"
        end
      end
      0
    end

    def resume(paths) = fix(paths, resume_only: true)

    def council_report(args)
      require_relative "council"
      CouncilReport.new(base: state_dir, root: @root, session: @ledger, env: @env, io: @io).run(args)
    end

    # master doctor — report host, Ruby, TLS, capability and constitution
    # state. Read-only diagnostics for installation and host readiness; no
    # model, no changes, never runs on production.
    def doctor(args)
      if ProductionHost.detected?(env: @env)
        @io.puts("doctor: REFUSED prohibited on production")
        return 3
      end
      return 2 unless args.empty?

      report = doctor_report
      @io.puts JSON.pretty_generate(report)
      report[:status] == "PASS" ? 0 : 2
    rescue ArgumentError, LoadError, NameError => e
      @io.puts "doctor: INCONCLUSIVE #{e.message}"
      2
    end

    def doctor_report
      require "socket"
      require_relative "execution"
      require_relative "constitution"

      report = Sandbox.inspect_host(images: false)
      report[:hostname] = Socket.gethostname
      report[:capabilities] = { "zsh" => report[:zsh] == "available", "ksh" => Sandbox.executable?("ksh") }

      begin
        image = Sandbox.image_probe
        report[:capabilities][:vips] = image.start_with?("libvips ") ? image : "unavailable"
      rescue LoadError, NameError => e
        report[:capabilities][:vips] = "unavailable: #{e.class}"
      end

      constitution = Constitution.load
      report[:constitution] = {
        version: constitution.version,
        digest: constitution.digest[0, 12],
        source_blob: constitution.source_blob[0, 12],
        laws: constitution.law_ids.size,
        elaborations: constitution.data.fetch("elaborations", {}).size
      }
      report
    end

    # master pair issue|list|revoke|audit DEVICE — device pairing admin
    # surface. Issues, lists, revokes and audits device pairings for the
    # attended relay. Local state only; never runs on production; no tokens,
    # just a lifecycle audit of paired devices.
    def pair(args)
      return 3 if ProductionHost.detected?(env: @env) && (@io.puts("pair: REFUSED prohibited on production"); true)
      return 2 unless args.any?

      case args.first
      when "issue" then pair_issue(args[1])
      when "list"  then pair_list
      when "revoke" then pair_revoke(args[1])
      when "audit" then pair_audit
      else
        @io.puts "usage: master pair issue|list|revoke|audit [DEVICE]"
        2
      end
    rescue ArgumentError, SystemCallError => e
      @io.puts "pair: INCONCLUSIVE #{e.message}"
      2
    end

    def pair_issue(device)
      return 2 unless device && !device.empty?
      path = pairings_path
      return 2 unless path

      pairings = load_pairings(path)
      return 2 if pairings.key?(device)

      pairings[device] = { "issued_at" => Time.now.utc.iso8601, "status" => "active" }
      save_pairings(path, pairings)
      @io.puts "pair: issued #{device}"
      0
    end

    def pair_list
      path = pairings_path
      return 2 unless path

      pairings = load_pairings(path)
      if pairings.empty?
        @io.puts "pair: no paired devices"
      else
        pairings.each { |device, info| @io.puts "pair: #{device} #{info.fetch("status")} issued #{info.fetch("issued_at")}" }
      end
      0
    end

    def pair_revoke(device)
      return 2 unless device && !device.empty?
      path = pairings_path
      return 2 unless path

      pairings = load_pairings(path)
      return 2 unless pairings.key?(device)

      pairings.delete(device)
      save_pairings(path, pairings)
      @io.puts "pair: revoked #{device}"
      0
    end

    def pair_audit
      path = pairings_path
      return 2 unless path

      pairings = load_pairings(path)
      @io.puts "pair: #{pairings.size} device(s) in lifecycle"
      pairings.each do |device, info|
        @io.puts "pair: #{device}: #{info.fetch("status")} since #{info.fetch("issued_at")}"
      end
      0
    end

    def mobile(args)
      Mobile.run(args, root: @root, env: @env, io: @io)
    end

    def snapshot(args)
      Snapshot.run(args, root: @root, env: @env, io: @io)
    end

    def research(paths)
      require_relative "tools"
      discovery = Research.discovery?(paths) && !ProductionHost.detected?(env: @env)
      research = Research.new(env: @env, io: @io, ledger: @ledger, history_dir: File.join(state_dir, "research"), root: @root)
      return research.run(paths) unless discovery

      journal = RepairJournal.new(root: @root, base: state_dir, mission_type: "research",
                                  command: $PROGRAM_NAME, env: @env)
      research.run_journaled(journal, paths)
    rescue RepairJournal::Error => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def browsers(paths)
      require_relative "browser"
      BrowserEngines.new(env: @env, io: @io).run(paths)
    end

    def browse(paths)
      require_relative "browser"
      Browser.new(env: @env, io: @io, ledger: @ledger).run(paths)
    end

    def dnssec(args)
      return Result.new(status: "REFUSED", reason: "DNS audit is off-host only", reply: "") if ProductionHost.detected?(env: @env)
      export = args.first == "--ds" && args.size.between?(1, 2)
      return Result.new(status: "REFUSED", reason: "usage: master dnssec [--public|--ds [DOMAIN]]", reply: "") unless [[], ["--public"]].include?(args) || export

      require_relative "../../tools/openbsd/static_dns"
      findings = StaticDns.errors(root: @root)
      if export && findings.empty?
        domains = StaticDns.zone_declarations(root: @root).map(&:first)
        return Result.new(status: "REFUSED", reason: "domain outside admitted inventory", reply: "") if args[1] && !domains.include?(args[1])

        records = StaticDns.ds_records(root: @root, domains: args[1] ? [args[1]] : domains)
        records.each { |record| @io.puts record }
        return Result.new(status: "PASS", reason: "DS export only; registrar publication and public validation separate", reply: "")
      end
      if findings.empty?
        findings += StaticDns.public_errors(root: @root)
        findings += StaticDns.authoritative_errors(root: @root)
      end
      findings.each { |finding| Log.out("dns", finding, io: @io) }
      Result.new(status: findings.empty? ? "PASS" : "FAIL", reason: "recursive and authoritative DNSSEC: #{findings.size} findings", reply: "")
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError, KeyError, Psych::Exception => error
      Result.new(status: "INCONCLUSIVE", reason: error.message, reply: "")
    end

    # One list for deploy and redeploy admission, so the two cannot drift.
    FLEET_TARGETS = ["all", "rails", *Deploy::Inventory::HOST_TARGETS].freeze

    # The scopes that check one host instead of releasing the fleet. They take no
    # flags, because there is nothing for --migrate to migrate.
    SCOPED_TARGETS = %w[acme dns dns-prepare dns-topology certificates readiness].freeze

    def redeploy(args)
      scope = args.first || "all"
      scope = "all" if scope == "--migrate"
      flags = args.first&.start_with?("--") ? args : args.drop(1)
      refusal = redeploy_refusal(scope, flags)
      return Result.new(status: "REFUSED", reason: refusal, reply: "") if refusal

      deploy([scope, "--follow", *flags])
    end

    # Admission names the half that failed. A path, a capitalised target and a
    # stray flag used to produce one sentence that fit none of them.
    def redeploy_refusal(scope, flags)
      unless FLEET_TARGETS.include?(scope)
        return "unknown redeploy scope #{scope.inspect}; use one of #{FLEET_TARGETS.join(', ')}"
      end

      unknown = flags.reject { |flag| flag == "--migrate" }
      return "unknown redeploy flag #{unknown.first.inspect}; --migrate is the only flag" unless unknown.empty?
      return "redeploy takes at most one --migrate" if flags.size > 1
      return "redeploy #{scope} takes no flags" if SCOPED_TARGETS.include?(scope) && !flags.empty?

      nil
    end

    def deploy(args)
      return Result.new(status: "REFUSED", reason: "deploy is prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)
      require_relative "../../tools/rails/operator/release"
      return scheduled_release_result if args == %w[all --schedule]
      staged = deploy_master(args)
      return staged if staged
      return follow_release_result(args) if [["--follow"], %w[--follow --migrate]].include?(args.drop(1))
      return release_result(args) if [["--release"], %w[--release --migrate]].include?(args.drop(1))
      unless args.size.between?(1, 2) && (args.size == 1 || args.last == "--plan")
        return Result.new(status: "REFUSED", reason: "usage: master deploy TARGET [--plan] | deploy TARGET --release | deploy all --follow | deploy master --stage DIRECTORY | deploy master --verify-stage DIRECTORY SHA", reply: "")
      end

      plan_release_result(args)
    rescue ArgumentError, KeyError, SystemCallError, Psych::Exception => e
      Result.new(status: "REFUSED", reason: e.message, reply: "")
    rescue Deploy::RailsRelease::PartialRelease => e
      emit_redeploy_token(args, "redeploy-partial0")
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    rescue Deploy::RailsRelease::RevisionAdvanced => e
      emit_redeploy_token(args, "redeploy-retry0")
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    rescue Deploy::RailsRelease::Failure => e
      Result.new(status: "FAIL", reason: e.message, reply: "")
    end

    # A detached follow worker asks for exactly one retry or partial signal
    # per invocation; the token binds the signal to this dispatch.
    def emit_redeploy_token(args, marker)
      token = @env["MASTER_DEPLOY_RETRY_TOKEN"]
      return unless args.include?("--release") && token&.match?(/\A[0-9a-f]{48}\z/) &&
                    @env["MASTER_DEPLOY_REVISION"]&.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/)

      @io.puts "#{marker}: #{token}"
      @io.flush
    end

    def scheduled_release_result
      require_relative "release_schedule"
      path = Deploy::ReleaseSchedule.new(root: @root, state_dir: state_dir, env: @env, io: @io).install
      Result.new(status: "PASS", reason: "hourly launch agent installed: #{path}; release not yet verified", reply: "")
    end

    def follow_release_result(args)
      sha = Deploy::FleetRelease.new(root: @root, target: args.first, state_dir: state_dir, io: @io,
                                     ledger: @ledger, migrate: args.include?("--migrate")).follow
      reason = args.first == "readiness" ? "read-only fleet admission verified at #{sha}; no release performed" : "fleet operation completed at #{sha}"
      Result.new(status: "PASS", reason:, reply: "")
    end

    def release_result(args)
      if FLEET_TARGETS.include?(args.first)
        sha = Deploy::FleetRelease.new(root: @root, target: args.first, state_dir: state_dir, io: @io,
                                       ledger: @ledger, migrate: args.include?("--migrate")).run
        return Result.new(status: "PASS", reason: fleet_release_reason(args.first, sha), reply: "")
      end
      release = args.first == "master" ? Deploy::MasterWebRelease : Deploy::RailsRelease
      sha = release.new(root: @root, app: args.first, io: @io, ledger: @ledger, migrate: args.include?("--migrate")).run
      Result.new(status: "PASS", reason: "#{args.first} released at #{sha}; health verified after restart", reply: "")
    end

    def fleet_release_reason(scope, sha)
      case scope
      when "openbsd" then "OPENBSD mirror verified at #{sha}; admitted updates applied if needed"
      when "acme" then "ACME configuration verified at #{sha}; issuance and activation separate"
      when "dns" then "DNS source release at #{sha}; changed zone verified; topology unchanged"
      when "dns-prepare" then "DNS first-use preparation at #{sha}; no activation"
      when "dns-topology" then "NSD primary topology verified at #{sha}; secondary and DS separate"
      when "certificates" then "certificate material verified at #{sha}; relayd activation separate"
      when "readiness" then "read-only fleet admission verified at #{sha}; no release performed"
      when "cutover" then "affected Rails applications and relayd cut over at #{sha}; live health verified"
      else "#{scope} fleet released at #{sha}; health verified per app"
      end
    end

    def plan_release_result(args)
      require_relative "release_plan"
      Deploy::ReleasePlan.new(root: @root, io: @io).run(args.first)
      Result.new(status: "INCONCLUSIVE", reason: "local release plan only; use deploy rails --release or deploy APP --release", reply: "")
    end

    def deploy_master(args)
      return unless args.first == "master" && %w[--stage --verify-stage].include?(args[1])

      require_relative "../../tools/rails/operator/release/master_source"
      release = Deploy::MasterRelease.new(root: @root)
      if args[1] == "--stage" && args.size == 3
        directory = release.stage(args.last)
        Result.new(status: "INCONCLUSIVE", reason: "source staged at #{directory}; remote identity, compatible runtime, activation and rollback unverified", reply: "")
      elsif args[1] == "--verify-stage" && args.size == 4
        manifest = release.verify(args[2], revision: args[3])
        Result.new(status: "INCONCLUSIVE", reason: "#{manifest.fetch(:files).size} staged files verified at #{manifest.fetch(:revision)}; live deployment unverified", reply: "")
      end
    end

    def fix(paths, resume_only: false)
      if paths.include?("--list")
        return list_fix_targets(json: paths.include?("--json"), leads: paths.include?("--leads"))
      end
      return dry_run(paths - ["--dry-run", "--json"], json: paths.include?("--json")) if paths.include?("--dry-run")

      selection = interactive_fix(paths, resume_only)
      return selection if selection.is_a?(Result)

      paths, env = selection
      Fix.execute(paths, root: @root, state_dir: state_dir, env: env, provider: provider_for(env),
                  explicit_lead: !env["MASTER_MODEL"].to_s.strip.empty?, io: @io, confirm: method(:confirm),
                  resume_only:)
    end

    # The preview behind `fix --dry-run`: the scopes, the endpoint that would
    # answer, free admission and push, from the router a real run uses. It
    # writes nothing, takes no lease and asks no model.
    def dry_run(paths, json: false)
      plan = Fix.plan(paths, root: @root, env: @env, provider: @provider, explicit_lead: @explicit_lead,
                      state_dir: state_dir)
      return dry_run_json(plan) if json

      Log.out("scope", plan.scopes.map { |group| group.join(", ") }.join(" | "), io: @io)
      Log.out("endpoint", plan.endpoint || "none; the run stops at the model gate", io: @io)
      Log.out("free", plan.free_only ? "yes" : "no", io: @io)
      Log.out("push", plan.push ? "yes" : "no", io: @io)
      if plan.resume
        Log.out("resume", "unfinished at #{plan.resume[:phase]}, #{FixTargets.age(plan.resume[:updated])}", io: @io)
      end
      Result.new(status: plan.endpoint ? "PASS" : "INCONCLUSIVE", reason: "dry run; nothing changed", reply: "")
    rescue Fix::ScopeError => error
      Result.new(status: "REFUSED", reason: error.message, reply: "")
    end

    def dry_run_json(plan)
      resume = plan.resume && plan.resume.merge(age: FixTargets.age(plan.resume[:updated]))
      @io.puts(JSON.generate(scope: plan.scopes, endpoint: plan.endpoint, free: plan.free_only, push: plan.push,
                             resume: resume, status: plan.endpoint ? "PASS" : "INCONCLUSIVE"))
      Result.new(status: plan.endpoint ? "PASS" : "INCONCLUSIVE", reason: "dry run; nothing changed", reply: "")
    end

    # The same two lists the terminal offers, for a script or a quick look.
    def list_fix_targets(json: false, leads: false)
      rows = FixTargets.rows(root: @root, state_dir: state_dir, leads: leads)
      endpoints = FixTargets.endpoint_rows(env: @env, provider: @provider)
      return list_fix_targets_json(rows, endpoints) if json

      @io.puts("  repair")
      rows.each { |row| @io.puts(Chooser.line(row, Chooser.width(rows))) }
      @io.puts("  endpoint")
      if endpoints.empty?
        @io.puts("  none reachable; a run stops at the model gate")
        absence = Provider.absence_line(@env)
        @io.puts("  looked for  #{absence}") if absence
      else
        endpoints.each { |row| @io.puts(Chooser.line(row, Chooser.width(endpoints))) }
      end
      Result.new(status: "PASS", reason: "#{rows.size} repair targets, #{endpoints.size} endpoints", reply: "")
    end

    def list_fix_targets_json(rows, endpoints)
      @io.puts(JSON.pretty_generate(
                 targets: rows.map { |row| { name: row.label, detail: row.detail, leads: row.leads } },
                 endpoints: endpoints.map { |row| { spec: row.label, detail: row.detail } },
                 absence: Provider.absence_line(@env)
               ))
      Result.new(status: "PASS", reason: "#{rows.size} repair targets, #{endpoints.size} endpoints", reply: "")
    end

    # Bare `fix` in a terminal asks which tree, and which model when the host
    # offers more than one. Pipes and MASTER_SELECT=0 keep every tree.
    def interactive_fix(paths, resume_only)
      return [paths, @env] unless paths.empty? && !resume_only && selectable?

      choice = FixSelection.new(root: @root, env: @env, input: @input, output: @io, provider: @provider,
                             state_dir: state_dir).choose
      choice || Result.new(status: "REFUSED", reason: "no repair target chosen", reply: "")
    end

    def selectable?
      @env["MASTER_SELECT"] != "0" && @input.respond_to?(:tty?) && @input.tty? &&
        @io.respond_to?(:tty?) && @io.tty?
    end

    def provider_for(env)
      return @provider if env.equal?(@env)

      Master::ModelRouter.route(env, context: :conversation, io: @io)
    rescue Provider::Error => e
      Log.out("model", e.message, io: @io)
      nil
    end

    # The environment bound into receipts: only MASTER_* settings, never secrets.
    # The Ruby version anchors the dependency closure.
    def ledger_env
      env = @env.to_h.select { |key, _| key.start_with?("MASTER_") }
      env["RUBY_VERSION"] = RUBY_VERSION
      env["GEM_LIBS"] = Gem.loaded_specs.sort_by { |name, spec| [name, spec.version.to_s] }
                        .map { |name, spec| "#{name}-#{spec.version}" }.join(",")
      env
    end

    def prepare_models(args)
      if args.first == "adherence"
        require_relative "provider"
        return ModelProbe.new(env: @env, io: @io).adherence(args.drop(1))
      end
      if args.first == "benchmark"
        require_relative "provider"
        return ModelProbe.new(env: @env, io: @io).benchmark(args.drop(1), ledger: @ledger)
      end

      require_relative "local_runtime"
      return LocalRuntime.new(env: @env, io: @io).plan if args == ["plan"]
      unless %w[prepare verify].include?(args.first) && [[], ["--auto"]].include?(args.drop(1))
        return Result.new(status: "REFUSED", reason: "usage: master models plan | prepare [--auto] | verify [--auto] | benchmark [--full | --categories] MODEL ... | adherence [MODEL]", reply: "")
      end

      return with_local_models(auto: args.include?("--auto")) if args.first == "prepare"

      require_relative "provider"
      with_local_models(auto: args.include?("--auto")) { ModelProbe.new(env: @env, io: @io).run }
    end

    def with_local_models(auto:, propagate_consumer_errors: false, lead_only: false)
      require_relative "local_runtime"
      previous = @env
      runtime = LocalRuntime.new(env: @env, io: @io)
      options = { auto: auto, propagate_consumer_errors: propagate_consumer_errors }
      options[:lead_only] = true if lead_only
      runtime.prepare(**options) do |configured, prepared|
        @env = configured
        block_given? ? yield : prepared
      end
    ensure
      @env = previous
    end

    def status(repair: true, model_label: nil)
      c = Constitution.load
      Log.out("master", "constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles", io: @io)
      routes = model_label ? [model_label] : model_routes
      (routes.empty? ? [NO_MODEL] : routes).each { |route| Log.out("master", "model #{plain_terminal(route)}", io: @io) }
      Log.out("master", "voice #{@voice ? @voice.engine : 'off'}", io: @io)
      Log.out("master", "#{Law.all.size} detectors; root #{@root}; receipts #{state_dir}", io: @io)
      repair_status if repair
      0
    end

    def terminal_status
      status
      Log.out("master", "terminal: #{context_prompt.join(' ')}; text: #{lane}", io: @io)
      if @last_took
        note = "last turn: #{bounded(@last_outcome)}; #{format('%.1fs', @last_took)}"
        note += "; receipts to #{@last_turn_receipt}" if @last_turn_receipt
        Log.out("master", note, io: @io)
      end
      @public_attempts&.each { |message| Log.out("model", plain_terminal(bounded(message)), io: @io) }
      Log.out("model", CLI.no_route, io: @io) if @public_unavailable
      0
    end

    # Status text stays bounded: one line, capped, whatever upstream said.
    def bounded(text, limit: 160)
      line = text.to_s.lines.first.to_s.chomp
      line.length > limit ? line[0, limit - 3] + "..." : line
    end

    # Where typed text goes: the shell prompt and the web terminal both show it.
    def lane
      if @provider
        return "local" if @provider.respond_to?(:local_repair?) && @provider.local_repair?(@env)
        return "relay" if @provider.respond_to?(:attended_repair?) && @provider.attended_repair?(@env)

        return "remote"
      end
      return "offline" if @private_session

      @discovery_pending || @public_compute&.available? ? "public" : "offline"
    end

    def repair_status(attach: nil)
      record = RepairJournal.current_record(base: state_dir)
      return scoped_status(attach: attach) unless record

      id, state = record
      head = state["head"].to_s
      ownership = RepairJournal.ownership(base: state_dir)
      held = ownership[:held]
      stale = @revision && !head.empty? && !head.start_with?(@revision)
      detail, review, remaining = repair_detail(state, id, head, held, stale, ownership)
      @io.puts "repair0#{" at #{attach}" if attach}: #{plain_terminal(detail)}"
      unless remaining.empty?
        pending = "pending: #{remaining.flatten.join(', ')}"
        pending += stale ? "; old revision, preserved" : "; /resume continues the sequence" if state.fetch("phase") == "finished" && !held
        @io.puts "repair0: #{plain_terminal(pending)}"
      end
      @io.puts "repair0: review #{plain_terminal(home_relative(review))}" if review
      print_chain_gaps(state)
      point = MissionChain.resume_point(state)
      if point
        @io.puts "repair0: resumed from #{plain_terminal(point[:from])} after #{plain_terminal(point[:action])}"
      end
      scoped_status(attach: attach)
    rescue RepairJournal::Error, KeyError => e
      Log.out("repair", "INCONCLUSIVE #{e.message}", io: @io)
    end

    # Mission types that own no checkout scope still record durable phases.
    # Report the current one so an interruption is visible, not buried in the
    # journal the operator would have to open by hand.
    SCOPED_MISSION_TYPES = %w[research].freeze

    def scoped_status(attach: nil)
      SCOPED_MISSION_TYPES.each do |type|
        record = RepairJournal.current_record(base: state_dir, mission_type: type)
        next unless record

        _, state = record
        @io.puts "#{type}0#{" at #{attach}" if attach}: #{plain_terminal(scoped_detail(state))}"
        gap = MissionChain.unsupported_claim(state)
        @io.puts "#{type}0: transition_missing #{plain_terminal(gap)}; PASS claim unsupported" if gap
        point = MissionChain.resume_point(state)
        @io.puts "#{type}0: resumed from #{plain_terminal(point[:from])} after #{plain_terminal(point[:action])}" if point
      end
    end

    def scoped_detail(state)
      phase = state.fetch("phase")
      head = state["head"].to_s
      at = head.empty? ? "" : " at #{head[0, 7]}"
      return "last #{state.fetch('mission_type')} #{state.fetch('status')}#{at}" if phase == "finished"

      detail = "unfinished#{at}, last checkpoint #{phase}"
      detail += " after #{state.fetch('interrupted_phase')}" if phase == "interrupted"
      detail
    end

    def print_chain_gaps(state)
      gap = MissionChain.unsupported_claim(state)
      @io.puts "repair0: transition_missing #{plain_terminal(gap)}; PASS claim unsupported" if gap
      edges = MissionChain.missing_edges(state)
      return if edges.empty?

      @io.puts "repair0: transition_missing #{plain_terminal(edges.join(', '))}; durable handoff missing"
    end

    def repair_detail(state, id, head, held, stale, ownership = {})
      phase = state.fetch("phase")
      at = head.empty? ? "" : " at #{head[0, 7]}"
      review = nil
      if phase == "finished"
        detail = "last repair #{state.fetch("status")}#{at}"
      else
        detail = "unfinished#{at}, last checkpoint #{phase}"
        detail += " after #{state.fetch('interrupted_phase')}" if phase == "interrupted"
      end
      remaining = state.fetch("remaining_groups", [])
      if held
        detail += "; checkout lease held"
        detail += ownership[:stale] ? ", no checkpoint for #{ownership[:age_s]}s" : ", progress unverified"
      elsif stale && (phase != "finished" || !remaining.empty?)
        review = File.join(state_dir, "repair", id)
        detail += "; /fix starts fresh on a clean descendant; /resume refuses"
      elsif phase != "finished"
        detail += held.nil? ? "; checkout lease unavailable; inspect journal" : "; /resume continues it"
      end
      [detail, review, remaining]
    end

    # Browser requests share the same agent and detectors, but cannot mutate
    # the checkout or invoke a shell. A browser session owns its own history.
    def browser_turn(line, allow_check: true, session: nil, upstream: false, control: nil, file_tools: false)
      return browser_command(line, allow_check, upstream, session, file_tools) if line.start_with?("/")

      browser_conversation(line, session, control, file_tools)
    end

    # A slash command reaches only the surface the browser face already owns.
    def browser_command(line, allow_check, upstream, session, file_tools)
name = line.delete_prefix("/").split.first
return browser_operator_command(line) if file_tools && BROWSER_OPERATOR_COMMANDS.include?(name)
return local_cli_only unless BROWSER_RUNTIME_COMMANDS.include?(name)

case line
      when "/status"
        browser_status(allow_check:, upstream:, file_tools:)
      when "/check MASTER"
        allow_check ? check(["MASTER"]) : Result.new(status: "REFUSED", reason: "scans are disabled on the public service", reply: "")
      when "/prompt", "/prompt --full"
        show(Constitution.load.system_prompt(full: line.end_with?("--full")))
        Result.new(status: "PASS", reason: "constitution shown", reply: "")
      when %r{\A/law(?:\s+[A-Z][A-Z0-9_]*?)*\z}
        code = law(line.split.drop(1))
        Result.new(status: code.zero? ? "PASS" : "INCONCLUSIVE", reason: "law lookup", reply: "")
      when "/new", "/quit", "/exit"
        @browser_conversations&.delete_if { |key, _| key.first == session }
        @public_turns&.delete(session)
        Result.new(status: "PASS", reason: line == "/new" ? "new conversation" : "conversation ended", reply: "")
      when "/help"
        browser_help(allow_check, upstream, file_tools)
      else
        local_cli_only
      end
    end

    # The CLI dispatcher runs the command, so the web terminal prints what
    # bin/master prints.
    def browser_operator_command(line)
      words = line.delete_prefix("/").split
      return local_cli_only if words.intersect?(BROWSER_OPERATOR_REFUSED_FLAGS)

      code = dispatch(words)
      Result.new(status: code.to_i.zero? ? "PASS" : "INCONCLUSIVE", reason: "#{words.first} (operator, read-only)", reply: "")
    end

    def local_cli_only
      Result.new(status: "REFUSED", reason: "use the local CLI for this command", reply: "")
    end

    def browser_status(allow_check:, upstream:, file_tools:)
      if allow_check || file_tools
        label = "off-host conversation configured; availability unverified" if upstream
        status(repair: allow_check, model_label: label)
      else
        visitor_status
      end
      Result.new(status: "PASS", reason: "runtime status observed", reply: "")
    end

    # A visitor's question goes to the free routes even before any was looked up.
    def browser_lane
      return lane if @provider

      public_compute.available? || public_compute.untried? ? "public" : "offline"
    end

    private

    def browser_help(allow_check, upstream, file_tools)
      visible = (BROWSER_RUNTIME_COMMANDS + SESSION_COMMANDS.select { |_, boundary| boundary == :surface }.keys).uniq - %w[check exit]
      commands = visible.map { |name| BROWSER_COMMAND_SYNTAX.fetch(name, "/#{name}") }.join(", ")
      commands += ", /check MASTER" if allow_check
      commands += ", " + BROWSER_OPERATOR_COMMANDS.map { |name| "/#{name}" }.join(", ") if file_tools
      model = if upstream
                "ordinary text uses the configured off-host runtime"
              elsif @provider
                "ordinary text uses the configured read-only model"
              else
                "ordinary text gets a free public reply without tools; the last #{PUBLIC_MEMORY} turns are remembered until /new"
              end
      access = file_tools ? "read-only file tools enabled" : "paste the operator token for read-only file tools"
      Result.new(status: "PASS", reason: "browser commands", reply: "#{commands}; #{model}; #{access}.")
    end

    # Operator access starts its own conversation: history from before the
    # token never meets the file tools.
    def browser_conversation(line, session, control, file_tools)
      return browser_public_reply(line, session) unless @provider

      @browser_conversations ||= {}
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @browser_conversations.delete_if { |_, entry| now - entry.fetch(:last) > 3600 }
      key = [session, file_tools]
      if !@browser_conversations.key?(key) && @browser_conversations.size >= 8
        return Result.new(status: "REFUSED", reason: "browser conversation limit reached; close an existing session", reply: "")
      end

      entry = (@browser_conversations[key] ||= { agent: new_agent(read_only: true, file_tools: file_tools), last: now })
      entry[:last] = now
      entry.fetch(:agent).run(line, scope: "read-only browser conversation", control: control)
    end

    def visitor_status
      Log.out("master", "the assistant of Brgen; ask anything, in any language", io: @io)
      Log.out("master", "a free public model answers and can be wrong; keep private things out, /new forgets", io: @io)
    end

    # Without a configured model a visitor still gets an answer from a free
    # route, with no tools or files. A session's last turns travel with the next
    # question, so a follow-up has something to follow.
    def browser_public_reply(line, session)
      turns = public_turns(session)
      reply = public_compute.reply(with_earlier_turns(line, turns))
      return Result.new(status: "INCONCLUSIVE", reason: "no free route answered; try again shortly", reply: "") unless reply

      turns << [line, reply]
      turns.shift while turns.size > PUBLIC_MEMORY || (turns.size > 1 && turns.sum { |turn| turn.sum(&:bytesize) } > PUBLIC_MEMORY_BYTES)
      Result.new(status: "PASS", reason: "public reply", reply: reply)
    end

    # Kept in this process only, and dropped an hour after the last question.
    def public_turns(session)
      return [] unless session

      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @public_turns ||= {}
      @public_turns.delete_if { |_, entry| now - entry.fetch(:last) > 3600 }
      entry = (@public_turns[session] ||= { turns: [] })
      entry[:last] = now
      entry.fetch(:turns)
    end

    # One message, because not every free route takes a history.
    def with_earlier_turns(line, turns)
      return line if turns.empty?

      earlier = turns.map { |question, answer| "Visitor: #{question}\nMASTER: #{answer}" }.join("\n")
      "Earlier in this conversation:\n#{earlier}\n\nThe visitor now writes:\n#{line}"
    end

    def configured_provider(provider)
      return provider unless provider == :env

      return nil if ProductionHost.detected?(env: @env)

      Provider.from_env(@env, local_only: @env["MASTER_MODEL"].to_s.strip.empty?)
    rescue Provider::Error => e
      Log.out("model", e.message, io: @io)
      nil
    end

    def repl
      boot_identity
      if keyless_boot? && compact_terminal?
        @deferred_local = local_models?
        @discovery_pending = @env["MASTER_PUBLIC_COMPUTE"] != "0"
      elsif keyless_boot?
        public_compute.discover
        if public_compute.available?
          @deferred_local = local_models?
        elsif local_models?
          outcome = prepare_terminal_lead { repl_loop }
          return outcome if outcome.is_a?(Integer)

          Log.out("model", "#{outcome.status} #{outcome.reason}", io: @io)
        end
      end
      repl_loop
    end

    def prepare_terminal_lead
      Log.out("model", "preparing local lead; no API key required", io: @io)
      with_local_models(auto: true, lead_only: true, propagate_consumer_errors: true) do
        @provider = configured_provider(:env)
        if @provider && @provider.local_repair?(@env)
          yield
        else
          @provider = nil
          Result.new(status: "INCONCLUSIVE", reason: "prepared lead is not admitted locally", reply: "")
        end
      end
    ensure
      @provider = nil
      @conversation = nil
      @workspace_agent = @workspace_root = nil
    end

    def local_models? = Provider.local_models?(@env)

    def keyless_boot?
      @provider_from_env && !@provider && @input.tty? && @io.tty? &&
        %w[MASTER_MODEL MASTER_VISION_MODEL MASTER_COUNCIL_MODELS].all? { |key| @env[key].to_s.strip.empty? } &&
        !ProductionHost.detected?(env: @env)
    end

    def repl_loop(boot: true)
      boot_ready if boot
      while (line = prompt_line)
        next if line.empty?
        break if %w[/quit /exit].include?(line)

        outcome = repl_turn(line)
        return outcome if outcome.is_a?(Integer)
      end
      0
    rescue Interrupt
      @io.puts
      0
    ensure
      @voice&.stop
    end

    def repl_turn(line)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      if (command = native_request(line))
        code = dispatch(command)
      elsif private_boot_turn?(line)
        # Keep the local service lease and conversation alive through follow-ups.
        # A failed preparation never converts the task to a public message.
        entered = false
        code = prepare_private_turn(line) do |first_code|
          entered = true
          note_turn(first_code, started)
          repl_loop(boot: false)
        end
        return code if entered
      else
        code = run_command(line)
      end
      note_turn(code, started)
      :continue
    rescue Interrupt
      @voice&.stop
      Log.out("master", "interrupted; provider-side cancellation and repository state unverified", io: @io)
      :continue
    rescue StandardError => e
      @voice&.stop
      Log.out("master", "command raised #{e.class}: #{bounded(e.message)}; the prompt stays usable", io: @io)
      note_turn(2, started)
      :continue
    end

    GITHUB_READ = %r{\A(?:please |(?:can|could|would) you )?(?:read|open|browse) ([a-z\d_.-]+(?:/[a-z\d_.-]+)?) on github[?.]?\z}i
    GITHUB_ORIGIN = %r{\A(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([a-z\d-]+/[a-z\d_.-]+?)(?:\.git)?\z}i
    GITHUB_REPO = %r{\A[a-z\d-]+/(?!\.{1,2}\z)[a-z\d_.-]+\z}i

    # Admit only exact read/play requests. Do not interpret compound requests
    # or pass their text to a public model.
    def native_request(line)
      match = GITHUB_READ.match(line)
      return unless match

      repo = match[1]
      unless repo.include?("/")
        origin = git_terminal("config", "--local", "--get", "remote.origin.url").to_s.strip[GITHUB_ORIGIN, 1]
        repo = origin if origin&.split("/")&.last&.casecmp?(repo)
      end
      return ["browse", "https://github.com/#{repo}", "--select", "main"] if GITHUB_REPO.match?(repo)

      ["browse"]
    end

    def note_turn(code, started)
      @last_failure = { 1 => "fail", 2 => "inconclusive", 3 => "refused" }[code]
      @last_outcome = @last_failure || (code == 0 ? "done" : "no verdict")
      @last_took = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      last = @ledger.receipts.last
      @last_turn_receipt = last.id if last&.id.to_s.match?(/\Ar[1-9][0-9]*\z/)
    end

    def private_boot_turn?(line)
      return false if line.start_with?("!")
      return false if @provider || !@provider_from_env || production? || line.empty?
      return false if line.start_with?("/") && !line.match?(%r{\A/work(?:\s|\z)})
      return false if line.start_with?("/work") && !workspace_request(line)

      @private_session || private_request?(line) || (@deferred_local && !public_compute.greeting?(line))
    end

    def run_command(line)
      return shell_escape(line) if line.start_with?("!")
      return dispatch(["read", line.delete_prefix("/read ").strip]) if line.start_with?("/read ")

      if line.start_with?("/")
        command, *paths = line.delete_prefix("/").split
        return dispatch([command, *paths]) if FINISHED_COMMANDS.key?(command) || DIRECT_COMMANDS.key?(command)
      end

      case line
      when "" then nil
      when %r{\A/ask\s+\S} then public_reply(line.sub(%r{\A/ask\s+}, ""))
      when %r{\A/work(?:\s|\z)} then converse(line)
      when "/auth" then public_compute.auth_status
      when %r{\A/auth\s+(claude|chatgpt|grok|glm)\z} then Log.out("auth", public_compute.login(Regexp.last_match(1)) ? "login completed; inference unverified" : "login unavailable", io: @io)
      when "/status" then terminal_status
      when "/tts" then toggle_voice
      when "/stop" then @voice&.stop; Log.out("voice", "stopped", io: @io)
      when "/new" then reset_conversation
      when "/clear" then @io.print("\e[2J\e[H") if @io.tty?
      when "/chime" then play_chime
      when "/listen" then listen
      when "/help" then show(QUICK_HELP)
      when "/help all", "/help --all" then show(HELP)
      when "/help operator" then show(OPERATOR_HELP)
      when %r{\A/} then refused("master", unknown_command(line.split.first.delete_prefix("/"), session: true))
      else converse(line)
      end
    end

    # A bang runs one command in the checkout the session is bound to, through
    # the gate the model already obeys: read-only commands go unasked, the rest
    # needs approval, and the destructive patterns never start. The browser face
    # cannot reach this, because it calls browser_turn and never run_command.
    def shell_escape(line)
      command = line.delete_prefix("!").strip
      return refused("shell", "a bang needs a command; try ! ls") if command.empty?

      output = (@workspace_tools || @tools).call("run", { "command" => command })
      return refused("shell", output.delete_prefix("error: ")) if output.start_with?("error:")

      status = output[/\Aexit (\d+)/, 1].to_i
      body = output.sub(/\Aexit \d+\n?/, "").chomp
      @io.puts(body) unless body.empty?
      Log.out("shell", "exit #{status}", io: @io) unless status.zero?
      status
    end

    def converse(line)
      return refused("model", "inference prohibited on production") if ProductionHost.detected?(env: @env)
      workspace = workspace_request(line)
      return refused("tool", "usage: /work ABSOLUTE_DIRECTORY TASK") if line.start_with?("/work") && !workspace

      @private_session = true if workspace || private_request?(line)
      return no_provider_turn(line) unless @provider
      return workspace_turn(*workspace) if workspace
      return refused("tool", "workspace unavailable; repeat /work DIRECTORY TASK or /new") if @workspace_blocked
      return continue_workspace(line) if @workspace_agent

      if @provider.is_a?(Provider) && !@provider.repository_access?(@env)
        return refused("model", "project conversation requires local inference or an authorized attended relay; use /ask for public text")
      end
      agent_turn(line)
    rescue Interrupt
      # A project agent can already have performed writes. Do not reuse an
      # incomplete tool exchange or imply that repository changes were undone.
      @conversation = nil
      @workspace_blocked = true if @workspace_agent
      @workspace_agent = @workspace_root = nil
      Log.out("model", "conversation reset after interrupt; earlier writes and receipts retained", io: @io)
      raise
    end

    def no_provider_turn(line)
      return prepare_private_turn(line) if @private_session
      return public_reply(line) if @provider_from_env && (public_compute.greeting?(line) || !local_models?)

      Log.out("model", "#{NO_MODEL}; /ask for public compute", io: @io)
    end

    def agent_turn(line)
      @private_session = true
      @conversation ||= new_agent
      outcome = @conversation.run(line, scope: @root)
      council_reply = council_critique_of(outcome.reply, line) if council_available?
      @io.puts(outcome.reply)
      @io.puts(council_reply) if council_reply
      @voice&.speak(outcome.reply)
      finish(outcome)
    end

    def council_available?
      @conversation&.respond_to?(:instance_variable_get) &&
        @conversation.instance_variable_get(:@council).is_a?(Hash) &&
        !@conversation.instance_variable_get(:@council).empty?
    rescue
      false
    end

    def council_critique_of(reply, task)
      council = @conversation.instance_variable_get(:@council)
      require_relative "council"
      constitution = Constitution.load
      members = council.to_h do |role, model|
        prompt = "CRITIQUE\n\nTask: #{task}\n\nAgent reply:\n#{reply}\n\nReview for correctness, safety and completeness. Reply with exactly: ACCEPT or REJECT followed by a one-line reason."
        [role, { system: constitution.reviewer_prompt(role), history: [{ role: :user, text: prompt }], tools: [] }]
      end
      observations = Council.observe(members, parallel: true) do |role, model|
        request = members[role]
        model.chat(**request)
      end
      critiques = observations.to_h do |role, observation|
        [role, observation[:text]]
      end
      "council0: " + critiques.values.map { |c| c[0, 100] }.join(" | ")
    rescue => e
      Log.out("council", "reply critique unavailable: #{e.class}", io: @io)
      nil
    end

    # Public compute is intentionally tool-free. Do not disclose explicit local
    # paths or operation requests merely because no private lead is configured.
    # Shell prefixes that still run the named command, as in `env TERM=x ssh host`.
    COMMAND_WRAPPERS = %q{(?:(?:env|sudo|doas|command|exec|nohup|time)\s+(?:\w+=\S*\s+)*)*}

    def private_request?(line)
      request = line.sub(/\A\s*(?:can|could|would) you\s+(?:please\s+)?/i, "")
      line.match?(%r{(?:\A|[\s"'(])(?:~/|/(?:Users|home|tmp|private|var|etc|mnt|Volumes|root|usr|opt|sdcard|storage)/|[A-Za-z]:[\\/])}i) ||
        request.match?(/\A\s*(?:please\s+)?#{COMMAND_WRAPPERS}(?:run|execute|cd|go to|work in|ssh|mutt|redeploy)\b/i) ||
        request.match?(/(?:&&|\|\||[;|])\s*#{COMMAND_WRAPPERS}(?:ssh|mutt|redeploy)\b/i) ||
        request.match?(/\A\s*(?:please\s+)?(?:edit|fix|repair|deploy|install|delete|remove|rename|move|read|open|inspect|list|check|review|search|write|create|update|play)\b.*(?:\b(?:local|locally|repo(?:sitory)?|checkout|project|directory|folder|file|script|command|terminal|ruby|zsh|git|pub6|master|rails|openbsd|studio|biz|soundcard)\b|\.[a-zA-Z0-9]{1,8}\b)/im) ||
        line.start_with?("/work")
    end

    def workspace_request(line)
      match = line.match(%r{\A(?:/work\s+|(?:go to|cd(?: into)?|work in)\s+)(?:"([^"]+)"|'([^']+)'|((?:~/|/)[^\s]+))\s+(?:and\s+)?(.+)\z}i)
      return unless match

      [match[1] || match[2] || match[3], match[4]]
    end

    def reset_conversation
      @voice&.stop
      @conversation = @workspace_agent = @workspace_root = nil
      @private_session = @workspace_blocked = false
      Log.out("master", "new conversation", io: @io)
    end

    def prepare_private_turn(line)
      @private_session = true
      return refused("model", "local task not sent to public compute; configure a private model") unless @provider_from_env
      return refused("model", "local task not sent to public compute; MASTER_AUTO_INSTALL_MODELS=1 allows local models") unless
        local_models? || confirm("prepare a local model for this private task")

      outcome = prepare_terminal_lead do
        @deferred_local = false
        code = converse(line)
        block_given? ? yield(code) : code
      end
      outcome.is_a?(Integer) ? outcome : finish(outcome, io: @io)
    end

    def workspace_turn(directory, task)
      # A refused switch must not leave a different workspace active.
      @workspace_agent = @workspace_root = nil
      @workspace_blocked = true
      unless @provider.respond_to?(:local_repair?) && @provider.local_repair?(@env)
        return refused("tool", "external directory work requires local inference; no public or attended relay access")
      end

      return refused("tool", "select an absolute directory") unless directory.start_with?("/", "~/")

      root = File.realpath(File.expand_path(directory))
      return refused("tool", "workspace must be a directory") unless File.directory?(root)
      return refused("tool", "select a narrower directory") if root == "/" || root == File.realpath(Dir.home)
      return refused("tool", "workspace not approved") unless confirm("allow local tools in #{root}")

      # New tools and history for this explicit workspace. Never widen the
      # repository tools or retain external file contents in its conversation.
      # Relative receipt paths must never collide with the repository ledger.
      workspace_id = Digest::SHA256.hexdigest(root)
      ledger = Ledger.new(dir: File.join(state_dir, "workspaces", workspace_id))
      tools = Tools.new(root: root, ledger:, confirm: method(:confirm), env: @env)
      @workspace_agent = Agent.new(provider: @provider, tools:, ledger:)
      @workspace_tools = tools
      @workspace_root = root
      @workspace_blocked = false
      @conversation = nil
      continue_workspace("Work in the selected directory. #{task}")
    rescue SystemCallError => error
      refused("tool", "workspace unavailable: #{error.class}")
    end

    def continue_workspace(task)
      outcome = @workspace_agent.run(task, scope: @workspace_root)
      @io.puts(outcome.reply)
      @voice&.speak(outcome.reply)
      finish(outcome)
    end

    def public_compute
      require_relative "provider"
      diagnostic = ->(message) { @public_attempts << message } if compact_terminal?
      @public_attempts ||= []
      @public_compute ||= PublicCompute.new(env: @env, io: @io, diagnostic:)
    end

    def public_reply(message)
      return refused("model", "inference prohibited on production") if production?
      return refused("model", "public compute disabled by MASTER_PUBLIC_COMPUTE=0") unless public_compute.enabled?

      @discovery_pending = false
      @public_attempts = []
      reply = public_compute.reply(message)
      @public_unavailable = reply.nil?
      unless reply
        detail = compact_terminal? ? "no public route answered; see /status" : CLI.no_route
        Log.out("model", "INCONCLUSIVE: #{detail}", io: @io)
        return EXIT_CODES.fetch("INCONCLUSIVE")
      end

      @io.puts(reply)
      @voice&.speak(reply)
      0
    end

    def prompt_line
      if @input.equal?($stdin) && @io.equal?($stdout) && @input.tty? && @io.tty?
        editor = line_editor
        # Enter submits; a bracketed paste stays one turn, newlines and all.
        return editor.readmultiline(shell_prompt, true) { true }&.strip if editor
      end
      @io.print(shell_prompt)
      @io.flush
      @input.gets&.strip
    end

    def terminal_completions(word, before)
      if before.empty?
        return SESSION_COMPLETIONS.map { |name| "/#{name}" }.select { |name| name.start_with?(word) }
      end
      return [] unless before.match?(%r{\A/read +\z}) && !production?

      require_relative "inspection_commands"
      RepoTools.tracked(@root).select do |path|
        path.valid_encoding? && path.start_with?(word) && !path.match?(/[[:cntrl:]]/)
      end
    rescue ArgumentError, SystemCallError
      []
    end

    def line_editor
      return @line_editor if defined?(@line_editor)

      require "reline"
      Reline.completion_proc = ->(word, before) { terminal_completions(word, before) }
      Reline.completion_append_character = " "
      Reline::HISTORY.clear
      @line_editor = Reline
    rescue LoadError
      @line_editor = nil
    end

    def compact_terminal? = @compact_terminal

    def boot_identity
      build = git_terminal("log", "-1", "--format=%h %ct")&.split
      @revision = build&.first
      version = File.read(File.join(ROOT, "VERSION")).strip
      if compact_terminal?
        revision = " (#{plain_terminal(@revision)})" if @revision
        return Log.out("master", "#{version}#{revision}; /help", io: @io)
      end

      stamp = build ? " ##{plain_terminal(@revision)}: #{Time.at(Integer(build[1])).strftime('%a %b %e %H:%M:%S %Z %Y')}" : ""
      @io.puts "MASTER #{version}#{stamp}"
      @io.puts "    #{plain_terminal(@env['USER'] || Process.uid)}@#{plain_terminal(Socket.gethostname)}:#{plain_terminal(@root)}"
      @io.puts "master0 at root: #{RUBY_DESCRIPTION}"
    end

    # Devices attach as a kernel dmesg reads: each unit names its parent, and
    # what is absent says "not configured" instead of vanishing.
    def boot_ready
      if compact_terminal?
        if production?
          Log.out("production", "inference, repair and scans refused", io: @io)
        elsif lane == "offline"
          Log.out("model", "none connected; /auth claude connects one, /check works without", io: @io)
        end
        return
      end

      c = Constitution.load
      @io.puts "soul0 at master0: constitution #{c.version} sha #{c.digest}, #{c.principle_names.size} principles"
      @io.puts "law0 at soul0: #{Law.all.size} detectors"
      route_lines.each { |line| @io.puts plain_terminal(line) }
      @io.puts(@voice ? "voice0 at master0: #{plain_terminal(@voice.engine)}" : %("voice" at master0 not configured))
      mic = Voice.microphone(@env)
      parent = @voice ? "voice0" : "master0"
      @io.puts(mic ? "mic0 at #{parent}: #{plain_terminal(mic)}" : %("microphone" at #{parent} not configured))
      @io.puts "production0 at master0: #{plain_terminal(Socket.gethostname)}; inference, repair and scans refused" if production?
      repair_status(attach: "master0")

      elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @boot_started) * 1000).round
      @io.puts "root on #{plain_terminal(File.basename(@root))}#{@revision ? " (#{plain_terminal(@revision)})" : ""} boot #{elapsed}ms"
    end

    def route_lines
      routes = model_routes
      if routes.empty?
        # The line that says the model route is absent must also say how a
        # route is obtained: a fresh machine is otherwise told only that the
        # task was refused, with the remedy living in a help page the boot
        # never showed.
        return [
          %("model route" at master0 not configured),
          "set MASTER_MODEL=provider:model, or MASTER_AUTO_INSTALL_MODELS=1 to prepare a local lead",
        ]
      end

      routes.each_with_index.map { |route, index| "route#{index} at master0: #{route}" }
    end

    def model_routes
      return ["#{@provider.label}, #{lane} text"] if @provider

      routes = @public_compute&.routes.to_a.map { |route| "#{route.label}, public text" }
      routes << "public text; discovery on first request" if routes.empty? && @discovery_pending
      routes << "local model, prepared on first private request" if @deferred_local
      routes
    end

    def production? = ProductionHost.detected?(env: @env)

    def home_relative(path)
      home = @env["HOME"].to_s
      home.empty? || !path.start_with?("#{home}/") ? path : "~#{path.delete_prefix(home)}"
    end

    def refused(unit, reason)
      Log.out(unit, "REFUSED: #{reason}", io: @io)
      EXIT_CODES.fetch("REFUSED")
    end

    # Context, then where text goes, then what the last turn did; "%" waits.
    # Plain text only: the report surface carries no colour.
    def shell_prompt
      parts = []
      parts << "#{plain_terminal(@env['USER'] || Process.uid)}@#{plain_terminal(Socket.gethostname)}!" if production?
      if @workspace_root
        parts << plain_terminal(home_relative(@workspace_root))
      elsif @workspace_blocked
        parts << "workspace-unavailable"
      elsif !compact_terminal?
        parts.concat(context_prompt)
      end
      parts << lane
      unless compact_terminal?
        parts << @last_failure if @last_failure
        parts << format("took %.1fs", @last_took) if @last_took && @last_took >= 2
      end
      parts << "%"
      "#{parts.join(' ')} "
    end

    def context_prompt
      cwd = Dir.pwd
      path = if cwd == @root || cwd.start_with?("#{@root}/")
               File.basename(@root) + cwd.delete_prefix(@root)
             else
               cwd
             end
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      if !@git_prompt_at || now - @git_prompt_at >= 5
        @git_prompt = git_terminal("status", "--porcelain=v1", "--branch", "--untracked-files=normal")
        @git_prompt_at = now
      end
      git = @git_prompt
      branch = git&.lines&.first&.delete_prefix("## ")&.strip&.split("...", 2)&.first
      branch = branch.delete_prefix("No commits yet on ") if branch
      branch = "detached" if branch == "HEAD (no branch)"
      branch = "#{branch}*" if branch && git.lines.drop(1).any?
      [plain_terminal(path), (plain_terminal(branch) if branch)].compact
    end

    def git_terminal(*args)
      return if ProductionHost.detected?(env: @env)

      output, exit_code = ProcessRunner.capture(["git", "--no-optional-locks", "-C", @root, *args], cwd: @root, timeout: 2)
      output if exit_code.zero?
    rescue SystemCallError
      nil
    end

    def plain_terminal(value) = value.to_s.scrub.gsub(/[[:cntrl:]]/, "?")

    def show_prompt(args)
      constitution = Constitution.load
      return show(constitution.system_prompt(full: args.include?("--full"))) unless args.include?("--spoken")
      if args.first == "--spoken" && args.size <= 2 && !args[1].to_s.start_with?("-")
        return show(constitution.spoken_text(args[1]))
      end

      @io.puts "usage: master prompt [--full | --spoken [SECTION]]"
      2
    rescue KeyError
      @io.puts "prompt: unknown constitution section #{args[1]}"
      2
    end

    def show(text)
      @io.print(text)
      0
    end

    def new_agent(full_prompt: false, max_steps: Agent::DEFAULT_MAX_STEPS, read_only: false, file_tools: false)
      council = Provider.council_from_env(@env) unless read_only
      Agent.new(provider: @provider, tools: @tools, ledger: @ledger, full_prompt: full_prompt, max_steps: max_steps,
                read_only: read_only, file_tools: file_tools, council: council, council_io: read_only ? nil : @io)
    end

    def finish(outcome, io: $stderr)
      # Keep buffered scan details ahead of the verdict when stdout and stderr
      # are redirected to the same transcript.
      @io.flush
      Log.out("master", "#{outcome.status} #{outcome.reason}", io:)
      @voice&.speak("#{outcome.status.downcase}. #{outcome.reason}") if outcome.reply.to_s.empty?
      EXIT_CODES.fetch(outcome.status)
    end

    def render_voice(args)
      return Result.new(status: "REFUSED", reason: "voice rendering prohibited on production", reply: "") if ProductionHost.detected?(env: @env)
      return render_speech(args.drop(1)) if args.first == "speech"
      return play_speech(args.drop(1)) if args.first == "say"

      unless args.size.between?(2, 3) && args.first == "render" && %w[cli web].include?(args.fetch(2, "cli"))
        return Result.new(status: "REFUSED", reason: "usage: master voice render PATH [cli|web]", reply: "")
      end

      require_relative "voice"
      path = File.expand_path(args[1])
      bytes = Voice::BootSound.render_file(path, surface: args.fetch(2, "cli").to_sym, env: @env)
      Result.new(status: "PASS", reason: "rendered #{bytes} WAV bytes at #{path}; audible quality unverified", reply: "")
    rescue ArgumentError, SystemCallError, IOError => e
      Result.new(status: "INCONCLUSIVE", reason: e.message, reply: "")
    end

    def render_speech(args)
      unless args.size.between?(1, 2) && %w[en nb].include?(args.fetch(1, "en"))
        return Result.new(status: "REFUSED", reason: "usage: master voice speech PATH [en|nb]", reply: "")
      end

      require_relative "voice"
      text = @input.read(Voice::MAX_SPEECH_BYTES + 1).to_s.dup.force_encoding(Encoding::UTF_8)
      return Result.new(status: "REFUSED", reason: "speech input must be UTF-8 text", reply: "") unless text.valid_encoding?

      path = File.expand_path(args.first)
      bytes = Voice::Speech.render_file(path, text: text, language: args.fetch(1, "en"), env: @env)
      Result.new(status: "PASS", reason: "rendered #{bytes} speech WAV bytes at #{path}; audible quality unverified", reply: "")
    end

    # The live terminal voice runs this in its own process group.
    def play_speech(args)
      unless args.size >= 3 && %w[en nb].include?(args.first) && args[1] == "--"
        return Result.new(status: "REFUSED", reason: "usage: master voice say [en|nb] -- TEXT", reply: "")
      end

      require_relative "voice"
      Voice::Speech.play(args.drop(2).join(" "), language: args.first, env: @env)
      Result.new(status: "PASS", reason: "reply played; audible quality unverified", reply: "")
    end

    def play_chime
      return Log.out("voice", "REFUSED: chime prohibited on production", io: @io) if ProductionHost.detected?(env: @env)
      return Log.out("voice", "REFUSED: interactive terminal required", io: @io) unless @input.tty?

      @voice&.stop
      require_relative "voice"
      played = Voice::BootSound.play(env: @env)
      Log.out("voice", played ? "Lysbue player completed; audible quality unverified" : "INCONCLUSIVE: local chime disabled or player unavailable", io: @io)
    rescue SystemCallError, IOError => e
      Log.out("voice", "INCONCLUSIVE: #{e.message}", io: @io)
    end

    # master voice browser CHARACTER — show a browser voice character preset:
    # rate/pitch contour, FM ratio, detune, gain and EQ tilt. Metadata only;
    # never synthesizes or transmits audio.
    def voice_browser(args)
      return Result.new(status: "REFUSED", reason: "browser voice presets are prohibited on production", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master voice browser CHARACTER", reply: "") unless args.one?

      require_relative "voice"
      preset = Voice.browser_voice(args.first)
      return Result.new(status: "REFUSED", reason: "no browser voice preset for #{args.first}", reply: "") unless preset

      Result.new(status: "PASS", reason: "#{args.first}: rate=#{preset['rate']} pitch=#{preset['pitch']} ratio=#{preset['ratio']} detune=#{preset['detune_cents']}c gain=#{preset['gain']} eq_low=#{preset.fetch('eq_tilt', {})['low']} eq_high=#{preset.fetch('eq_tilt', {})['high']}", reply: "")
    end

    # master voice-preset TEMPERATURE — show a default voice temperature
    # preset: base rate/pitch offset applied before per-sentence contours.
    # Metadata only; never synthesizes or transmits audio.
    def voice_preset(args)
      return Result.new(status: "REFUSED", reason: "voice presets are prohibited on production", reply: "") if ProductionHost.detected?(env: @env)
      return Result.new(status: "REFUSED", reason: "usage: master voice-preset TEMPERATURE", reply: "") unless args.one?

      require_relative "voice"
      preset = Voice.voice_preset(args.first)
      Result.new(status: "PASS", reason: "#{args.first}: rate=#{preset['rate']} pitch=#{preset['pitch']}", reply: "")
    end

    # master voice-tone [TONE] — show the voice tone filter chain. With no
    # argument, shows the effective chain for MASTER_VOICE_TONE. The doubler
    # and the room ship on as the default; ionosphere, midnight and shortwave
    # are one env var away. Metadata only; never synthesizes or transmits audio.
    def voice_tone(args)
      return Result.new(status: "REFUSED", reason: "voice tones are prohibited on production", reply: "") if ProductionHost.detected?(env: @env)

      require_relative "voice"
      name = args.first || @env["MASTER_VOICE_TONE"] || "default"
      chain = Voice.voice_tone(name)
      return Result.new(status: "REFUSED", reason: "no voice tone for #{name}", reply: "") unless chain

      Result.new(status: "PASS", reason: "#{name}: #{chain}", reply: "")
    end

    def listen
      return Log.out("voice", "REFUSED: microphone unavailable on production", io: @io) if ProductionHost.detected?(env: @env)
      return Log.out("voice", "REFUSED: an interactive terminal is required", io: @io) unless @input.tty?

      text = Voice.transcribe(env: @env, io: @io)
      return unless text

      @io.puts "voice0: #{plain_terminal(text)}"
      @io.print "voice0: send as conversation? [y/N] "
      @io.flush
      return unless @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)

      # Speech is conversation, never a slash command or approval response.
      converse(text)
    end

    def toggle_voice
      @voice&.stop
      @voice = @voice ? nil : Voice.from_env(@env.to_h.merge("MASTER_TTS" => "1"))
      Log.out("voice", @voice ? "on: #{@voice.engine}" : "off")
    end

    # Anything that reaches here mutates the checkout: read-only commands ran
    # unasked and destructive ones were refused before this. The prompt says so,
    # and the provenance lands in the run receipt.
    def confirm(cmd)
      return "master_yes" if @env["MASTER_YES"] == "1"
      return false unless @input.respond_to?(:tty?) && @input.tty?

      $stderr.print("tool0: approve write: #{cmd} [y/N] ")
      @input.gets.to_s.strip.match?(/\Ay(es)?\z/i) ? "operator" : false
    end

    def project_root
      out, ok = Open3.capture2("git", "rev-parse", "--show-toplevel", err: File::NULL)
      ok.success? ? out.strip : Dir.pwd
    end

    def state_dir
      return @state_dir if @state_dir

      base = @env["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state")
      File.join(base, "master", "#{File.basename(@root)}-#{Digest::SHA256.hexdigest(@root)[0, 8]}")
    end

    # Pairing state lives per checkout under the XDG state directory.
    # A pairing is a lifecycle record: issued_at and status. No secrets.
    def pairings_path
      dir = File.join(state_dir, "pairings")
      FileUtils.mkdir_p(dir, mode: 0o700)
      File.join(dir, "pairings.json")
    end

    def load_pairings(path)
      return {} unless File.file?(path)
      JSON.parse(File.read(path, encoding: "UTF-8"))
    rescue JSON::ParserError
      {}
    end

    def save_pairings(path, pairings)
      dir = File.dirname(path)
      FileUtils.mkdir_p(dir, mode: 0o700)
      File.write(path, JSON.generate(pairings), mode: "w")
    end
  end

  # A private, byte-exact archive of a committed tree, never the working copy.
  module Snapshot
    SCOPES = %w[MASTER RAILS OPENBSD STUDIO BIZ].freeze
    module_function

    def run(args, root:, env: ENV, io: $stdout)
      return result("REFUSED", "snapshots are prohibited on production") if ProductionHost.detected?(env: env)

      destination, scope = args
      unless args.size.between?(1, 2) && destination.end_with?(".tgz") && (scope.nil? || SCOPES.include?(scope))
        return result("REFUSED", "usage: master snapshot OUTPUT.tgz [MASTER|RAILS|OPENBSD|STUDIO|BIZ]")
      end

      root = File.realpath(root)
      destination = outside(root, destination)
      revision = git(root, "rev-parse", "--verify", "HEAD^{commit}").strip
      format = git(root, "rev-parse", "--show-object-format").strip
      digest = { "sha1" => Digest::SHA1, "sha256" => Digest::SHA256 }.fetch(format)
      selection = scope ? ["--", scope] : []
      expected = inventory(root, revision, selection)
      raise ArgumentError, "empty snapshot scope" if expected.empty?

      checksum = write(root, destination, revision, selection, expected, digest)
      io.puts "snapshot0: revision: #{revision}"
      io.puts "snapshot0: files: #{expected.size}"
      io.puts "snapshot0: sha256: #{checksum}"
      io.puts "snapshot0: path: #{destination}"
      result("PASS", "committed source verified; uncommitted changes and runtime data excluded")
    rescue ArgumentError, KeyError, IOError, SystemCallError, Gem::Package::TarInvalidError, Zlib::Error => error
      result("INCONCLUSIVE", error.message)
    end

    def outside(root, destination)
      path = File.expand_path(destination)
      path = File.join(File.realpath(File.dirname(path)), File.basename(path))
      raise ArgumentError, "snapshot must live outside checkout" if path == root || path.start_with?("#{root}/")
      raise ArgumentError, "snapshot destination already exists" if File.exist?(path) || File.symlink?(path)

      path
    end

    def git(root, *args)
      output, error, status = Open3.capture3("git", "--no-replace-objects", "-C", root, *args, binmode: true)
      raise IOError, "git #{args.first} failed: #{error.strip}" unless status.success?

      output
    end

    def inventory(root, revision, selection)
      git(root, "ls-tree", "-r", "-z", "--full-tree", revision, *selection).split("\0").to_h do |line|
        metadata, path = line.split("\t", 2)
        mode, type, oid = metadata.split(" ")
        raise ArgumentError, "unsupported Git entry: #{path.inspect}" unless type == "blob" && %w[100644 100755 120000].include?(mode)

        [path, [mode, oid]]
      end
    end

    def write(root, destination, revision, selection, expected, digest)
      Tempfile.create(["master-snapshot-", ".tar"]) do |tar|
        git(root, "-c", "tar.umask=0022", "archive", "--format=tar", "--output=#{tar.path}", revision, *selection)
        Tempfile.create([".master-snapshot-", ".tgz"], File.dirname(destination)) do |output|
          output.binmode
          gzip = Zlib::GzipWriter.new(output)
          gzip.mtime = 0
          File.open(tar.path, "rb") { |input| IO.copy_stream(input, gzip) }
          gzip.finish
          output.flush
          output.fsync
          verify(output.path, expected, digest)
          checksum = Digest::SHA256.file(output.path).hexdigest
          # Linking the verified temporary inode publishes without overwriting an existing path.
          File.link(output.path, destination)
          checksum
        end
      end
    end

    def verify(path, expected, digest)
      remaining = expected.dup
      paths = nil
      Zlib::GzipReader.open(path) do |gzip|
        Gem::Package::TarReader.new(gzip).each do |entry|
          next if entry.header.typeflag == "g"

          if entry.header.typeflag == "x"
            raise IOError, "consecutive archive path headers" if paths

            paths = pax_paths(entry)
            next
          end
          name, link = paths&.values_at("path", "linkpath")
          paths = nil
          next if entry.directory? && !link

          name ||= entry.full_name.b
          mode, oid = remaining.delete(name) || raise(IOError, "unexpected archive entry: #{name.inspect}")
          actual = blob_digest(entry, mode, digest, link:)
          raise IOError, "archive bytes differ: #{name.inspect}" unless actual == oid
        end
        gzip.read # Consume and validate gzip trailer, including its CRC.
      end
      raise IOError, "archive path header lacks an entry" if paths
      raise IOError, "archive omitted #{remaining.size} Git entries" unless remaining.empty?
    end

    # Git puts paths too long for ustar into separate byte-counted PAX records.
    # Apply only its path overrides; unsupported metadata cannot change proof.
    def pax_paths(entry)
      raise IOError, "oversized archive path header" if entry.header.size > 65_536

      bytes = entry.read.to_s.b
      raise IOError, "empty archive path header" if bytes.empty?

      paths = {}
      offset = 0
      while offset < bytes.bytesize
        length = /\G([1-9][0-9]{0,4}) /.match(bytes, offset)
        raise IOError, "invalid archive path record length" unless length

        boundary = offset + length[1].to_i
        size = boundary - length.end(0)
        raise IOError, "invalid archive path record" unless size.positive? && boundary <= bytes.bytesize

        record = bytes.byteslice(length.end(0), size)
        raise IOError, "invalid archive path record" unless record.end_with?("\n")

        key, separator, value = record.delete_suffix("\n").partition("=")
        unless %w[path linkpath].include?(key) && !paths.key?(key) && separator == "=" && !value.empty?
          raise IOError, "unsupported archive path record"
        end
        paths[key] = value
        offset = boundary
      end
      paths
    end

    def blob_digest(entry, mode, digest, link: nil)
      if mode == "120000"
        raise IOError, "archive entry is not a symlink" unless entry.header.typeflag == "2"

        target = link || entry.header.linkname.b
        return digest.hexdigest("blob #{target.bytesize}\0".b + target)
      end
      raise IOError, "archive entry mode differs" unless !link && entry.file? && (entry.header.mode & 0o777) == mode.to_i(8) & 0o777

      hash = digest.new
      hash.update("blob #{entry.header.size}\0")
      hash.update(entry.read(65_536)) until entry.eof?
      hash.hexdigest
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
