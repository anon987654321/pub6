#!/usr/bin/env ruby
# frozen_string_literal: true

# Refuse a commit or push whose added lines contain a credential.
# Reuses the secret_in_source detector so this gate and `master check` agree.
#
#   ruby MASTER/tools/token_guard.rb                 # staged changes (pre-commit)
#   ruby MASTER/tools/token_guard.rb --range RANGE   # pushed commits (pre-push)
#
# Only the path, line and law message are printed; the candidate value is not.

require "open3"
require_relative "../lib/master"

module Master
  class TokenGuard
    FIXTURES = "MASTER/test/fixtures/"
    LAW = Law.all.find { |law| law.id == "secret_in_source" }

    def initialize(range: nil, root: Dir.pwd)
      @range = range
      @root = root
    end

    def run
      findings = added_lines.filter_map { |path, line, text| finding(path, line, text) }
      findings.each { |message| warn message }
      findings.empty?
    end

    private

    def added_lines
      diff = @range&.include?("..") ? git("diff", "--no-color", "--unified=0", @range) : diff_for_range
      parse(diff)
    end

    def diff_for_range
      return git("diff", "--cached", "--no-color", "--unified=0") unless @range

      git("log", "-p", "--format=", "--no-color", "--unified=0", @range)
    end

    def git(*args)
      out, status = Open3.capture2e("git", "-C", @root, *args)
      abort("token-guard: git #{args.join(' ')} failed") unless status.success?
      out
    end

    def parse(diff)
      path = nil
      line = nil
      added = []
      diff.each_line do |raw|
        case raw
        when /\A\+\+\+ (.+)\n\z/ then path = unquote(Regexp.last_match(1))
        when /\A@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/ then line = Regexp.last_match(1).to_i
        when /\A\+/ then
          next if raw.start_with?("+++")

          added << [path, line, raw.delete_prefix("+").chomp] if path && line
          line += 1 if line
        when /\A-/ then nil
        when /\A / then line += 1 if line
        end
      end
      added
    end

    def unquote(raw)
      path = raw.sub(%r{\Ab/}, "")
      return path unless path.start_with?('"') && path.end_with?('"')

      path[1..-2].gsub(/\\(["\\])/, '\1').gsub("\\t", "\t").gsub("\\n", "\n")
    end

    def finding(path, line, text)
      return if path.nil? || path.start_with?(FIXTURES) || LAW.nil?

      LAW.check(path, text).each do |hit|
        return "#{path}:#{line}: #{hit.law} (#{hit.principle}) #{hit.message}"
      end
      nil
    end
  end
end

range = nil
args = ARGV.dup
while (arg = args.shift)
  case arg
  when "--range" then range = args.shift or abort("token-guard: --range needs a revision range")
  else abort("token-guard: unknown argument #{arg}")
  end
end
exit(Master::TokenGuard.new(range: range).run ? 0 : 1)
