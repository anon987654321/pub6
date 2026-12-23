# frozen_string_literal: true

require "digest"
require "open3"
require "rubygems/package"
require "tempfile"
require "zlib"
require_relative "production_host"

module Master
  # A private, byte-exact archive of a committed tree, never the working copy.
  module Snapshot
    SCOPES = %w[MASTER RAILS OPENBSD STUDIO BIZ].freeze
    module_function

    def run(args, root:, env: ENV, io: $stdout)
      return result("REFUSED", "snapshots are prohibited on production") if ProductionHost.detected?(env: env)

      destination, scope = args
      unless args.size.between?(1, 2) && destination.end_with?(".tgz") && (scope.nil? || SCOPES.include?(scope))
        return result("REFUSED", "usage: master snapshot OUTPUT.tgz [MASTER|RAILS|OPENBSD|STUDIO|BIZ]")
      end

      root = File.realpath(root)
      destination = outside(root, destination)
      revision = git(root, "rev-parse", "--verify", "HEAD^{commit}").strip
      format = git(root, "rev-parse", "--show-object-format").strip
      digest = { "sha1" => Digest::SHA1, "sha256" => Digest::SHA256 }.fetch(format)
      selection = scope ? ["--", scope] : []
      expected = inventory(root, revision, selection)
      raise ArgumentError, "empty snapshot scope" if expected.empty?

      checksum = write(root, destination, revision, selection, expected, digest)
      io.puts "snapshot0: revision: #{revision}"
      io.puts "snapshot0: files: #{expected.size}"
      io.puts "snapshot0: sha256: #{checksum}"
      io.puts "snapshot0: path: #{destination}"
      result("PASS", "committed source verified; uncommitted changes and runtime data excluded")
    rescue ArgumentError, KeyError, IOError, SystemCallError, Gem::Package::TarInvalidError, Zlib::Error => error
      result("INCONCLUSIVE", error.message)
    end

    def outside(root, destination)
      path = File.expand_path(destination)
      path = File.join(File.realpath(File.dirname(path)), File.basename(path))
      raise ArgumentError, "snapshot must live outside checkout" if path == root || path.start_with?("#{root}/")
      raise ArgumentError, "snapshot destination already exists" if File.exist?(path) || File.symlink?(path)

      path
    end

    def git(root, *args)
      output, error, status = Open3.capture3("git", "--no-replace-objects", "-C", root, *args, binmode: true)
      raise IOError, "git #{args.first} failed: #{error.strip}" unless status.success?

      output
    end

    def inventory(root, revision, selection)
      git(root, "ls-tree", "-r", "-z", "--full-tree", revision, *selection).split("\0").to_h do |line|
        metadata, path = line.split("\t", 2)
        mode, type, oid = metadata.split(" ")
        raise ArgumentError, "unsupported Git entry: #{path.inspect}" unless type == "blob" && %w[100644 100755 120000].include?(mode)

        [path, [mode, oid]]
      end
    end

    def write(root, destination, revision, selection, expected, digest)
      Tempfile.create(["master-snapshot-", ".tar"]) do |tar|
        git(root, "-c", "tar.umask=0022", "archive", "--format=tar", "--output=#{tar.path}", revision, *selection)
        Tempfile.create([".master-snapshot-", ".tgz"], File.dirname(destination)) do |output|
          output.binmode
          gzip = Zlib::GzipWriter.new(output)
          gzip.mtime = 0
          File.open(tar.path, "rb") { |input| IO.copy_stream(input, gzip) }
          gzip.finish
          output.flush
          output.fsync
          verify(output.path, expected, digest)
          checksum = Digest::SHA256.file(output.path).hexdigest
          # Linking the verified temporary inode publishes without overwriting an existing path.
          File.link(output.path, destination)
          checksum
        end
      end
    end

    def verify(path, expected, digest)
      remaining = expected.dup
      paths = nil
      Zlib::GzipReader.open(path) do |gzip|
        Gem::Package::TarReader.new(gzip).each do |entry|
          next if entry.header.typeflag == "g"

          if entry.header.typeflag == "x"
            raise IOError, "consecutive archive path headers" if paths

            paths = pax_paths(entry)
            next
          end
          name, link = paths&.values_at("path", "linkpath")
          paths = nil
          next if entry.directory? && !link

          name ||= entry.full_name.b
          mode, oid = remaining.delete(name) || raise(IOError, "unexpected archive entry: #{name.inspect}")
          actual = blob_digest(entry, mode, digest, link:)
          raise IOError, "archive bytes differ: #{name.inspect}" unless actual == oid
        end
        gzip.read # Consume and validate gzip trailer, including its CRC.
      end
      raise IOError, "archive path header lacks an entry" if paths
      raise IOError, "archive omitted #{remaining.size} Git entries" unless remaining.empty?
    end

    # Git puts paths too long for ustar into separate byte-counted PAX records.
    # Apply only its path overrides; unsupported metadata cannot change proof.
    def pax_paths(entry)
      raise IOError, "oversized archive path header" if entry.header.size > 65_536

      bytes = entry.read.to_s.b
      raise IOError, "empty archive path header" if bytes.empty?

      paths = {}
      offset = 0
      while offset < bytes.bytesize
        length = /\G([1-9][0-9]{0,4}) /.match(bytes, offset)
        raise IOError, "invalid archive path record length" unless length

        boundary = offset + length[1].to_i
        size = boundary - length.end(0)
        raise IOError, "invalid archive path record" unless size.positive? && boundary <= bytes.bytesize

        record = bytes.byteslice(length.end(0), size)
        raise IOError, "invalid archive path record" unless record.end_with?("\n")

        key, separator, value = record.delete_suffix("\n").partition("=")
        unless %w[path linkpath].include?(key) && !paths.key?(key) && separator == "=" && !value.empty?
          raise IOError, "unsupported archive path record"
        end
        paths[key] = value
        offset = boundary
      end
      paths
    end

    def blob_digest(entry, mode, digest, link: nil)
      if mode == "120000"
        raise IOError, "archive entry is not a symlink" unless entry.header.typeflag == "2"

        target = link || entry.header.linkname.b
        return digest.hexdigest("blob #{target.bytesize}\0".b + target)
      end
      raise IOError, "archive entry mode differs" unless !link && entry.file? && (entry.header.mode & 0o777) == mode.to_i(8) & 0o777

      hash = digest.new
      hash.update("blob #{entry.header.size}\0")
      hash.update(entry.read(65_536)) until entry.eof?
      hash.hexdigest
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
