# frozen_string_literal: true

require "minitest/autorun"
require_relative "../tools/rails/operator/release/master_source"

class TestMasterSource < Minitest::Test
  # The release stages a fixed list; the face reads its files at boot. A file
  # the face reads and the list omits passes staging and answers 500 on /health.
  def test_the_staged_list_carries_every_file_the_face_reads
    require_relative "../lib/master"
    require_relative "../lib/master/web"
    root = File.expand_path("../..", __dir__)
    read = %i[TOKENS FACE PARTICLES SPEECH VOICE_DSP DOT_SCRIPT DOT_STYLE].map { |name| Master::Web.const_get(name) }
    read << File.join(root, "MASTER", "data", "tokens.yml")
    read.each do |path|
      relative = path.delete_prefix("#{root}/")
      assert_includes Deploy::MasterSource::REQUIRED, relative, "#{relative} is read at boot but not staged"
    end
  end

  # MASTER/lib ships whole, so any data file it names may be read behind a web
  # endpoint. operator.yml names the SSH host and identity file and stays home.
  def test_the_staged_list_carries_every_data_file_the_library_reads
    root = File.expand_path("../..", __dir__)
    library = Dir[File.join(root, "MASTER/lib/**/*.rb")].map { |path| File.read(path, encoding: "UTF-8") }.join("\n")
    Dir[File.join(root, "MASTER/data/*")].map { |path| path.delete_prefix("#{root}/") }.each do |relative|
      next if relative == "MASTER/data/operator.yml" || !library.include?(File.basename(relative))

      assert_includes Deploy::MasterSource::REQUIRED, relative, "#{relative} is named by MASTER/lib but not staged"
    end
    refute_includes Deploy::MasterSource::REQUIRED, "MASTER/data/operator.yml"
  end

  def test_stage_pinned_bytes_without_secrets_or_mutable_checkout
    fixture do |root, output|
      dir = Deploy::MasterSource.new(root: root).stage(output)
      receipt = JSON.parse(File.read(File.join(dir, "release.json")))
      assert_equal git(root, "rev-parse", "HEAD").strip, receipt.fetch("revision")
      assert_equal Deploy::MasterSource::REQUIRED.sort, receipt.fetch("files").map { |f| f.fetch("path") }.sort
      receipt.fetch("files").each do |file|
        path = File.join(dir, file.fetch("path"))
        assert_equal file.fetch("sha256"), Digest::SHA256.file(path).hexdigest
        assert_equal file.fetch("bytes"), File.size(path)
      end
      refute File.exist?(File.join(dir, "MASTER/.master/token"))
      File.write(File.join(root, "RAILS/master/index.html"), "changed")
      assert_equal "RAILS/master/index.html\n", File.read(File.join(dir, "RAILS/master/index.html"))
    end
  end

  # The fixture checkout holds placeholder bytes; only the real ones show
  # whether the runtime boots from the files a release carries.
  def test_released_files_are_enough_to_load_the_runtime
    checkout = File.expand_path("../..", __dir__)
    Dir.mktmpdir do |dir|
      released = Deploy::MasterSource::REQUIRED | Dir.glob("MASTER/lib/**/*.rb", base: checkout)
      released.each do |path|
        target = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(target))
        FileUtils.cp(File.join(checkout, path), target)
      end
      script = "ARGV.each { |path| require path }; Master::Constitution.load.evidence_guide"
      files = %w[MASTER/lib/master.rb MASTER/lib/master/web.rb].map { |path| File.join(dir, path) }
      out, status = Open3.capture2e(RbConfig.ruby, "-e", script, *files)
      assert status.success?, out
    end
  end

  def test_stage_preserves_committed_lock_bytes
    fixture do |root, output|
      lock = "RAILS/master/Gemfile.lock"
      bytes = "pinned bundle fixture\n"
      File.write(File.join(root, lock), bytes)
      git(root, "add", lock)
      git(root, "commit", "-qm", "lock fixture")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      release = Deploy::MasterSource.new(root: root)
      dir = release.stage(output)
      assert_equal bytes, File.read(File.join(dir, lock))
      receipt = release.verify(dir, revision: git(root, "rev-parse", "HEAD").strip)
      assert_includes receipt.fetch(:files).map { |file| file.fetch(:path) }, lock
    end
  end

  def test_missing_committed_lock_refuses_staging
    fixture do |root, output|
      lock = "RAILS/master/Gemfile.lock"
      git(root, "rm", lock)
      git(root, "commit", "-qm", "remove lock")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      error = assert_raises(ArgumentError) { Deploy::MasterSource.new(root: root).stage(output) }
      assert_includes error.message, lock
      assert_empty Dir.children(output)
    end
  end

  def test_verify_rejects_tampered_content_manifest_and_extra_files
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      dir = release.stage(output)
      revision = git(root, "rev-parse", "HEAD").strip
      assert_equal revision, release.verify(dir, revision: revision).fetch(:revision)

      extra = File.join(dir, "extra")
      File.write(extra, "unexpected")
      assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
      File.delete(extra)

      verify_rejects_manifest_tampering(release, dir, revision)
      verify_rejects_source_tampering(release, dir, revision)
    end
  end

  def verify_rejects_manifest_tampering(release, dir, revision)
    manifest = File.join(dir, "release.json")
    original = File.read(manifest)
    assert_equal 0o444, File.stat(manifest).mode & 0o7777
    File.chmod(0o644, manifest)
    assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    File.write(manifest, "{}")
    File.chmod(0o444, manifest)
    assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    File.chmod(0o644, manifest)
    File.write(manifest, "{")
    File.chmod(0o444, manifest)
    error = assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    assert_equal "malformed release manifest", error.message
    File.chmod(0o644, manifest)
    File.write(manifest, original)
    File.chmod(0o444, manifest)
  end

  def verify_rejects_source_tampering(release, dir, revision)
    path = File.join(dir, "RAILS/master/index.html")
    File.chmod(0o644, path)
    assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    File.write(path, "tampered")
    File.chmod(0o444, path)
    assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
  end

  def test_manifest_hardlink_is_refused
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      dir = release.stage(output)
      revision = git(root, "rev-parse", "HEAD").strip
      File.link(File.join(dir, "release.json"), File.join(output, "linked.json"))
      assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    end
  end

  def test_source_change_during_stage_refuses_and_removes_partial_release
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      original = release.method(:verify)
      release.define_singleton_method(:verify) do |directory, revision:|
        result = original.call(directory, revision: revision)
        File.write(File.join(root, "untracked"), "concurrent edit")
        result
      end
      assert_raises(ArgumentError) { release.stage(output) }
      assert_empty Dir.children(output)
    end
  end

  def test_group_writable_release_directory_is_refused
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      dir = release.stage(output)
      revision = git(root, "rev-parse", "HEAD").strip
      File.chmod(0o775, File.join(dir, "RAILS/master"))
      assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    end
  end

  def test_wrong_git_environment_cannot_redirect_staging
    fixture do |root, output|
      previous = ENV["GIT_DIR"]
      ENV["GIT_DIR"] = File.join(root, "nonexistent")
      dir = Deploy::MasterSource.new(root: root).stage(output)
      assert File.file?(File.join(dir, "release.json"))
    ensure
      ENV["GIT_DIR"] = previous
    end
  end

  def test_stage_survives_a_callers_rescue_context
    fixture do |root, output|
      begin
        raise ArgumentError, "caller error"
      rescue ArgumentError
        dir = Deploy::MasterSource.new(root: root).stage(output)
        assert File.file?(File.join(dir, "release.json"))
      end
    end
  end

  def test_verify_rejects_symlink_even_when_content_matches
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      dir = release.stage(output)
      revision = git(root, "rev-parse", "HEAD").strip
      path = File.join(dir, "RAILS/master/index.html")
      File.delete(path)
      File.symlink(File.join(root, "RAILS/master/index.html"), path)
      assert_raises(ArgumentError) { release.verify(dir, revision: revision) }
    end
  end

  def test_dirty_tree_and_inside_checkout_refused
    fixture do |root, output|
      release = Deploy::MasterSource.new(root: root)
      assert_raises(ArgumentError) { release.stage(root) }
      File.write(File.join(root, "untracked"), "dirty")
      assert_raises(ArgumentError) { release.stage(output) }
      assert_empty Dir.children(output)
    end
  end

  def test_symlink_refused_even_when_tracked
    fixture do |root, output|
      File.symlink("/etc/passwd", File.join(root, "MASTER/lib/unsafe.rb"))
      git(root, "add", ".")
      git(root, "commit", "-qm", "link")
      git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
      assert_raises(ArgumentError) { Deploy::MasterSource.new(root: root).stage(output) }
      assert_empty Dir.children(output)
    end
  end

  def test_production_refusal
    fixture do |root, output|
      old = ENV["MASTER_PRODUCTION"]
      ENV["MASTER_PRODUCTION"] = "1"
      assert_raises(ArgumentError) { Deploy::MasterSource.new(root: root).stage(output) }
      assert_empty Dir.children(output)
    ensure
      ENV["MASTER_PRODUCTION"] = old
    end
  end

  private

  def fixture
    Dir.mktmpdir do |dir|
      # The staging safety check refuses group- or world-writable release
      # directories by design. A contributor sandbox can run umask 002, under
      # which mkdir_p itself creates the directories the check would then
      # refuse. Pin the umask for everything the fixture creates -- including
      # what stage makes -- so the fixture tests the check, not the caller's
      # umask. The deliberate chmod-based refusal tests below are unaffected.
      old_umask = File.umask(0o022)
      begin
        root = File.join(dir, "source")
        output = File.join(dir, "output")
        FileUtils.mkdir_p([root, output])
        paths = Deploy::MasterSource::REQUIRED + ["MASTER/.master/token"]
        paths.each do |path|
          target = File.join(root, path)
          FileUtils.mkdir_p(File.dirname(target))
          File.write(target, "#{path}\n")
        end
        git(root, "init", "-q", "-b", "main")
        git(root, "add", ".")
        git(root, "commit", "-qm", "fixture")
        git(root, "update-ref", "refs/remotes/origin/main", "HEAD")
        yield root, output
      ensure
        File.umask(old_umask)
      end
    end
  end

  def git(root, *args)
    out, status = Open3.capture2e("git", "-C", root, "-c", "user.name=fixture",
                                 "-c", "user.email=fixture@example.invalid", *args)
    assert status.success?, out
    out
  end
end
