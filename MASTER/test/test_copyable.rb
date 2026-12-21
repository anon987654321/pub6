# frozen_string_literal: true

require_relative "helper"

# UX055: every diagnostic path is paste-safe — forward slashes, `path:line`
# for a known location, quoted only when the path itself needs quoting.
class TestCopyable < Minitest::Test
  def test_plain_paths_and_locations_pass_through
    assert_equal "MASTER/lib/master/cli.rb", Master::Copyable.path("MASTER/lib/master/cli.rb")
    assert_equal "MASTER/lib/master/cli.rb:42", Master::Copyable.path("MASTER/lib/master/cli.rb", line: 42)
  end

  def test_unsafe_paths_are_single_quoted_and_survive_a_paste
    assert_equal "'my notes/todo.md'", Master::Copyable.path("my notes/todo.md")
    assert_equal "'my notes/todo.md':7", Master::Copyable.path("my notes/todo.md", line: 7)
    assert_equal "'it'\\''s.rb'", Master::Copyable.path("it's.rb")
    assert_equal "lib/master/x.rb", Master::Copyable.path("lib\\master\\x.rb")
  end

  def test_findings_render_the_copyable_path
    finding = Master::Law::Finding.new("BOUNDED_LOAD", "KISS", "my notes/x.rb", 3, "long method")
    assert_equal "'my notes/x.rb':3: BOUNDED_LOAD (KISS) long method", finding.to_s
    finding = Master::Law::Finding.new("KISS", "KISS", "MASTER/lib/master/cli.rb", 9, "long method")
    assert_equal "MASTER/lib/master/cli.rb:9: KISS (KISS) long method", finding.to_s
  end

  def test_relative_prints_root_relative_inside_the_checkout
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "lib"))
      assert_equal "lib/x.rb", Master::Copyable.relative(dir, File.join(dir, "lib", "x.rb"))
      assert_equal "/elsewhere/x.rb", Master::Copyable.relative(dir, "/elsewhere/x.rb")
    end
  end
end
