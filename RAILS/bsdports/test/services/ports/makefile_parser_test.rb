# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class Ports::Openbsd::MakefileParserTest < ActiveSupport::TestCase
  test "parses makefile metadata and depends" do
    path = Rails.root.join("test/fixtures/ports/openbsd/devel/git/Makefile")
    metadata = Ports::Openbsd::MakefileParser.parse(path)

    assert_equal "git", metadata[:name]
    assert_equal "devel/git", metadata[:pkgpath]
    assert_includes metadata[:build_depends], "devel/gettext"
    assert_includes metadata[:lib_depends], "security/openssl"
    assert_equal "2.43.0", metadata[:version]
    assert metadata[:permit_file_distfiles]
  end

  test "?= leaves a variable that is already set alone" do
    metadata = Ports::Openbsd::MakefileParser.parse(Rails.root.join("test/fixtures/ports/openbsd/devel/git/Makefile"))

    assert_equal "distributed version control", metadata[:comment]
  end

  test "?= sets a variable that is unset" do
    metadata = parse_makefile(<<~MAKE)
      DISTNAME = tool-1.2
      PKGNAME ?= ${DISTNAME}
    MAKE

    assert_equal "1.2", metadata[:version]
  end

  test "+= appends to the value before it" do
    metadata = Ports::Openbsd::MakefileParser.parse(Rails.root.join("test/fixtures/ports/openbsd/devel/git/Makefile"))

    assert_equal %w[devel/gettext textproc/asciidoc], metadata[:run_depends]
  end

  test "+= on an unset variable starts it" do
    metadata = parse_makefile("RUN_DEPENDS += devel/gettext\n")

    assert_equal %w[devel/gettext], metadata[:run_depends]
  end

  test "parses TEST_DEPENDS as a distinct dependency type" do
    metadata = parse_makefile("TEST_DEPENDS = devel/ruby-minitest\n")

    assert_equal %w[devel/ruby-minitest], metadata[:test_depends]
  end

  test "a restricted port does not permit distfiles" do
    metadata = parse_makefile(%(PERMIT_PACKAGE = "patent issues"\n))

    assert_equal false, metadata[:permit_file_distfiles]
  end

  test "PERMIT_DISTFILES overrides the PERMIT_PACKAGE default" do
    assert_equal true, parse_makefile("PERMIT_PACKAGE = no fee\nPERMIT_DISTFILES = Yes\n")[:permit_file_distfiles]
    assert_equal false, parse_makefile("PERMIT_PACKAGE = Yes\nPERMIT_DISTFILES = no redistribution\n")[:permit_file_distfiles]
  end

  test "a port of several packages takes its main package's comment and dependencies" do
    metadata = parse_makefile(<<~MAKE, "pkg/DESCR-main" => "A tool.\n")
      COMMENT-main = tool with a manual
      COMMENT-docs = the manual
      V = 1.4
      DISTNAME = tool-${V}
      LIB_DEPENDS-main = devel/gettext,-runtime
    MAKE

    assert_equal "tool with a manual", metadata[:comment]
    assert_equal "1.4", metadata[:version]
    assert_equal "A tool.", metadata[:description]
    assert_equal %w[devel/gettext], metadata[:lib_depends]
  end

  test "a dependency is its package path, without version spec, flavor or target" do
    metadata = parse_makefile(<<~'MAKE')
      RUN_DEPENDS = p5-Foo->=1.2:devel/p5-Foo \
        devel/py-bar${MODPY_FLAVOR} \
        devel/baz:patch
      BUILD_DEPENDS = ${RUN_DEPENDS}
    MAKE

    assert_equal %w[devel/p5-Foo devel/py-bar devel/baz], metadata[:run_depends]
    assert_equal metadata[:run_depends], metadata[:build_depends]
  end

  test "the version comes from a GitHub tag when no distfile is named" do
    assert_equal "3.1.0", parse_makefile("GH_PROJECT = tool\nGH_TAGNAME = v3.1.0\n")[:version]
  end

  test "a directory of versions yields each version under the family's name" do
    Dir.mktmpdir do |dir|
      python = File.join(dir, "lang", "python")
      FileUtils.mkdir_p(File.join(python, "3"))
      File.write(File.join(python, "Makefile"), "SUBDIR += 3\n")
      File.write(File.join(python, "Makefile.inc"), "COMMENT = interpreted language\n")
      File.write(File.join(python, "3", "Makefile"), "DISTNAME = Python-3.12.4\n")

      found = Ports::TreeLocator.each_port(dir).to_a
      assert_equal [ "lang/python/3" ], found.map(&:first)

      metadata = Ports::Openbsd::MakefileParser.parse(found.first.last, pkgpath: found.first.first)
      assert_equal [ "python", "lang", "lang/python/3", "3.12.4", "interpreted language" ],
                   metadata.values_at(:name, :category, :pkgpath, :version, :comment)
    end
  end

  private

  def parse_makefile(body, files = {})
    Dir.mktmpdir do |dir|
      port_dir = File.join(dir, "devel", "tool")
      FileUtils.mkdir_p(port_dir)
      File.write(File.join(port_dir, "Makefile"), body)
      files.each do |name, text|
        FileUtils.mkdir_p(File.dirname(File.join(port_dir, name)))
        File.write(File.join(port_dir, name), text)
      end
      Ports::Openbsd::MakefileParser.parse(File.join(port_dir, "Makefile"))
    end
  end
end
