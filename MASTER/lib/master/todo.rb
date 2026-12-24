# frozen_string_literal: true

require "yaml"

module Master
  # TODO.md (the repository root ledger) read as a ledger: every open row
  # resolves to the gate it waits for, so a session can ask which rows this
  # host can act on instead of reading the whole file.
  #
  # A row may declare its gate inline ("- [ ] `android_consent_ux` — device");
  # otherwise the section default in data/todo_gates.yml applies. An explicit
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

    Row = Struct.new(:id, :title, :state, :section, :declared, :gate, :origin, :line, keyword_init: true) do
      def open? = state == " "
      def done? = state == "x"
    end

    attr_reader :rows, :vocabulary

    def initialize(todo_path:, gates_path:)
      @todo_path = todo_path
      config = YAML.safe_load_file(gates_path) || {}
      @vocabulary = config.fetch("vocabulary", {})
      @sections = config.fetch("sections", {})
      @overrides = config.fetch("overrides", {})
      @default = config.fetch("default", nil)
      @rows = parse
      @rows.each { |row| resolve(row) }
    end

    # Two rows about the same work compare equal once the qualifier after the
    # first dash or bracket is dropped, case and punctuation go, and only the
    # leading words remain.
    def self.normalized_title(title)
      title.split(/[—(]/).first.to_s.downcase.gsub(/[^a-z0-9 ]/, " ").split.first(12).join(" ")
    end

    # A row that lands with its evidence appended keeps its opening words, so a
    # title that opens another title, both cut to twelve words, is the same task.
    # Titles of a few words are left alone: they open too much to be evidence.
    MINIMUM_TITLE = 20

    def self.same_task?(left, right)
      a = normalized_title(left)
      b = normalized_title(right)
      shorter, longer = [a, b].sort_by(&:length)
      shorter.length >= MINIMUM_TITLE && shorter.split.size >= 4 && longer.start_with?(shorter)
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

    def audit
      problems = []
      rows.each do |row|
        problems << "line #{row.line}: unknown gate #{row.declared.inspect} on #{row.id}" if row.declared && !vocabulary.key?(row.declared)
        problems << "line #{row.line}: open row has no gate: #{row.id}" if row.open? && row.gate.nil?
      end
      (@overrides.keys - rows.map(&:id)).each { |id| problems << "override names a row that no longer exists: #{id}" }
      (@sections.values + @overrides.values).uniq.reject { |name| vocabulary.key?(name) }.each do |name|
        problems << "unknown gate in data/todo_gates.yml: #{name}"
      end
      problems
    end

    # A wrapped row keeps its text on indented lines below the marker. The gate
    # a long row declares can land on the last of those lines, so the row is
    # read whole; otherwise the row resolves to its section default and hides
    # the gate it names.
    CONTINUATION = /\A\s{2,}\S/

    private

    def parse
      rows = []
      section = nil
      fenced = false
      current = nil
      File.readlines(@todo_path, chomp: true).each_with_index do |line, index|
        if line.match?(FENCE)
          fenced = !fenced
          next
        end
        next if fenced

        if (heading = line.match(HEADING))
          section = heading[:title]
          current = nil
          next
        end
        current = consume(line, section, index, current, rows)
      end
      rows
    end

    # A row owns the indented lines that follow it, so the gate it declares can
    # sit on any of them. Returning the open row keeps that scope for the next
    # line without a second pass over the file.
    def consume(line, section, index, current, rows)
      if (row = line.match(ROW))
        rows << build_row(row, section, index + 1)
        return rows.last
      end
      return nil unless current && line.match?(CONTINUATION)

      extend_row(current, line)
      current
    end

    def build_row(row, section, line)
      body = row[:body]
      declared = inline_gate(body)
      Row.new(id: identifier(body), title: body, state: row[:state], section: section,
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
