# frozen_string_literal: true

require "json"
require_relative "todo"

module Master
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
end
