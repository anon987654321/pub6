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

  def test_method_length_is_a_review_signal_not_a_comment_budget
    law = Master::Law::REGISTRY.fetch("ruby_long_method")
    short = "def short\n" + ("  # explanation\n\n" * 30) + "  1\nend\n"
    assert_empty law.check("short.rb", short)
    body = "  x = 1\n" * 25
    assert_empty law.check("boundary.rb", "def boundary\n#{body}end\n")
    findings = law.check("long.rb", "def long\n#{body}  x = 2\nend\n")
    assert_equal 1, findings.size
    assert_includes findings.first.message, "26 body lines"
    assert_includes findings.first.message, "review threshold"
  end

  def test_named_credentials_are_test_data_in_tests_but_keys_are_secrets_everywhere
    law = Master::Law::REGISTRY.fetch("secret_in_source")
    named = %(user = User.new(password: "password123")\n)
    key = %(token = "ghp_#{'a' * 36}"\n)
    refute_empty law.check("app/models/user.rb", named)
    refute_empty law.check("db/seeds.rb", named)
    assert_empty law.check("RAILS/brgen/test/models/user_test.rb", named)
    assert_empty law.check("RAILS/brgen/config/locales/en.yml", %(  password: "Password1"\n))
    refute_empty law.check("RAILS/brgen/test/models/user_test.rb", key)
    refute_empty law.check("RAILS/brgen/config/locales/en.yml", key)
    refute_empty law.check("contest/app.rb", named)
    refute_empty law.check("RAILS/brgen/test/fixtures/users.yml", %(password: "hunter2hunter2"\n))
  end

  def test_file_length_alone_does_not_require_a_split
    refute Master::Law::REGISTRY.key?("long_file")
    path = File.join(Master::Law::FIXTURES, "long_file", "bad.rb")
    assert_operator File.foreach(path).count, :>, 300
    text = File.read(path, encoding: "UTF-8")
    assert_empty Master::Law.all.flat_map { |law| law.check(path, text) }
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
      File.symlink(File.expand_path(__FILE__), File.join(dir, "outside.rb"))
      scan = Master::Scan.new(["outside.rb"], root: dir).run
      assert_equal({ "outside.rb" => "outside checkout" }, scan.skipped)
    end
  end

  def test_only_intentional_law_fixture_paths_are_excluded
    fixtures = %w[test/fixtures/laws/bad.rb MASTER/test/fixtures/laws/bad.rb]
    ordinary = %w[RAILS/test/fixtures/laws/bad.rb MASTER/test/fixtures/laws_extra/bad.rb]
    Dir.mktmpdir do |dir|
      (fixtures + ordinary).each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "x = 1\n")
      end
      scan = Master::Scan.new(fixtures + ordinary, root: dir).run
      assert_equal fixtures.to_h { |path| [path, Master::Scan::FIXTURE_REASON] }, scan.skipped
      assert_equal ordinary.sort, scan.detector_laws.keys.sort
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
