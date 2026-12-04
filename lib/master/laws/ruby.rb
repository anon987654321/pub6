# frozen_string_literal: true

module Master
  Law.define("ruby_silent_rescue", principle: "NO_SILENT_RESCUE", files: ["*.rb", "Rakefile"]) do |text|
    lines = text.lines
    lines.each_with_index.filter_map do |line, i|
      if line.match?(/\srescue\s+nil\s*$/)
        [i + 1, "rescue nil swallows every error"]
      elsif line.match?(/^\s*rescue\b/)
        body = lines[(i + 1)..].find { |l| !l.strip.empty? }.to_s
        [i + 1, "empty rescue block swallows the error"] if body.match?(/^\s*(end|ensure|else)\b/)
      end
    end
  end

  Law.define("ruby_unsafe_call", principle: "UNSAFE_CALLS", files: ["*.rb", "Rakefile"]) do |text|
    # eva[l] keeps this detector from matching its own source.
    eval_call = /(?<![.\w])eva[l](\(|\s+(["'][^"']*["']|[@a-z_][\w@.]*)\s*(\)|,|#|$))/
    shell_call = /\b(system|exec|spawn)\s*\(?\s*"[^"]*#\{/
    backtick = /`[^`]*#\{|%x[({\[][^)}\]]*#\{/
    quoted = /"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/
    text.each_line.with_index(1).filter_map do |line, n|
      next if !line.valid_encoding? || line.match?(/\A\s*#/)

      code = line.gsub(quoted, '""')
      [n, "eval or a shell command built from interpolated input"] if
        eval_call.match?(code) || shell_call.match?(line) || backtick.match?(code)
    end
  end

  Law.define("ruby_sql_string", principle: "UNSAFE_CALLS", files: ["*.rb"]) do |text|
    pattern = /\.(where|order|group|having|joins|select|find_by_sql|pluck|exists\?)\s*\(\s*"[^"]*#\{/
    Law.matching(text, pattern, "SQL built by string interpolation; use bound parameters")
  end

  Law.define("ruby_debugger", principle: "LINT_BEAUTIFY", files: ["*.rb", "*.erb"]) do |text|
    Law.matching(text, /^\s*(binding\.(pry|irb)|byebug|debugger)\b/, "debugger call left in source")
  end

  Law.define("ruby_long_method", principle: "BOUNDED_LOAD", files: ["*.rb"]) do |text|
    limit = 25
    lines = text.lines
    lines.each_with_index.filter_map do |line, i|
      indent = line[/\A(\s*)def\s+[\w.?!=\[\]<>+-]+(\(.*\))?\s*(#.*)?\z/, 1]
      next unless indent

      length = lines[(i + 1)..].index { |l| l.match?(/\A#{indent}end\b/) }
      [i + 1, "method is #{length + 2} lines (limit #{limit})"] if length && length + 2 > limit
    end
  end

  Law.define("long_file", principle: "BOUNDED_LOAD",
                          files: ["*.{rb,js,mjs,ts,css,scss,sh,zsh,erb,py}"]) do |text|
    count = text.lines.size
    [[1, "file is #{count} lines (limit 300); split it by concept"]] if count > 300
  end
end
