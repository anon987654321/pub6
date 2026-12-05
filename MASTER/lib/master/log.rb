# frozen_string_literal: true

module Master
  # dmesg-style transcript: one factual line per event, "unit0: fact".
  module Log
    module_function

    def out(unit, fact, io: $stderr)
      io.puts("#{unit}0: #{fact}")
    end

    # Detector finding on the same channel shape as other events.
    def finding(finding, io: $stderr)
      out("law", finding.to_s, io: io)
    end
  end
end
