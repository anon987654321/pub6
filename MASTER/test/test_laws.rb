# frozen_string_literal: true

require_relative "helper"

class TestLaws < Minitest::Test
  def test_every_detector_catches_its_bad_fixture_and_passes_its_good_one
    Master::Law.all.each do |law|
      bad, good = law.fixtures
      refute_nil bad, "#{law.id} has no bad fixture"
      refute_nil good, "#{law.id} has no good fixture"
      refute_empty law.check(bad, File.read(bad, encoding: "UTF-8")), "#{law.id} misses #{bad}"
      assert_empty law.check(good, File.read(good, encoding: "UTF-8")), "#{law.id} flags #{good}"
    end
  end

  def test_every_detector_names_a_principle_the_constitution_owns
    names = Master::Constitution.load.principle_names
    Master::Law.all.each do |law|
      assert_includes names, law.principle, "#{law.id} names unknown principle #{law.principle}"
    end
  end

  def test_long_method_counts_code_lines_not_comments
    law = Master::Law::REGISTRY.fetch("ruby_long_method")
    comment_heavy = "def noisy\n" + ("  # explanation\n" * 30) + "  x = 1\nend\n"
    assert_empty law.check("noisy.rb", comment_heavy)
    long = "def long\n" + ("  x = 1\n" * 26) + "end\n"
    refute_empty law.check("long.rb", long)
  end

  def test_long_file_budget_is_retired
    refute Master::Law::REGISTRY.key?("long_file"), "file length alone is not mixed responsibility"
  end

  def test_shebang_scripts_without_extension_are_checked
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    refute_empty law.check("bin/deploy", "#!/bin/zsh\necho go\n")
    assert_empty law.check("bin/deploy", "#!/bin/zsh\nsetopt err_exit\necho go\n")
  end

  def test_scope_keeps_missing_tracked_files_and_unmatched_requests
    Dir.mktmpdir do |dir|
      system("git", "-C", dir, "init", "-q", exception: true)
      File.write(File.join(dir, "gone.rb"), "x = 1\n")
      system("git", "-C", dir, "add", "gone.rb", exception: true)
      File.delete(File.join(dir, "gone.rb"))
      files = Master::Scan.files(dir, %w[gone.rb absent.rb])
      assert_equal %w[absent.rb gone.rb], files
      scan = Master::Scan.new(files, root: dir).run
      assert_equal files, scan.skipped.keys.sort
    end
  end

  def test_scan_does_not_read_a_symlink_outside_the_checkout
    Dir.mktmpdir do |dir|
      File.symlink(__FILE__, File.join(dir, "outside.rb"))
      scan = Master::Scan.new(["outside.rb"], root: dir).run
      assert_equal({ "outside.rb" => "outside checkout" }, scan.skipped)
    end
  end

  def test_scan_reports_skipped_files_instead_of_dropping_them
    Dir.mktmpdir do |dir|
      File.binwrite(File.join(dir, "logo.png"), "\x89PNG\0\0")
      File.write(File.join(dir, "ok.rb"), "x = 1\n")
      scan = Master::Scan.new(%w[logo.png ok.rb], root: dir).run
      assert_equal({ "logo.png" => "binary" }, scan.skipped)
      assert_empty scan.findings
    end
  end
end
