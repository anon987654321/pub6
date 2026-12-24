# frozen_string_literal: true

require "set"
require "yaml"

module Master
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
end
