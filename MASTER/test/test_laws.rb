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

  def test_shebang_scripts_without_extension_are_checked
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    refute_empty law.check("bin/deploy", "#!/bin/zsh\necho go\n")
    assert_empty law.check("bin/deploy", "#!/bin/zsh\nsetopt err_exit\necho go\n")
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
  def test_inline_silent_rescue_is_caught
    law = Master::Law::REGISTRY.fetch("ruby_silent_rescue")
    refute_empty law.check("x.rb", "v = compute rescue nil\n")
    refute_empty law.check("x.rb", "Dir.each { |f| File.mtime(f) rescue next }\n")
    assert_empty law.check("x.rb", "begin\n  compute\nrescue JSON::ParserError => e\n  warn(e.message)\nend\n")
  end

end
