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
    # Explicit, so that no local Git setting can hide or rename what is scanned.
    PLAIN = %w[-p --no-color --no-ext-diff --no-textconv --no-relative --unified=0 --src-prefix=a/ --dst-prefix=b/].freeze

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

    # A push publishes every commit, so each is read: comparing only its ends
    # would miss a credential added by one commit and removed by the next.
    def added_lines
      diff = if @range
               git("log", "--format=", "--no-show-signature", "--diff-merges=remerge", *PLAIN, @range)
             else
               git("diff", "--cached", *PLAIN)
             end
      state = { path: nil, line: nil, in_hunk: false }
      added = []
      diff.scrub.each_line { |raw| parse_line(raw, state, added) }
      added
    end

    def git(*args)
      out, status = Open3.capture2("git", "-C", @root, "-c", "core.quotePath=false", *args)
      abort("token-guard: git #{args.join(' ')} failed") unless status.success?
      out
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

    # Git quotes a name that holds a quote, a backslash or a control character.
    def unquote(raw)
      name = raw.chomp("\t")
      name = name[1..-2].gsub(/\\(["\\])/, '\1').gsub("\\t", "\t").gsub("\\n", "\n") if name.match?(/\A".*"\z/)
      name.delete_prefix("b/")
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
