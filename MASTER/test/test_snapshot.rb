# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/snapshot"

class TestSnapshot < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @root = File.join(@dir, "repo")
    Dir.mkdir(@root)
    Dir.mkdir(File.join(@root, "MASTER"))
    git("init", "-q")
    git("config", "user.email", "fixture@example.invalid")
    git("config", "user.name", "Fixture")
    File.binwrite(File.join(@root, "MASTER", "source.rb"), "# preserved\r\nputs :ok")
    File.binwrite(File.join(@root, "MASTER", "binary"), "\x00\xff".b)
    File.chmod(0o755, File.join(@root, "MASTER", "binary"))
    File.symlink("source.rb", File.join(@root, "MASTER", "link"))
    git("add", ".")
    git("commit", "-qm", "fixture")
    @output = File.join(@dir, "source.tgz")
    @io = StringIO.new
  end

  def teardown = FileUtils.remove_entry(@dir)

  def git(*args)
    system("git", "-C", @root, *args, exception: true)
  end

  def snapshot(*args, env: {})
    Master::Snapshot.run(args, root: @root, env: env, io: @io)
  end

  def test_committed_bytes_modes_and_links_are_verified
    File.write(File.join(@root, "MASTER", "source.rb"), "uncommitted")
    assert_equal "PASS", snapshot(@output, "MASTER").status
    assert_equal 0o600, File.stat(@output).mode & 0o777
    assert_includes @io.string, Digest::SHA256.file(@output).hexdigest
    assert_includes @io.string, "files: 3"
    Zlib::GzipReader.open(@output) do |gzip|
      Gem::Package::TarReader.new(gzip).each do |entry|
        next unless entry.full_name == "MASTER/source.rb"

        assert_equal "# preserved\r\nputs :ok", entry.read
      end
    end
    previous = Digest::SHA256.file(@output).hexdigest
    assert_equal "INCONCLUSIVE", snapshot(@output).status
    assert_equal previous, Digest::SHA256.file(@output).hexdigest
  end

  def test_export_ignore_is_not_a_lossless_snapshot
    File.write(File.join(@root, ".gitattributes"), "MASTER/source.rb export-ignore\n")
    git("add", ".gitattributes")
    git("commit", "-qm", "omit")
    assert_equal "INCONCLUSIVE", snapshot(@output).status
    refute File.exist?(@output)
  end

  def test_git_extended_names_and_link_targets_are_verified
    name = ("é" * 54) + "\nleaf"
    master = File.join(@root, "MASTER")
    File.write(File.join(master, name), "committed\n")
    File.symlink(name, File.join(master, ("ø" * 54) + "long-link"))
    git("add", ".")
    git("commit", "-qm", "extended paths")

    result = snapshot(@output, "MASTER")
    assert_equal "PASS", result.status, result.reason
    assert_includes @io.string, "files: 5"
    assert_includes @io.string, Digest::SHA256.file(@output).hexdigest
  end

  def test_archive_path_records_reject_trailing_fragments_and_unknown_keys
    ["", "12 path=abc\n20 linkpath=x\n", "12 size=123\n"].each do |data|
      entry = StringIO.new(data)
      entry.define_singleton_method(:header) { Struct.new(:size).new(data.bytesize) }
      assert_raises(IOError) { Master::Snapshot.pax_paths(entry) }
    end
  end

  def test_production_and_checkout_output_are_refused
    assert_equal "REFUSED", snapshot(@output, env: { "MASTER_PRODUCTION" => "1" }).status
    refute File.exist?(@output)
    inside = File.join(@root, "source.tgz")
    assert_equal "INCONCLUSIVE", snapshot(inside).status
    refute File.exist?(inside)
  end
end
