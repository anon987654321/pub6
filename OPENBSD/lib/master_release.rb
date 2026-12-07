# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require_relative "../../MASTER/lib/master/production_host"

module Deploy
  # Prepare native MASTER source, never install dependencies or activate it.
  class MasterRelease
    REQUIRED = %w[
      MASTER/lib/master.rb MASTER/lib/master/web.rb
      MASTER/constitution.yml MASTER/REFERENCE.yml MASTER/data/law_evidence.yml
      MASTER/web/config.ru MASTER/web/index.html MASTER/web/particles.js MASTER/web/speech.js
    ].freeze
    SCOPE = (REQUIRED + ["MASTER/lib"]).uniq.freeze

    def initialize(root:)
      @root = File.realpath(root)
    end

    def stage(parent)
      raise ArgumentError, "release staging prohibited on production" if Master::ProductionHost.detected?

      parent = File.realpath(parent)
      if parent == @root || parent.start_with?("#{@root}/")
        raise ArgumentError, "stage outside the source checkout"
      end

      sha = git("rev-parse", "--verify", "HEAD").chomp
      unless git("branch", "--show-current").chomp == "main" &&
             git("rev-parse", "--verify", "refs/remotes/origin/main").chomp == sha &&
             git("status", "--porcelain=v1", "--untracked-files=all").empty?
        raise ArgumentError, "clean main at cached origin/main required"
      end

      rows = entries(sha)
      directory = Dir.mktmpdir("master-#{sha}-", parent)
      begin
        files = rows.map { |row| copy(directory, row) }
        manifest = { revision: sha, scope: "native MASTER source only", files: files }
        File.write(File.join(directory, "release.json"), JSON.pretty_generate(manifest) + "\n")
        directory
      rescue Exception
        FileUtils.remove_entry_secure(directory)
        raise
      end
    end

    private

    def entries(sha)
      rows = git("ls-tree", "-r", "-z", sha, "--", *SCOPE).split("\0").map do |line|
        metadata, path = line.split("\t", 2)
        mode, type, oid = metadata.split(" ")
        unless type == "blob" && %w[100644 100755].include?(mode) &&
               path.match?(%r{\AMASTER/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) &&
               (path.split("/") & %w[. ..]).empty?
          raise ArgumentError, "unsupported release entry: #{path.inspect}"
        end

        [path, mode, oid]
      end
      missing = REQUIRED - rows.map(&:first)
      raise ArgumentError, "missing release paths: #{missing.join(', ')}" unless missing.empty?

      rows
    end

    def copy(directory, row)
      path, mode, oid = row
      bytes = git("cat-file", "blob", oid)
      digest = oid.length == 64 ? Digest::SHA256 : Digest::SHA1
      actual = digest.hexdigest("blob #{bytes.bytesize}\0".b + bytes)
      raise ArgumentError, "Git blob mismatch: #{path}" unless actual == oid

      destination = File.join(directory, path)
      FileUtils.mkdir_p(File.dirname(destination))
      File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(bytes) }
      sha256 = Digest::SHA256.hexdigest(bytes)
      raise IOError, "staged bytes mismatch: #{path}" unless Digest::SHA256.file(destination).hexdigest == sha256

      File.chmod(mode == "100755" ? 0o555 : 0o444, destination)
      { path: path, mode: mode, git_blob: oid, sha256: sha256, bytes: bytes.bytesize }
    end

    def git(*args)
      out, err, status = Open3.capture3({ "GIT_OPTIONAL_LOCKS" => "0" }, "git", "-C", @root, *args, binmode: true)
      raise ArgumentError, "git #{args.first}: #{err.strip}" unless status.success?

      out
    end
  end
end
