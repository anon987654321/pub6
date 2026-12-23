# frozen_string_literal: true

require "json"
require_relative "todo"

module Master
  # `master todo`: the TODO ledger asked by gate instead of read end to end.
  # Read-only, no model, no changes.
  module TodoCommands
    TODO_USAGE = "usage: master todo [--ready|--audit|--json|--gate NAME|--all|--duplicates|--archive]"

    def todo(args)
      return Result.new(status: "REFUSED", reason: "repository scans are prohibited on vm23", reply: "") if ProductionHost.detected?(env: @env)

      ledger = Todo.new(todo_path: File.join(@root, "MASTER", "TODO.md"),
                        gates_path: File.join(@root, "MASTER", "data", "todo_gates.yml"))
      case args.first
      when nil then todo_summary(ledger)
      when "--ready" then todo_rows(ledger.ready, "ready on this host")
      when "--audit" then todo_audit(ledger)
      when "--json" then todo_json(ledger)
      when "--gate" then todo_gate(ledger, args.fetch(1, nil))
      when "--all" then todo_repository
      when "--duplicates" then todo_duplicates
      when "--archive" then todo_archive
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

    # The root ledger repeats rows the owner ledgers already carry. Each
    # repeat is named with the ledger that owns it, so a supersede pass can
    # point at it instead of leaving two open copies of one task.
    def todo_duplicates
      root_todo = File.join(@root, "TODO.md")
      root = Todo.new(todo_path: root_todo, gates_path: gates_path(root_todo))
      owners = tree_ledgers.flat_map { |label, ledger| ledger.rows.map { |row| [label, row] } }
      matches = root.open_rows.filter_map do |row|
        owner = owners.find { |_, candidate| Todo.same_task?(row.title, candidate.title) }
        [row, owner] if owner
      end
      matches.each { |row, owner| Log.out("todo", duplicate_line(row, [owner]), io: @io) }
      reason = "#{matches.size} root rows repeat a row another ledger owns"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    # Repeat rows belong in the archive, not in a ledger somebody reads as work
    # to do. The move is a removal here and an append there; nothing is dropped.
    def todo_archive
      root_todo = File.join(@root, "TODO.md")
      root = Todo.new(todo_path: root_todo, gates_path: gates_path(root_todo))
      owners = tree_ledgers.flat_map { |label, ledger| ledger.rows.map { |row| [label, row] } }
      matches = root.open_rows.filter_map do |row|
        owner = owners.find { |_, candidate| Todo.same_task?(row.title, candidate.title) }
        [row, owner] if owner
      end
      reason = "#{matches.size} root rows repeat a row another ledger owns"
      if matches.empty?
        Log.out("todo", "nothing to archive; #{reason}", io: @io)
        return Result.new(status: "PASS", reason: "nothing to archive; #{reason}", reply: reason)
      end

      archive = File.join(@root, "MASTER", "TODO.archive.md")
      File.open(archive, "a") do |file|
        file.puts("\n## Moved #{Time.now.strftime('%Y-%m-%d')}\n")
        matches.each { |row, (label, owner)| file.puts(archive_line(row, label, owner)) }
      end
      drop_rows(root_todo, matches.map(&:first))
      Log.out("todo", "archived #{matches.size} root rows; #{reason}", io: @io)
      Result.new(status: "PASS", reason: "archived #{matches.size} root rows; #{reason}",
                 reply: "archived #{matches.size} root rows")
    end

    def archive_line(row, label, owner)
      state = owner.open? ? "open there" : "done there"
      title = row.title.sub(/\s+[—–-]\s+[a-z][a-z-]*\s*\z/, "")
      "- [ ] #{title} — moved: #{label}/TODO.md (line #{owner.line}, #{state})"
    end

    # A row spans its line and the indented lines under it.
    def drop_rows(path, rows)
      lines = File.readlines(path)
      drop = rows.flat_map do |row|
        index = row.line - 1
        last = index
        last += 1 while lines[last + 1]&.match?(/\A\s{2,}\S/) && !lines[last + 1].match?(/\A\s*-\s*\[/)
        (index..last).to_a
      end
      File.write(path, (lines.each_with_index.reject { |_, index| drop.include?(index) }.map(&:first)).join)
    end

    def duplicate_line(row, owners)
      label, owner = owners.first
      "line #{row.line}: #{row.title[0, 60]} -> #{label}/TODO.md (line #{owner.line})"
    end

    def tree_ledgers
      Dir.glob(File.join(@root, "*/TODO.md")).sort.to_h do |path|
        label = path.delete_prefix(File.join(@root, "/")).delete_suffix("/TODO.md")
        [label, Todo.new(todo_path: path, gates_path: gates_path(path))]
      end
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

      File.join(@root, "MASTER", "data", "todo_gates.yml")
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
