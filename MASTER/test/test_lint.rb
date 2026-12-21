# frozen_string_literal: true

require_relative "helper"

class TestLint < Minitest::Test
  def test_check_reports_partial_and_empty_scopes
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.rb"), "x = 1\n")
      File.binwrite(File.join(dir, "image.png"), "\x89PNG\0")
      io = StringIO.new
      cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: dir,
                            env: { "XDG_STATE_HOME" => dir })
      assert_equal "PASS", cli.check(["a.rb"]).status
      assert_equal "INCONCLUSIVE", cli.check(%w[a.rb absent.rb]).status
      assert_includes io.string, "absent.rb"
      measured = cli.check(%w[a.rb image.png])
      assert_equal "PASS", measured.status
      assert_includes measured.reason, "1 at binary level"
      assert_equal "INCONCLUSIVE", cli.check([]).status
      assert_equal "REFUSED", cli.check(["../outside"]).status
    end
  end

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
      image = File.join(dir, "image.png")
      File.binwrite(image, "\x89PNG\0")
      binary = cli.lint([image])
      assert_equal "PASS", binary.status
      assert_includes binary.reason, "1 measured (1 at binary level), 0 unmeasured"
      offending = "def parse\n  load\nrescue StandardError\nend\n"
      File.write(path, offending)
      assert_equal "FAIL", cli.lint([path]).status
      # UX055: a file inside the CLI root prints root-relative, like every
      # other diagnostic; the finding still names the same file.
      assert_includes io.string, "a.rb:3:"
      assert_copyable_lint_names_paths_outside_the_root(io, offending)
    end
  end

  private

  def assert_copyable_lint_names_paths_outside_the_root(io, offending)
    parent = File.realpath(Dir.mktmpdir)
    checkout = File.join(parent, "checkout")
    FileUtils.mkdir_p(checkout)
    external = File.join(parent, "outside", "b.rb")
    FileUtils.mkdir_p(File.dirname(external))
    File.write(external, offending)
    io.truncate(0)
    io.rewind
    cli = Master::CLI.new(io: io, provider: nil, voice: nil, root: checkout,
                          env: { "XDG_STATE_HOME" => parent })
    assert_equal "FAIL", cli.lint([external]).status
    assert_includes io.string, "#{external}:3:"
  ensure
    FileUtils.rm_r(parent)
  end
end
