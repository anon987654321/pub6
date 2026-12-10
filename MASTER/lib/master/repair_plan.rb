# frozen_string_literal: true

module Master
  # Turns a ruby_long_method finding into a mechanical extraction plan:
  # blank-line-separated top-level blocks of the body become candidate
  # helpers. The plan is advisory scaffolding for the model pass, which
  # still names helpers properly and proves behavior with suites.
  module RepairPlan
    module_function

    def blocks(source_lines, def_line)
      return [] unless source_lines[def_line - 1]&.match?(/\A\s*def\s/)

      indent = source_lines[def_line - 1][/(\A\s*)/, 1]
      finish = def_line
      finish += 1 while finish < source_lines.size && source_lines[finish].rstrip != "#{indent}end"
      split_blocks(source_lines[def_line...finish], def_line + 1)
    end

    def split_blocks(body, offset)
      blocks = []
      current = []
      body.each_with_index do |line, index|
        if line.strip.empty?
          flush(blocks, current, offset + index - current.size)
          current = []
        else
          current << line
        end
      end
      flush(blocks, current, offset + body.size - current.size)
      blocks
    end

    def flush(blocks, current, start_line)
      return if current.size < 3

      anchor = current.first.strip[/\A(\w+)/, 1] || "body"
      blocks << { name: anchor, first_line: start_line, body_lines: current.size }
    end
  end
end
