# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "../checks/lib/source/rc_block_parity"

class RcBlockParityTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  RC = File.join("OPENBSD", "mirror", "etc", "rc.d")
  BEGIN_MARK = Deploy::RcBlockParity::BEGIN_MARK
  END_MARK = Deploy::RcBlockParity::END_MARK

  def test_tracked_rc_scripts_agree
    result = Deploy::RcBlockParity.run(root: ROOT)
    assert result.ok?, result.failures.join("\n")
    assert result.conclusive?, "the tracked scripts were not actually measured"
  end

  def test_a_drifted_block_names_the_script_and_the_line
    in_tree(a: block("kill -TERM"), b: block("kill -TERM"), c: block("kill -KILL")) do |root|
      failures = Deploy::RcBlockParity.run(root:).failures.join("\n")
      assert_includes failures, "rc.d/c port-holders block differs from rc.d/a"
      assert_match(/at block line 2\b/, failures)
    end
  end

  def test_the_odd_one_out_is_named_even_when_it_sorts_first
    in_tree(a: block("kill -KILL"), b: block("kill -TERM"), c: block("kill -TERM")) do |root|
      failures = Deploy::RcBlockParity.run(root:).failures
      assert_equal 1, failures.size, failures.join("\n")
      assert_includes failures.first, "rc.d/a port-holders block differs from rc.d/b"
    end
  end

  def test_differences_outside_the_block_are_allowed
    in_tree(a: "PORT=1\n#{block('x')}", b: "PORT=2\n# other comment\n#{block('x')}tail\n") do |root|
      assert Deploy::RcBlockParity.run(root:).ok?
    end
  end

  def test_a_missing_end_marker_fails
    broken = "#{BEGIN_MARK}\nbody\n"
    in_tree(a: block("x"), b: broken) do |root|
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "needs exactly one"
    end
  end

  def test_a_duplicated_begin_marker_fails
    broken = "#{BEGIN_MARK}\n#{BEGIN_MARK}\nbody\n#{END_MARK}\n"
    in_tree(a: block("x"), b: broken) do |root|
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "needs exactly one"
    end
  end

  def test_reversed_markers_fail
    broken = "#{END_MARK}\nbody\n#{BEGIN_MARK}\n"
    in_tree(a: block("x"), b: broken) do |root|
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "needs exactly one"
    end
  end

  def test_a_single_marked_script_cannot_prove_parity
    in_tree(a: block("x"), b: "no markers here\n") do |root|
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "at least 2 are needed"
    end
  end

  def test_scripts_without_markers_do_not_take_part
    in_tree(a: block("x"), b: block("x"), master: "daemon=/bin/true\n") do |root|
      assert Deploy::RcBlockParity.run(root:).ok?
    end
  end

  def test_symlinked_scripts_are_ignored_rather_than_followed
    in_tree(a: block("x"), b: block("x")) do |root|
      outside = File.join(root, "outside")
      File.write(outside, block("different"))
      File.symlink(outside, File.join(root, RC, "link"))
      assert Deploy::RcBlockParity.run(root:).ok?
    end
  end

  def test_symlinked_rc_directory_is_rejected
    Dir.mktmpdir("rc-parity-dir") do |root|
      real = File.join(root, "real")
      FileUtils.mkdir_p(real)
      FileUtils.mkdir_p(File.join(root, File.dirname(RC)))
      File.symlink(real, File.join(root, RC))
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "not a real directory"
    end
  end

  def test_invalid_utf8_is_rejected
    in_tree(a: block("x"), b: block("x")) do |root|
      File.binwrite(File.join(root, RC, "bad"), [0xFF].pack("C"))
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "not valid UTF-8"
    end
  end

  def test_a_missing_directory_fails
    Dir.mktmpdir("rc-parity-none") do |root|
      assert_includes Deploy::RcBlockParity.run(root:).failures.join("\n"), "missing or not a real directory"
    end
  end

  private

  def block(command)
    "#{BEGIN_MARK}\n#{command}\n#{END_MARK}\n"
  end

  def in_tree(scripts)
    Dir.mktmpdir("rc-parity") do |root|
      dir = File.join(root, RC)
      FileUtils.mkdir_p(dir)
      scripts.each { |name, text| File.write(File.join(dir, name.to_s), text) }
      yield root
    end
  end
end
