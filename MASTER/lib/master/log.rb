# frozen_string_literal: true

module Master
  # dmesg-style transcript: one factual line per event, "unit0: fact".
  module Log
    module_function

    def out(unit, fact, io: $stderr)
      io.puts("#{unit.to_s.downcase}0: #{fact}")
    end

    # A transcript line that carries its own label ("claims: none"), so the
    # caller's words are the whole line rather than a unit and a fact.
    def line(fact, io: $stderr)
      io.puts(fact)
    end

    def finding(finding, io: $stderr)
      out("law", finding.to_s, io: io)
    end
  end
end
