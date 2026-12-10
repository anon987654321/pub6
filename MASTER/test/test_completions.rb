# frozen_string_literal: true

require_relative "helper"

class TestCompletions < Minitest::Test
  def test_zsh_completion_tracks_native_dispatch
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(%w[completion zsh])
    assert_match(/\A#compdef master\n/, io.string)
    names = io.string[/1:command:\(([^)]+)\)/, 1].split
    assert_equal (Master::CLI::FINISHED_COMMANDS.keys + Master::CLI::DIRECT_COMMANDS.keys + %w[status help web]).uniq.sort, names
    refute_includes names, "listen"
  end

  def test_unsupported_shell_is_rejected
    io = StringIO.new
    cli = Master::CLI.new(io: io, provider: nil, voice: nil)
    assert_equal 2, cli.dispatch(%w[completion bash])
    assert_equal "usage: master completion zsh\n", io.string
  end
end
