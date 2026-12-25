#!/usr/bin/env ruby
# frozen_string_literal: true

# Canonical STUDIO selfie entrypoint. With no arguments, preflight each subject
# independently, then render four takes only for subjects whose own consent and
# pinned-model checks pass. A blocked subject does not block the others.
require "json"
require "rbconfig"
require_relative "../../repligen/subprocess"
require_relative "review_gate"

def review_paths(result)
  return result.select { |path| path.is_a?(String) } if result.is_a?(Array)
  return [] unless result.is_a?(Hash)

  subjects = result["subjects"]
  if subjects.is_a?(Hash)
    return subjects.values.flatten.select { |path| path.is_a?(String) }
  end
  if result["still"].is_a?(String)
    return [result["still"]]
  end

  []
end

script = File.expand_path("photograph.rb", __dir__)
arguments = ARGV.empty? ? %w[--all-subjects --count 4] : ARGV
environment = Studio::Subprocess.environment
stdout, stderr, status = Studio::Subprocess.capture3(environment, RbConfig.ruby, script, *arguments, timeout: 1800)
$stdout.write(stdout)
$stderr.write(stderr) unless stderr.to_s.empty?
exit(status.exitstatus || 1) unless status.success?

skip_review = ENV["STUDIO_SKIP_REVIEW"] == "1" || (arguments & %w[--models --check-model --help -h --animate]).any?
unless skip_review
  result = begin
    JSON.parse(stdout)
  rescue JSON::ParserError
    JSON.parse(stdout.lines.reverse.find { |line| line.strip.start_with?("{", "[") } || "{}")
  end
  review = Studio::Visual::ReviewGate.new.run(paths: review_paths(result))
  puts JSON.pretty_generate(review)
  exit 3 if review["status"] == "REVIEW_BLOCKED"
end
