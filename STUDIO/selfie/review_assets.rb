#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require_relative "review_gate"

paths = ARGV.empty? ? nil : ARGV
result = Studio::Visual::ReviewGate.new.run(paths: paths)
puts JSON.pretty_generate(result)
exit(result["status"] == "REVIEW_BLOCKED" ? 3 : 0)
