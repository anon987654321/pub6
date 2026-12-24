# frozen_string_literal: true

require "test_helper"
require "minitest/mock"
require "tmpdir"
require "stringio"

class Ports::ImporterTest < ActiveSupport::TestCase
  test "imports ports from fixture tree with dependencies" do
    platform = platforms(:openbsd)
    tree_path = Rails.root.join("test/fixtures/ports/openbsd")

    result = Ports::Importer.call(platform:, tree_path:, use_ftp_fallback: false)

    assert_equal 2, result.ports_count
    git = Port.includes(:category).find_by!(platform:, pkgpath: "devel/git")
    gettext = Port.includes(:category).find_by!(platform:, pkgpath: "devel/gettext")

    assert_equal "distributed version control", git.comment
    assert_equal "devel", git.category.slug
    assert_equal 2, git.dependencies.count
    assert git.dependencies.exists?(depends_on: gettext, dep_type: "build")
    assert_equal "succeeded", result.import_run.status
  end

  test "reimport reconciles removed and retyped dependency edges" do
    platform = platforms(:openbsd)

    Dir.mktmpdir do |dir|
      app_makefile = File.join(dir, "devel", "app", "Makefile")
      library_makefile = File.join(dir, "devel", "library", "Makefile")
      FileUtils.mkdir_p(File.dirname(app_makefile))
      FileUtils.mkdir_p(File.dirname(library_makefile))
      File.write(app_makefile, <<~MAKE)
        COMMENT = example app
        DISTNAME = app-1.0
        BUILD_DEPENDS = devel/library
      MAKE
      File.write(library_makefile, <<~MAKE)
        COMMENT = example library
        DISTNAME = library-1.0
      MAKE

      Ports::Importer.call(platform:, tree_path: dir, use_ftp_fallback: false)
      app = Port.find_by!(platform:, pkgpath: "devel/app")
      library = Port.find_by!(platform:, pkgpath: "devel/library")
      assert_equal [ [ "build", library.id ] ], app.dependencies.pluck(:dep_type, :depends_on_id)

      File.write(app_makefile, <<~MAKE)
        COMMENT = example app
        DISTNAME = app-1.0
        RUN_DEPENDS = devel/library
        TEST_DEPENDS = devel/library
      MAKE
      Ports::Importer.call(platform:, tree_path: dir, use_ftp_fallback: false)
      assert_equal [ [ "run", library.id ], [ "test", library.id ] ].sort,
                   app.dependencies.reload.pluck(:dep_type, :depends_on_id).sort

      File.write(app_makefile, <<~MAKE)
        COMMENT = example app
        DISTNAME = app-1.0
      MAKE
      Ports::Importer.call(platform:, tree_path: dir, use_ftp_fallback: false)
      assert_empty app.dependencies.reload
    end
  end

  test "a restricted port is imported with its distfiles flag off" do
    platform = platforms(:openbsd)

    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "games", "restricted"))
      File.write(File.join(dir, "games", "restricted", "Makefile"), <<~MAKE)
        COMMENT = game with a no-redistribution licence
        DISTNAME = restricted-1.0
        PERMIT_PACKAGE = no redistribution
      MAKE

      Ports::Importer.call(platform:, tree_path: dir, use_ftp_fallback: false)
    end

    port = Port.find_by!(platform:, pkgpath: "games/restricted")
    assert_equal false, port.permit_file_distfiles
  end

  test "a failed search index rebuild is recorded on the run without failing it" do
    platform = platforms(:openbsd)
    tree_path = Rails.root.join("test/fixtures/ports/openbsd")
    connection = Port.connection
    execute = connection.method(:execute)
    failing = lambda do |sql, *rest|
      raise ActiveRecord::StatementInvalid, "no such table: ports_fts" if sql.include?("ports_fts")

      execute.call(sql, *rest)
    end

    result = connection.stub(:execute, failing) do
      Ports::Importer.call(platform:, tree_path:, use_ftp_fallback: false)
    end

    assert_equal "succeeded", result.import_run.reload.status
    assert_includes result.import_run.error_message, "fts rebuild failed"
  end

  # The defect that kept bsdports.org empty from launch: with no tree on disk
  # the importer raised before it reached the remote fallback, so the fallback
  # could only ever run when a tree existed AND yielded nothing. /usr/ports is
  # the configured tree_path and neither vm23 nor a dev Mac has one, so that was
  # every run. Asserting reachability, not the fetch itself.
  test "with no local tree it reaches the remote fallback instead of raising there" do
    platform = platforms(:openbsd)
    fetcher = FakeIndexFetcher.new([
      { name: "git", version: "2.49.0", full_pkgname: "git-2.49.0", pkgpath: "packages/git", category: "uncategorised" },
    ])

    Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { fetcher }) do
      Ports::Openbsd::PortsTarball.stub(:new, ->(**) { FakeTarball.new }) do
        result = Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: true)

        assert_equal 1, result.ports_count
        assert_equal "succeeded", result.import_run.status
      end
    end

    assert fetcher.consulted, "importer must consult the remote fallback when there is no tree on disk"
    assert Port.exists?(platform:, pkgpath: "packages/git")
  end

  test "a complete package-index refresh revokes only absent synthetic rows" do
    platform = platforms(:openbsd)
    category = Category.find_or_create_by!(platform:, slug: "uncategorised") do |record|
      record.name = "uncategorised"
      record.description = "Uncategorised package-index entries"
    end
    retired = Port.create!(
      platform:, category:, name: "retired", pkgpath: "packages/retired", version: "1",
      package_index_seen_at: 2.days.ago
    )
    fetcher = FakeIndexFetcher.new([
      { name: "git", version: "2.50.0", full_pkgname: "git-2.50.0",
        pkgpath: "packages/git", category: "uncategorised" },
    ])

    result = Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { fetcher }) do
      Ports::Openbsd::PortsTarball.stub(:new, ->(**) { FakeTarball.new }) do
        Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: true)
      end
    end

    git = Port.find_by!(platform:, pkgpath: "packages/git")
    assert git.available?
    assert_equal result.import_run.started_at, git.package_index_seen_at
    refute retired.reload.available?
    assert_equal "succeeded", result.import_run.status
  end

  test "many builds of one package make one row and no false release history" do
    builds = %w[2.13p5 2.69p3 2.9 2.69p3-no_x11].map do |version|
      { name: "autoconf", version:, full_pkgname: "autoconf-#{version}", pkgpath: "packages/autoconf",
        category: "uncategorised" }
    end

    import_index(builds)
    port = Port.find_by!(pkgpath: "packages/autoconf")
    assert_equal "2.69p3", port.version
    port.update_column(:last_updated, 30.days.ago.to_date)

    import_index(builds)
    assert_equal 30.days.ago.to_date, port.reload.last_updated, "an unchanged version is not an update"
    assert_equal 0, port.port_updates.count

    import_index([ builds.first.merge(version: "2.72", full_pkgname: "autoconf-2.72") ])
    assert_equal Date.current, port.reload.last_updated
    assert_equal [ %w[2.69p3 2.72] ], port.port_updates.pluck(:old_version, :new_version)
  end

  test "an index row steps aside once the ports tree names the same port" do
    import_index([ { name: "git", version: "2.49.0", full_pkgname: "git-2.49.0", pkgpath: "packages/git",
                     category: "uncategorised" } ])
    assert Port.find_by!(pkgpath: "packages/git").available?

    Ports::Importer.call(platform: platforms(:openbsd), tree_path: Rails.root.join("test/fixtures/ports/openbsd"),
                         use_ftp_fallback: false)

    assert_equal [ "devel/git" ], Port.available.where(name: "git").pluck(:pkgpath)
  end

  test "an empty package index cannot mark historical packages unavailable" do
    platform = platforms(:openbsd)
    category = Category.find_or_create_by!(platform:, slug: "uncategorised") do |record|
      record.name = "uncategorised"
      record.description = "Uncategorised package-index entries"
    end
    retired = Port.create!(
      platform:, category:, name: "retired", pkgpath: "packages/retired", version: "1"
    )
    fetcher = FakeIndexFetcher.new([])

    assert_raises(RuntimeError) do
      Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { fetcher }) do
        Ports::Openbsd::PortsTarball.stub(:new, ->(**) { FakeTarball.new }) do
          Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: true)
        end
      end
    end

    assert retired.reload.available?, "an empty/failed refresh is not deletion authority"
  end

  test "package-index parsing rejects empty and malformed snapshots" do
    parser = Ports::Openbsd::PackageIndexParser
    assert_raises(ArgumentError) { parser.parse(StringIO.new("")) }

    valid = "-rw-r--r-- 1 0 0 83961563 Apr 25 13:24:13 2026 git-2.50.0.tgz\n"
    malformed = "not-a-valid-listing git-2.50.1.tgz\n"
    assert_raises(ArgumentError) { parser.parse(StringIO.new(valid + malformed)) }
    assert_raises(ArgumentError) { parser.parse(StringIO.new(valid + valid.chomp)) }
    assert_raises(ArgumentError) { parser.parse(StringIO.new(valid + "broken git-2.50.1.tg\n")) }
    metadata = "total 123\n-rw-r--r-- 1 0 0 100 Apr 25 13:24:13 2026 SHA256.sig\n"
    assert_equal [ "git" ], parser.parse(StringIO.new(metadata + valid)).map { |row| row.fetch(:name) }
  end

  test "thin package-index imports preserve existing dependency edges" do
    platform = platforms(:openbsd)
    category = Category.find_or_create_by!(platform:, slug: "uncategorised") do |record|
      record.name = "uncategorised"
      record.description = "Uncategorised package-index entries"
    end
    source = Port.create!(
      platform:, category:, name: "git", pkgpath: "packages/git", version: "1",
      comment: "existing summary", description: "existing detail",
      homepage: "https://example.test/git", permit_file_distfiles: true
    )
    source.update_column(:maintainer, "Existing Maintainer")
    target = Port.create!(platform:, category:, name: "lib", pkgpath: "packages/lib", version: "1")
    edge = Dependency.create!(port: source, depends_on: target, dep_type: "run")
    fetcher = FakeIndexFetcher.new([
      { name: "git", version: "2.50.0", full_pkgname: "git-2.50.0", pkgpath: "packages/git", category: "uncategorised" },
    ])

    Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { fetcher }) do
      Ports::Openbsd::PortsTarball.stub(:new, ->(**) { FakeTarball.new }) do
        Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: true)
      end
    end

    source.reload
    assert_equal "2.50.0", source.version
    assert_equal "existing summary", source.comment
    assert_equal "existing detail", source.description
    assert_equal "https://example.test/git", source.homepage
    assert_equal true, source.permit_file_distfiles
    assert_equal "Existing Maintainer", source[:maintainer]
    assert Dependency.exists?(edge.id), "missing dependency metadata must not erase the existing graph"
  end

  test "import ignores an executable homepage protocol from a Makefile" do
    platform = platforms(:openbsd)

    Dir.mktmpdir do |dir|
      makefile = File.join(dir, "misc", "unsafe-homepage", "Makefile")
      FileUtils.mkdir_p(File.dirname(makefile))
      File.write(makefile, <<~MAKE)
        COMMENT = unsafe homepage fixture
        DISTNAME = unsafe-homepage-1.0
        HOMEPAGE = javascript:alert(1)
      MAKE

      Ports::Importer.call(platform:, tree_path: dir, use_ftp_fallback: false)
    end

    port = Port.find_by!(platform:, pkgpath: "misc/unsafe-homepage")
    assert_nil port.homepage
  end

  test "a run that imports nothing fails loudly rather than reporting success" do
    platform = platforms(:openbsd)

    error = assert_raises(RuntimeError) do
      Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: false)
    end

    assert_match(/no ports imported|remote_fallback/, error.message)
    assert_equal "failed", platform.import_runs.order(:id).last.status
  end

  test "package index rows import with a namespaced pkgpath that cannot collide with a real one" do
    row = Ports::Openbsd::PackageIndexParser.parse_pkgname("git-2.49.0")

    assert_equal "git", row[:name]
    assert_equal "2.49.0", row[:version]
    assert_equal "packages/git", row[:pkgpath]
    refute_equal "devel/git", row[:pkgpath], "synthetic pkgpaths must not shadow ports-tree ones"
  end

  test "package index parser reads the mirror's ls -l listing" do
    line = "-rw-r--r--  1 0  0    83961563 Apr 25 13:24:13 2026 0ad-0.28.0.tgz"
    row = Ports::Openbsd::PackageIndexParser.parse_line(line)

    assert_equal "0ad", row[:name]
    assert_equal "0.28.0", row[:version]
    assert_nil Ports::Openbsd::PackageIndexParser.parse_line("total 2096391")
  end

  test "multi-hyphen stems keep their name" do
    row = Ports::Openbsd::PackageIndexParser.parse_pkgname("p5-Net-SSLeay-1.92")

    assert_equal "p5-Net-SSLeay", row[:name]
    assert_equal "1.92", row[:version]
  end

  # The tarball is guarded on free disk because vm23 has 962 MB free on a /home
  # that is already 95% full. A guard that cannot decline is not a guard.
  test "the ports tarball declines when it is switched off" do
    platform = platforms(:openbsd)
    tarball = Ports::Openbsd::PortsTarball.new(platform:, release: "7.9")

    ENV.delete("BSDPORTS_PORTS_TARBALL")
    assert_match(/not 1/, tarball.decline_reason.to_s)
    assert_nil tarball.with_tree { |_| flunk "must not extract while disabled" }
  end

  # The tarball is built from the fixture tree at test time and handed to the
  # download step, so the switched-on path extracts a real ports.tar.gz and the
  # importer walks what came out of it.
  test "the ports tarball, switched on, imports the tree it extracts" do
    platform = platforms(:openbsd)
    tarball = Ports::Openbsd::PortsTarball.new(platform:, release: "7.9")

    Dir.mktmpdir do |dir|
      FileUtils.cp_r(Rails.root.join("test/fixtures/ports/openbsd"), File.join(dir, "ports"))
      archive = File.join(dir, "ports.tar.gz")
      assert system("tar", "czf", archive, "-C", dir, "ports"), "tar must build the fixture archive"

      tarball.define_singleton_method(:download) { |_from, to, **| FileUtils.cp(archive, to) || true }
      tarball.define_singleton_method(:verification_ready?) { true }
      tarball.define_singleton_method(:verify_tarball) { |_archive, _signature| true }
      tarball.define_singleton_method(:free_bytes) { |_path| Ports::Openbsd::PortsTarball::REQUIRED_FREE_BYTES }
      fetcher = FakeIndexFetcher.new([])
      previous = ENV["BSDPORTS_PORTS_TARBALL"]
      ENV["BSDPORTS_PORTS_TARBALL"] = "1"

      result = Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { fetcher }) do
        Ports::Openbsd::PortsTarball.stub(:new, ->(**) { tarball }) do
          Ports::Importer.call(platform:, tree_path: "/nonexistent/ports", use_ftp_fallback: true)
        end
      end

      assert_equal 2, result.ports_count
      assert_equal tarball.url, result.tree_path
      refute fetcher.consulted, "the package index is the fallback only when the tarball yields nothing"
      assert_equal "devel", Port.includes(:category).find_by!(platform:, pkgpath: "devel/git").category.slug
    ensure
      previous.nil? ? ENV.delete("BSDPORTS_PORTS_TARBALL") : ENV["BSDPORTS_PORTS_TARBALL"] = previous
    end
  end

  test "the ports tarball never extracts when signature verification fails" do
    platform = platforms(:openbsd)
    tarball = Ports::Openbsd::PortsTarball.new(platform:, release: "7.9")
    previous = ENV["BSDPORTS_PORTS_TARBALL"]
    ENV["BSDPORTS_PORTS_TARBALL"] = "1"
    tarball.define_singleton_method(:verification_ready?) { true }
    tarball.define_singleton_method(:free_bytes) { |_path| Ports::Openbsd::PortsTarball::REQUIRED_FREE_BYTES }
    tarball.define_singleton_method(:download) { |_from, to, **| File.write(to, "untrusted"); true }
    tarball.define_singleton_method(:verify_tarball) { |_archive, _signature| false }

    assert_nil tarball.with_tree { |_| flunk "an unverified ports tree must not be extracted" }
  ensure
    previous.nil? ? ENV.delete("BSDPORTS_PORTS_TARBALL") : ENV["BSDPORTS_PORTS_TARBALL"] = previous
  end

  def import_index(entries)
    Ports::Openbsd::PackageIndexFetcher.stub(:new, ->(**) { FakeIndexFetcher.new(entries) }) do
      Ports::Openbsd::PortsTarball.stub(:new, ->(**) { FakeTarball.new }) do
        Ports::Importer.call(platform: platforms(:openbsd), tree_path: "/nonexistent/ports", use_ftp_fallback: true)
      end
    end
  end

  class FakeTarball
    def with_tree = nil
    def url = "fake"
  end

  class FakeIndexFetcher
    attr_reader :consulted

    def initialize(entries)
      @entries = entries
      @consulted = false
    end

    def each_entry
      @consulted = true
      @entries
    end

    def release = "7.9"
    def index_url = "https://example.invalid/index.txt"
  end
end
