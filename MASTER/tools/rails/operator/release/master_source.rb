# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require_relative "../../../../lib/master/production_host"

module Deploy
  # Prepare native MASTER source, never install dependencies or activate it.
  class MasterSource
    REQUIRED = %w[
      MASTER/lib/master.rb MASTER/lib/master/web.rb
      MASTER/constitution.yml MASTER/data/law_evidence.yml
      MASTER/data/receipt_schema.yml MASTER/data/review_evidence_classes.yml
      MASTER/data/structured_output.yml
      MASTER/data/council_personas.yml
      MASTER/data/council_default_personas.yml
      MASTER/data/tokens.yml
      MASTER/data/fix_metrics.yml MASTER/data/free_compute_lanes.yml
      MASTER/data/standing_intents.yml MASTER/data/todo_gates_root.yml
      MASTER/data/voice_sound.yml MASTER/data/features.yml
      RAILS/master/config.ru RAILS/master/falcon.rb RAILS/master/probe.rb
      RAILS/master/Gemfile RAILS/master/Gemfile.lock RAILS/master/Rakefile RAILS/master/bin/rails
      RAILS/master/config/boot.rb RAILS/master/config/application.rb
      RAILS/master/config/environment.rb RAILS/master/config/routes.rb
      RAILS/master/config/initializers/master_runtime.rb
      RAILS/master/config/locales/about.en.yml RAILS/master/config/locales/about.nb.yml
      RAILS/master/app/controllers/face_controller.rb
      RAILS/master/index.html RAILS/master/particles.js RAILS/master/speech.js
      RAILS/master/voice_dsp.js
      RAILS/master/manifest.webmanifest RAILS/master/icon.svg RAILS/master/worker.js
      RAILS/__shared/public/fonts/JetBrainsMonoNerdFont-Regular.woff2
      RAILS/__shared/public/fonts/JetBrainsMono-OFL.txt
      RAILS/__shared/public/styles/tokens.css
      RAILS/__shared/frontend/dot_navigation.js
      RAILS/__shared/app/assets/stylesheets/dot_navigation.css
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
      require_clean_main!(sha)

      rows = entries(sha)
      directory = Dir.mktmpdir("master-#{sha}-", parent)
      complete = false
      begin
        files = rows.map { |row| copy(directory, row) }
        seal_manifest(directory, { revision: sha, scope: "native MASTER source only", files: files })
        verify(directory, revision: sha)
        require_clean_main!(sha)
        complete = true
        directory
      ensure
        FileUtils.remove_entry_secure(directory) unless complete
      end
    end

    # The trusted Git revision, not release.json, defines the expected payload.
    def verify(directory, revision:)
      raise ArgumentError, "release verification prohibited on production" if Master::ProductionHost.detected?
      validate_revision!(revision)
      check_directory!(directory)

      rows = entries(revision)
      expected, directories = expected_layout(rows)
      check_layout!(directory, expected, directories)
      directories.each { |path| check_directory!(File.join(directory, path)) }
      files = verify_files(directory, rows)
      verify_manifest(directory, revision: revision, files: files)
    rescue JSON::ParserError
      raise ArgumentError, "malformed release manifest"
    end

    private

    def seal_manifest(directory, manifest)
      path = File.join(directory, "release.json")
      File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        file.write(JSON.pretty_generate(manifest) + "\n")
        file.flush
        file.chmod(0o444)
        file.fsync
      end
    end

    def validate_revision!(revision)
      return if revision.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/) &&
                git("rev-parse", "--verify", "#{revision}^{commit}").chomp == revision

      raise ArgumentError, "exact Git commit required"
    end

    def expected_layout(rows)
      expected = rows.map(&:first) + ["release.json"]
      directories = expected.flat_map do |path|
        parts = path.split("/")
        (1...parts.length).map { |length| parts.first(length).join("/") }
      end.uniq
      [expected, directories]
    end

    def check_layout!(directory, expected, directories)
      actual = Dir.glob("**/*", File::FNM_DOTMATCH, base: directory).reject { |path| path == "." }
      return if actual.sort == (expected + directories).sort

      raise ArgumentError, "release paths differ from pinned source"
    end

    def verify_files(directory, rows)
      rows.map do |path, mode, oid|
        destination = File.join(directory, path)
        stat = File.lstat(destination)
        unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o7777) == (mode == "100755" ? 0o555 : 0o444)
          raise ArgumentError, "unsafe release file: #{path}"
        end

        bytes = File.binread(destination)
        raise ArgumentError, "release bytes differ: #{path}" unless bytes == git("cat-file", "blob", oid)

        { path: path, mode: mode, git_blob: oid, sha256: Digest::SHA256.hexdigest(bytes), bytes: bytes.bytesize }
      end
    end

    def verify_manifest(directory, revision:, files:)
      path = File.join(directory, "release.json")
      stat = File.lstat(path)
      unless stat.file? && stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o7777) == 0o444
        raise ArgumentError, "unsafe release manifest"
      end

      expected = { revision: revision, scope: "native MASTER source only", files: files }
      unless JSON.parse(File.read(path), symbolize_names: true) == expected
        raise ArgumentError, "release manifest differs from pinned source"
      end

      expected
    end

    def check_directory!(path)
      stat = File.lstat(path)
      unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o022).zero?
        raise ArgumentError, "unsafe release directory: #{path}"
      end
    end

    def require_clean_main!(sha)
      unless File.realpath(git("rev-parse", "--show-toplevel").chomp) == @root &&
             git("rev-parse", "--verify", "HEAD").chomp == sha &&
             git("branch", "--show-current").chomp == "main" &&
             git("rev-parse", "--verify", "refs/remotes/origin/main").chomp == sha &&
             git("status", "--porcelain=v1", "--untracked-files=all").empty?
        raise ArgumentError, "clean main at cached origin/main required"
      end
    end

    def entries(sha)
      rows = git("ls-tree", "-r", "-z", sha, "--", *SCOPE).split("\0").map do |line|
        metadata, path = line.split("\t", 2)
        mode, type, oid = metadata.split(" ")
        unless type == "blob" && %w[100644 100755].include?(mode) &&
               (path.match?(%r{\A(?:MASTER/|RAILS/master/)(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) ||
                (path.start_with?("RAILS/__shared/") && REQUIRED.include?(path))) &&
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
      File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        file.write(bytes)
        file.flush
        file.chmod(mode == "100755" ? 0o555 : 0o444)
        file.fsync
      end
      sha256 = Digest::SHA256.hexdigest(bytes)
      raise IOError, "staged bytes mismatch: #{path}" unless Digest::SHA256.file(destination).hexdigest == sha256

      { path: path, mode: mode, git_blob: oid, sha256: sha256, bytes: bytes.bytesize }
    end

    def git(*args)
      env = { "GIT_OPTIONAL_LOCKS" => "0", "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_INDEX_FILE" => nil }
      out, err, status = Open3.capture3(env, "git", "--no-replace-objects", "--literal-pathspecs", "-C", @root, *args, binmode: true)
      raise ArgumentError, "git #{args.first}: #{err.strip}" unless status.success?

      out
    end
  end
end
