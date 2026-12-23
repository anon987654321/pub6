# frozen_string_literal: true

module Master
  # Which failing cases a run inherited, fixed or introduced. Counts alone
  # cannot say that a repair fixed one test and broke another, so read the
  # suite's own failure blocks and compare them by name.
  module TestDelta
    CASE = /^\s*\d+\) (?:Failure|Error):\n\s*([A-Za-z0-9_:]+)#(\w+)/

    module_function

    def failing_cases(output)
      output.to_s.scan(CASE).map { |klass, name| "#{klass}##{name}" }.uniq
    end

    # nil when neither run reported an output, so a first run is not a delta.
    def compare(parent_output, child_output)
      return nil if parent_output.nil? && child_output.nil?

      parent = failing_cases(parent_output)
      child = failing_cases(child_output)
      { inherited: child & parent, fixed: parent - child, introduced: child - parent }
    end

    def line(delta)
      return nil unless delta

      parts = ["#{delta[:inherited].size} inherited", "#{delta[:introduced].size} new",
               "#{delta[:fixed].size} fixed"]
      text = parts.join(", ")
      return text if delta[:introduced].empty? && delta[:fixed].empty?

      named = (delta[:introduced] + delta[:fixed]).first(3).join(", ")
      "#{text} (#{named})"
    end
  end
end
