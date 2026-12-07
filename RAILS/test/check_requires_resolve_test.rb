# frozen_string_literal: true

require "minitest/autorun"

# Every check must be able to load itself.
#
# `rails_runtime` required "lib/production" for months after that file moved to
# "lib/production" — the checks are sorted into live/rendered/source/ and a flat
# research/source and this was the one caller the move missed. It failed at
# require time rather than at a check, so the composite reported a red check that
# named no finding, and a red check that names no finding is the easiest kind to
# stop reading.
#
# That is the half-landed-move defect this tree keeps producing, and it is worth
# a test rather than a fix because the next reorganisation will do it again.
# Text, not loading: these files run under bare ruby outside any app bundle and
# several of them do real work at require time, so actually requiring them here
# would boot Chrome and hit the network.
class CheckRequiresResolveTest < Minitest::Test
  # `needs` moved runner.rb's hardcoded BROWSER_BACKED list into checks.yml,
  # which is the same half-landed-move risk this file already watches: a second
  # table naming the same fourteen checks drifts from the first the moment one is
  # added. Both halves — no precondition word nothing checks, and no copy of the
  # list left behind in the runner.

  CHECKS = File.expand_path("../../MASTER/checks", __dir__)

  TREES = {
    "MASTER/checks" => CHECKS,
    "MASTER/lib" => File.expand_path("../../MASTER/lib", __dir__),
    "OPENBSD" => File.expand_path("../../OPENBSD", __dir__),
  }.freeze

  # `require_relative "x"` resolves against the requiring file's directory, and
  # matches x.rb or a directory named x. Interpolated paths are skipped rather
  # than guessed at — a require built from a variable is not a claim this test
  # can check, and pretending otherwise would make it fail on correct code.
  def each_relative_require
    return to_enum(:each_relative_require) unless block_given?

    TREES.each do |label, root|
      Dir.glob(File.join(root, "**", "*.rb")).sort.each do |file|
        dir = File.dirname(file)
        heredoc = nil
        File.readlines(file).each_with_index do |line, index|
          if (marker = line[ /<<[~-]?['"]?(\w+)/, 1 ])
            heredoc = marker
            next
          end
          if heredoc && line.match?(/\A\s*#{Regexp.escape(heredoc)}\s*\z/)
            heredoc = nil
            next
          end
          next if heredoc
          next if line.lstrip.start_with?("#")
          # A require_relative named inside a string the file asserts about
          # (e.g. a check holding another file's expected source in .include?)
          # is not a claim this file's own directory must satisfy; the file
          # that really makes the require is scanned in its own tree.
          next if line =~ /include\?\(\s*['"][^'"]*require_relative\s+["']/
          next unless (match = line.match(/require_relative\s+["']([^"'#]+)["']/))

          yield(label, file, index + 1, match[1], dir)
        end
      end
    end
  end

  def test_every_check_require_relative_resolves
    broken = each_relative_require.reject do |_label, _file, _line, target, dir|
      path = File.expand_path(target, dir)
      File.exist?("#{path}.rb") || File.directory?(path)
    end

    assert_empty broken.map { |label, file, line, target, _dir|
      root = TREES.fetch(label)
      "#{file.sub("#{root}/", "#{label}/")}:#{line} requires #{target.inspect}, which does not exist"
    }, "a file that cannot load measures nothing, and fails without naming a finding"
  end
  # reason is a missing path rather than a finding.
  # The same half-landed move, one layer down: JavaScript that used to live in a
  # Ruby heredoc and now lives in a .js file the check reads.
  #
  # In a heredoc, `\\s` is what you write to get `\s` into the string. In a file
  # read verbatim it stays two characters, and `/\\s+/` in JavaScript matches a
  # literal backslash followed by one or more letter s — which matches nothing
  # any page contains, silently.
  #
  # walk.js carried three. The one that mattered was in classSig: the class
  # attribute was never split, so every element with more than one class keyed
  # as `a.brand-mark brgen-logo-mark` instead of `a.brand-mark.brgen-logo-mark`,
  # and VOLATILE_CLASS filtered the whole blob or none of it. Every layout
  # snapshot baseline written before the extraction compared against a key
  # format that no longer existed: 739 removals and 965 additions across 69
  # surfaces, none of which was a layout change. The other two broke the rgba
  # fast path, which fell through to a canvas that answers correctly — slow
  # rather than wrong, and invisible for exactly that reason.
  #
  # There is no legitimate double backslash in any of these files today. If one
  # is ever wanted — a regex matching a real backslash — it needs a comment here
  # saying so, which is the point: it has to be a decision rather than residue.
  def test_no_check_javascript_carries_heredoc_escaping
    offenders = Dir.glob(File.join(CHECKS, "**", "*.js"))
                   .reject { |path| path.include?("/vendor/") }
                   .flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        next unless line.include?('\\\\')

        "#{path.sub(CHECKS + '/', '')}:#{index + 1} #{line.strip[0, 72]}"
      end
    end

    assert_empty offenders,
                 "a literal \\\\ in a .js file is heredoc residue: it matches a backslash, not an escape"
  end
end
