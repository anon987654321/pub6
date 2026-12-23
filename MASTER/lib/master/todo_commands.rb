# frozen_string_literal: true

require "json"
require_relative "todo"

module Master
  # `master todo`: the TODO ledger asked by gate instead of read end to end.
  # Read-only, no model, no changes.
  module TodoCommands
    TODO_USAGE = "usage: master todo [--ready|--audit|--json|--gate NAME|--all]"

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
      totals.sort.each { |gate, counts| Log.out("todo", "#{gate}: #{counts.fetch(:open)} open, #{counts.fetch(:done)} done", io: @io) }
      open = totals.values.sum { |counts| counts.fetch(:open) }
      reason = "#{open} open across #{files.size} TODO files; #{totals.fetch('none', { open: 0 }).fetch(:open)} ready on this host"
      Log.out("todo", reason, io: @io)
      Result.new(status: "PASS", reason: reason, reply: reason)
    end

    def count_ledger(path, totals)
      ledger = Todo.new(todo_path: path, gates_path: File.join(@root, "MASTER", "data", "todo_gates.yml"))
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
      @io.puts(JSON.generate(rows))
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
