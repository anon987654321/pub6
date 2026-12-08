# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"

class IntegrityLocaleTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  CHECK = File.join(ROOT, "OPENBSD", "checks", "integrity_check.rb")

  # Exercise the actual integrity subprocess and verdict boundary without
  # requiring a listening Rails fleet merely to test the C locale.
  FIXTURE = <<~'RUBY'
    require "tmpdir"
    require ARGV.fetch(0)
    abort "production host: integrity tests prohibited" if Master::ProductionHost.detected? || Deploy::Environment.on_vps?

    Dir.mktmpdir("integrity-locale") do |root|
      File.write(File.join(root, "utf8.rb"), "puts \"Bergen: \u00f8, \u00e5\"\nputs \"second line\"\nexit 3\n", encoding: "UTF-8")
      check = Deploy::CheckEnvironment::Check.new(name: "locale", path: "utf8.rb")
      report = integrity_run([check], root:, on_vps: false)
      exit integrity_report(report)
    end
  RUBY

  def test_integrity_chain_is_independent_of_operator_locale
    assert_path_exists CHECK

    env = { "LANG" => nil, "LC_ALL" => "C", "LC_CTYPE" => nil, "CHECK_STRICT_INCONCLUSIVE" => nil }
    output, status = Open3.capture2e(env, RbConfig.ruby, "-e", FIXTURE, CHECK, chdir: ROOT)

    assert_equal 3, status.exitstatus, output
    assert_includes output.b, "Bergen: ø, å".b
    assert_includes output, "second line"
    assert_includes output, "integrity: INCONCLUSIVE - locale"
    refute_includes output, "integrity: clean"
    refute_includes output, "invalid byte sequence"
  end
end
