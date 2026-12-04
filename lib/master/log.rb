# frozen_string_literal: true

module Master
  # dmesg-style transcript: one factual line per event, "unit0: fact".
  module Log
    module_function

    def out(unit, fact, io: $stderr)
      io.puts("#{unit}0: #{fact}")
    end
  end
end
