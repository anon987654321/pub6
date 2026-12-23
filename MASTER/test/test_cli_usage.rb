# frozen_string_literal: true

require_relative "helper"
require "stringio"

# UX029: one canonical prompt vocabulary. Every usage line a command can
# print reads `usage: master COMMAND [ARGS]`, or `usage: /COMMAND` for the
# in-session surface, exactly as the help header declares.
class TestCliUsage < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def usage_literals
    @usage_literals ||= Dir[File.join(ROOT, "lib/master/*.rb")].flat_map do |path|
      File.read(path).scan(/"(usage: [^"]+)"/).map { |(literal)| [File.basename(path), literal] }
    end
  end

  def test_help_states_the_canonical_vocabulary
    source = File.read(File.join(ROOT, "lib/master/cli.rb"))
    assert_includes source, "usage: master COMMAND, or /COMMAND in a session"
  end

  def test_every_usage_line_follows_the_canonical_vocabulary
    assert_operator usage_literals.size, :>=, 25
    offenders = usage_literals.reject { |(_path, literal)| literal.match?(%r{\Ausage: (master |/)}) }
    assert_equal [], offenders
  end

  def test_no_usage_line_repeats_the_word_usage
    repeats = usage_literals.select { |(_path, literal)| literal.scan("usage:").size > 1 }
    assert_equal [], repeats
  end

  def test_a_refused_command_speaks_the_canonical_usage
    output = StringIO.new
    cli = Master::CLI.new(root: ROOT, env: {}, io: output, provider: nil, voice: nil)
    result = cli.send(:dnssec, ["bogus"])
    assert_equal "REFUSED", result.status
    assert_match(/\Ausage: master dnssec /, result.reason)
  end
end
