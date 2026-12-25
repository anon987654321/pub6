# frozen_string_literal: true

require "fileutils"

module Shared
  # Point-in-time backup of the primary database, using SQLite's own VACUUM INTO
  # (a consistent, defragmented copy that doesn't lock writers out). Gzips the
  # copy and keeps the last KEEP snapshots. This is the stopgap that runs while
  # litestream is uninstalled/unconfigured — real, restorable backups of the
  # irreplaceable user data with no extra binary or credentials.
  #
  # Same-disk by default (accidental-delete / corruption / bad-migration recovery,
  # NOT disk-failure DR). Point PUB4_BACKUP_DIR at an off-host mount, or copy the
  # snapshots off the box, for true disaster recovery.
  class DatabaseSnapshotJob < ApplicationJob
    queue_as :bulk

    KEEP = 7

    def perform
      dir = backup_dir
      # A snapshot holds every member's data, password digests included. The live
      # database is 0750; its copies must not be more readable than it is.
      FileUtils.mkdir_p(dir, mode: 0o700)
      File.chmod(0o700, dir)
      stamp = Time.current.utc.strftime("%Y%m%d-%H%M%S")
      target = File.join(dir, "production-#{stamp}.sqlite3")

      connection = ActiveRecord::Base.connection
      connection.execute("VACUUM INTO #{connection.quote(target)}")
      File.chmod(0o600, target)
      unless system("gzip", "-f", target)
        # An uncompressed copy is never rotated; leaving it would keep a full database on disk.
        FileUtils.rm_f(target)
        raise "database snapshot: gzip failed for #{target}"
      end

      rotate(dir)
      "#{target}.gz"
    end

    private

    def backup_dir
      ENV["PUB4_BACKUP_DIR"].presence || Rails.root.join("..", "backups").to_s
    end

    def rotate(dir)
      snapshots = Dir.glob(File.join(dir, "production-*.sqlite3.gz")).sort
      snapshots.each { |path| File.chmod(0o600, path) }
      File.delete(*snapshots[0...-KEEP].to_a)
    end
  end
end
