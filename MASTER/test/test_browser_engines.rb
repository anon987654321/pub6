# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/browser_engines"

class TestBrowserEngines < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    @env = { "XDG_DATA_HOME" => @dir }
    @io = StringIO.new
    @runner = Object.new
    @runner.define_singleton_method(:capture) { |*, **| raise "unexpected subprocess" }
  end

  def teardown = FileUtils.rm_r(@dir)

  def engines(env: @env, platform: "aarch64-macos")
    Master::BrowserEngines.new(env: env, io: @io, runner: @runner, platform: platform)
  end

  def test_plan_pins_mac_and_linux_assets_without_installing
    assert_equal "PASS", engines.run(["plan"]).status
    assert_includes @io.string, "lightpanda-aarch64-macos"
    assert_includes @io.string, "obscura-aarch64-macos.tar.gz"
    assert_match(/sha256=[0-9a-f]{64}/, @io.string)
    assert_empty Dir.children(@dir)
    assert_equal "PASS", engines(platform: "x86_64-linux").run(["plan"]).status
    assert_includes @io.string, "obscura-x86_64-linux.tar.gz"
    assert_equal "INCONCLUSIVE", engines(platform: "aarch64-openbsd").run(["plan"]).status
  end

  def test_production_refuses_before_any_install_or_discovery
    service = engines(env: @env.merge("MASTER_PRODUCTION" => "1"))
    %w[plan prepare verify].each { |action| assert_equal "REFUSED", service.run([action]).status }
    assert_nil service.resolve("obscura")
    assert_empty Dir.children(@dir)
  end

  def test_explicit_override_is_not_a_managed_integrity_receipt
    path = File.join(@dir, "lightpanda")
    File.write(path, "fixture")
    File.chmod(0o700, path)
    service = engines(env: @env.merge("MASTER_LIGHTPANDA_BIN" => path))
    assert_equal path, service.resolve("lightpanda")
    assert_equal "PASS", service.run(%w[verify lightpanda]).status
    assert_includes service.run(%w[verify lightpanda]).reason, "operator-trusted"
    assert_nil engines(env: @env.merge("MASTER_LIGHTPANDA_BIN" => "lightpanda")).resolve("lightpanda")
    assert_equal "INCONCLUSIVE", engines.run(%w[verify lightpanda]).status
  end

  def archive(entries)
    path = File.join(@dir, "fixture.tar.gz")
    raw = StringIO.new("".b)
    Gem::Package::TarWriter.new(raw) do |tar|
      entries.each { |name, bytes| tar.add_file_simple(name, 0o700, bytes.bytesize) { |io| io.write(bytes) } }
    end
    Zlib::GzipWriter.open(path) { |gzip| gzip.write(raw.string) }
    path
  end

  def test_archive_accepts_only_two_expected_regular_files
    payload = File.join(@dir, "payload")
    Dir.mkdir(payload)
    path = archive("obscura" => "main", "obscura-worker" => "worker")
    engines.send(:unpack_obscura, path, payload)
    assert_equal "main", File.read(File.join(payload, "obscura"))
    assert_equal "worker", File.read(File.join(payload, "obscura-worker"))
    unsafe = archive("../escape" => "not allowed")
    assert_raises(IOError) { engines.send(:unpack_obscura, unsafe, payload) }
    refute File.exist?(File.join(@dir, "escape"))
  end

  def test_prepare_reuses_valid_managed_install_without_download
    requires("unprivileged_user")
    service = engines
    spec = service.send(:asset, "obscura")
    root = File.join(@dir, "master/browsers")
    target = service.send(:destination, "obscura", spec)
    FileUtils.mkdir_p(target, mode: 0o700)
    files = %w[obscura obscura-worker].to_h do |name|
      path = File.join(target, name)
      File.write(path, "fixture #{name}")
      File.chmod(0o700, path)
      [name, Digest::SHA256.file(path).hexdigest]
    end
    receipt = File.join(target, "receipt.json")
    File.write(receipt, JSON.generate(archive_sha256: spec[:sha], files: files))
    File.chmod(0o600, receipt)
    assert_equal File.join(target, "obscura"), service.resolve("obscura")
    assert_equal "PASS", service.run(%w[prepare obscura]).status
    File.write(File.join(target, "obscura-worker"), "changed")
    assert_nil service.resolve("obscura")
    assert_equal "INCONCLUSIVE", service.run(%w[prepare obscura]).status
  end

  def test_wrong_digest_refuses_before_unpack_or_execution
    @runner.define_singleton_method(:capture) do |argv, **|
      File.write(argv.fetch(argv.index("--output") + 1), "wrong")
      ["", 0]
    end
    spec = { url: "https://github.com/example", size: 5, sha: "0" * 64 }
    assert_raises(IOError) { engines.send(:download, spec, File.join(@dir, "download"), @dir) }
  end
end
