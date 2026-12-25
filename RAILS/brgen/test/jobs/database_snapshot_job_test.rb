# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class Shared::DatabaseSnapshotJobTest < ActiveSupport::TestCase
  # VACUUM INTO cannot run inside a transaction, and in production the job runs
  # outside one; drop the per-test transaction so the test exercises the real path.
  self.use_transactional_tests = false

  test "writes a gzipped point-in-time snapshot of the primary database" do
    Dir.mktmpdir do |dir|
      ENV["PUB4_BACKUP_DIR"] = dir
      result = Shared::DatabaseSnapshotJob.new.perform
      assert File.exist?(result), "the snapshot file should exist"
      assert_match(/production-\d{8}-\d{6}\.sqlite3\.gz\z/, result)
      assert_operator File.size(result), :>, 0, "the snapshot should not be empty"
    ensure
      ENV.delete("PUB4_BACKUP_DIR")
    end
  end
  test "the snapshot and its directory are private to the app user" do
    Dir.mktmpdir do |dir|
      ENV["PUB4_BACKUP_DIR"] = dir
      old = File.join(dir, "production-20200101-000000.sqlite3.gz")
      File.write(old, "x")
      File.chmod(0o644, old)

      result = Shared::DatabaseSnapshotJob.new.perform

      assert_equal 0o700, File.stat(dir).mode & 0o777
      assert_equal 0o600, File.stat(result).mode & 0o777
      assert_equal 0o600, File.stat(old).mode & 0o777, "older snapshots are tightened too"
    ensure
      ENV.delete("PUB4_BACKUP_DIR")
    end
  end

  test "a failed gzip leaves no uncompressed copy behind" do
    Dir.mktmpdir do |dir|
      ENV["PUB4_BACKUP_DIR"] = dir
      job = Shared::DatabaseSnapshotJob.new
      job.define_singleton_method(:system) { |*| false }

      assert_raises(RuntimeError) { job.perform }

      assert_empty Dir.glob(File.join(dir, "production-*.sqlite3"))
    ensure
      ENV.delete("PUB4_BACKUP_DIR")
    end
  end
  test "fails when gzip cannot produce the snapshot" do
    Dir.mktmpdir do |dir|
      ENV["PUB4_BACKUP_DIR"] = dir
      job = Shared::DatabaseSnapshotJob.new
      job.define_singleton_method(:system) { |*| false }

      error = assert_raises(RuntimeError) { job.perform }

      assert_match(/gzip failed/, error.message)
    ensure
      ENV.delete("PUB4_BACKUP_DIR")
    end
  end
end
