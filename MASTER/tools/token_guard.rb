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
      abort("token-guard: secret_in_source detector missing") unless LAW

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
      state = { path: nil, line: nil, in_hunk: false }
      added = []
      diff.each_line { |raw| parse_line(raw, state, added) }
      added
    end

    def parse_line(raw, state, added)
      case raw
      when /\Adiff --git / then state[:in_hunk] = false
      when /\A\+\+\+ / then parse_header(raw, state, added)
      when /\A@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/
        state[:line] = Regexp.last_match(1).to_i
        state[:in_hunk] = true
      when /\A\+/
        return unless state[:in_hunk]

        add_line(added, state, raw)
        state[:line] += 1 if state[:line]
      when /\A-/ then nil
      when /\A / then state[:line] += 1 if state[:line]
      end
    end

    def parse_header(raw, state, added)
      unless state[:in_hunk]
        state[:path] = unquote(raw.sub(/\A\+\+\+ /, "").chomp)
        return
      end
      add_line(added, state, raw)
      state[:line] += 1 if state[:line]
    end

    def add_line(added, state, raw)
      return unless state[:path] && state[:line]

      added << [state[:path], state[:line], raw.delete_prefix("+").chomp]
    end

    def unquote(raw)
      path = raw.sub(%r{\Ab/}, "")
      return path unless path.start_with?('"') && path.end_with?('"')

      path[1..-2].gsub(/\\(["\\])/, '\1').gsub("\\t", "\t").gsub("\\n", "\n")
    end

    def finding(path, line, text)
      return if path.nil? || path.start_with?(FIXTURES)

      LAW.check(path, text).each do |hit|
        return "#{path}:#{line}: #{hit.law} (#{hit.principle}) #{hit.message}"
      end
      nil
    end
  end
end

if $PROGRAM_NAME == __FILE__
  range = nil
  args = ARGV.dup
  while (arg = args.shift)
    case arg
    when "--range" then range = args.shift or abort("token-guard: --range needs a revision range")
    else abort("token-guard: unknown argument #{arg}")
    end
  end
  exit(Master::TokenGuard.new(range: range).run ? 0 : 1)
end
