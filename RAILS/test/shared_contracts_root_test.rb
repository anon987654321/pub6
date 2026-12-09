# frozen_string_literal: true

# On vm23 an app's __shared sits in /home/<app>, so the walk up from
# contracts.rb cannot reach MASTER. The deployed copy must find the pub6
# checkout it was released with, and refuse pub5's, which has no constitution.
#
# Bare minitest, no Rails: RAILS/test/*.rb run under plain ruby. Each case
# loads a copy of contracts.rb in a child process, laid out as on the box.

require "minitest/autorun"
require "open3"
require "tmpdir"
require "fileutils"

class SharedContractsRootTest < Minitest::Test
  SOURCE = File.expand_path("../__shared/lib/shared/contracts.rb", __dir__)

  def root_from(env)
    Dir.mktmpdir do |dir|
      copy = File.join(dir, "home", "brgen", "__shared", "lib", "shared", "contracts.rb")
      FileUtils.mkdir_p(File.dirname(copy))
      FileUtils.cp(SOURCE, copy)
      yield dir if block_given?
      out, status = Open3.capture2e(env.transform_values { |v| v&.gsub("TMP", dir) },
                                    RbConfig.ruby, "-e", "load ARGV[0]; print Shared::Contracts.root", copy)
      return [status.success?, out.gsub(dir, "TMP")]
    end
  end

  def checkout(dir, name)
    FileUtils.mkdir_p(File.join(dir, name, "MASTER"))
    File.write(File.join(dir, name, "MASTER", "constitution.yml"), "version: test\n")
  end

  def test_pub6_root_names_the_released_checkout
    ok, out = root_from("PUB6_ROOT" => "TMP/pub6", "PUB5_ROOT" => nil) { |dir| checkout(dir, "pub6") }
    assert ok, out
    assert_equal "TMP/pub6", out.sub(%r{\A/private}, "")
  end

  def test_a_pub5_checkout_without_a_constitution_is_refused
    ok, out = root_from("PUB6_ROOT" => nil, "PUB5_ROOT" => "TMP/pub5") do |dir|
      FileUtils.mkdir_p(File.join(dir, "pub5", "MASTER", "contracts"))
    end
    refute ok, "pub5's MASTER must not stand in for pub6's"
    assert_includes out, "pub6 checkout not found"
  end

  def test_source_reader_uses_the_checkout_even_with_legacy_overrides
    source = File.expand_path("../brgen/test/source_reader.rb", __dir__)
    expected = File.realpath(File.expand_path("..", __dir__))
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "__shared", "app"))
      env = { "PUB5_RAILS_ROOT" => dir, "PUB5_ROOT" => dir, "PUB6_ROOT" => dir }
      out, status = Open3.capture2e(env, RbConfig.ruby, "-e", "require ARGV[0]; puts SourceReader::ROOT", source)
      assert status.success?, out
      assert_equal expected, File.realpath(out.strip)
    end
  end

  def test_the_box_checkout_is_the_last_candidate
    source = File.read(SOURCE)
    assert_includes source, %(CHECKOUT_ON_BOX = "/home/dev/pub6")
    assert_operator source.index("ENV[\"PUB6_ROOT\"]"), :<, source.index("CHECKOUT_ON_BOX].reject")
  end
end
