# frozen_string_literal: true

require_relative "helper"
load File.expand_path("../script/run-suite", __dir__)
load File.expand_path("../script/bootstrap-ruby", __dir__)

module Master
  class TestSuiteRun < Minitest::Test
    def setup
      @out = StringIO.new
    end

    def test_naming_convention_maps_lib_sources_to_suites
      assert_includes SuiteRun.affected(["lib/master/fix.rb"]), "test/test_fix.rb"
      assert_includes SuiteRun.affected(["lib/master/repair_journal.rb"]), "test/test_repair_journal.rb"
    end

    def test_explicit_map_covers_convention_breakers
      assert_equal ["test/test_dnssec_contract.rb", "test/test_rails_release.rb"],
                   SuiteRun.affected(["tools/openbsd/static_dns.rb"])
      assert_includes SuiteRun.affected(["tools/rails/operator/release.rb"]), "test/test_rails_release.rb"
      assert_includes SuiteRun.affected(["tools/rails/operator/release/mirror.rb"]), "test/test_rails_release.rb"
    end

    def test_explicit_map_names_only_files_that_exist
      paths = SuiteRun::EXPLICIT_MAP.flat_map { |source, suites| [source, *suites] }.uniq
      assert_empty paths.reject { |path| File.file?(File.join(SuiteRun::ROOT, path)) }
    end

    def test_unmapped_source_is_marked_not_silently_dropped
      assert_equal ["?tools/openbsd/nonexistent.rb"], SuiteRun.affected(["tools/openbsd/nonexistent.rb"])
    end

    def test_parse_extracts_summary_and_failing_identities
      output = <<~OUTPUT
        1 runs, 1 assertions, 0 failures, 0 errors, 0 skips
        1) Failure:
        TestFix#test_perceptual_scope [test/test_fix.rb:835]:
        87 runs, 765 assertions, 16 failures, 0 errors, 0 skips
      OUTPUT
      parsed = SuiteRun.parse(output)
      assert_equal "87 runs, 765 assertions, 16 failures, 0 errors, 0 skips", parsed[:summary]
      assert_includes parsed[:failures], "TestFix#test_perceptual_scope"
      refute parsed[:crashed]
    end

    def test_output_without_summary_line_is_a_crash_not_a_pass
      assert SuiteRun.parse("LoadError: minitest").fetch(:crashed)
    end

    def test_attribution_splits_inherited_from_introduced
      baseline = Set["TestFix#test_a", "TestFix#test_b", "TestLaws#test_c"]
      current = Set["TestFix#test_b", "TestFix#test_new", "TestLaws#test_c"]
      verdict = SuiteRun.attribute(baseline, current)
      assert_equal ["TestFix#test_b", "TestLaws#test_c"], verdict[:inherited]
      assert_equal ["TestFix#test_new"], verdict[:introduced]
    end

    def test_introduced_failures_fail_the_landing_gate
      baseline = Set["TestFix#test_a"]
      verdict = SuiteRun.attribute(baseline, Set["TestFix#test_a", "TestFix#test_new"])
      refute verdict[:introduced].empty?
    end
  end

  class TestBootstrapRuby < Minitest::Test
    def test_both_scripts_refuse_a_production_host
      { "run-suite" => "tests prohibited", "bootstrap-ruby" => "dependency installation prohibited" }.each do |name, reason|
        script = File.expand_path("../script/#{name}", __dir__)
        output, status = Open3.capture2e({ "MASTER_PRODUCTION" => "1" }, RbConfig.ruby, script)
        refute status.success?, name
        assert_includes output, reason
      end
    end

    def test_a_download_that_differs_from_the_published_checksum_is_refused
      Dir.mktmpdir do |dir|
        download = ->(*command) { File.write(command.fetch(3), "not ruby") if command.first == "curl" }
        BootstrapRuby.stub(:system, download) do
          error = assert_raises(RuntimeError) { BootstrapRuby.fetch_and_unpack(dir) }
          assert_includes error.message, "checksum mismatch"
        end
      end
    end

    def test_restores_the_library_and_gems_under_the_abi_directory
      Dir.mktmpdir do |dir|
        source, home = %w[source home].map { |name| File.join(dir, name).tap { |path| Dir.mkdir(path) } }
        FileUtils.mkdir_p([File.join(source, "lib"), File.join(source, "gems")])
        File.write(File.join(source, "lib", "fixture.rb"), "FIXTURE = 1\n")
        build_gem(dir, File.join(source, "gems", "two-part-1.2.gem"))
        BootstrapRuby.restore_stdlib(source, home)
        BootstrapRuby.restore_gems(source, home)
        abi = Master::BootstrapRuby::ABI
        assert File.file?(File.join(home, "lib/ruby/#{abi}/fixture.rb"))
        gems = File.join(home, "lib/ruby/gems/#{abi}")
        assert File.file?(File.join(gems, "gems/two-part-1.2/lib/part.rb"))
        spec = File.read(File.join(gems, "specifications/two-part-1.2.gemspec"))
        assert_includes spec, 's.name = "two-part"'
        assert_includes spec, 's.version = "1.2"'
      end
    end

    def build_gem(dir, path)
      FileUtils.mkdir_p(File.join(dir, "content", "lib"))
      File.write(File.join(dir, "content", "lib", "part.rb"), "")
      assert system("tar", "czf", File.join(dir, "data.tar.gz"), "-C", File.join(dir, "content"), "lib")
      assert system("tar", "czf", path, "-C", dir, "data.tar.gz")
    end
  end
end
