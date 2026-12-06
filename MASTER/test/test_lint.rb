# frozen_string_literal: true

require_relative "helper"

class TestLint < Minitest::Test
  def test_explicit_external_artifact_is_checked_without_a_git_checkout
    Dir.mktmpdir do |dir|
      path = File.join(dir, "a.rb")
      File.write(path, "x = 1\n")
      io = StringIO.new
      cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: dir,
                            env: { "XDG_STATE_HOME" => dir })
      assert_equal "PASS", cli.lint([path]).status
      assert_equal "INCONCLUSIVE", cli.lint([File.join(dir, "missing.rb")]).status
      assert_equal "REFUSED", cli.lint([]).status
      File.write(path, "def parse\n  load\nrescue StandardError\nend\n")
      assert_equal "FAIL", cli.lint([path]).status
      assert_includes io.string, path
    end
  end
end
