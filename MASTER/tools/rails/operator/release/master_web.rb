# frozen_string_literal: true

# MasterWebRelease: MASTER's own web face. Loaded by release.rb, after
# Deploy::RailsRelease is defined.

module Deploy
  # MASTER's web face at its domain. The host steps are RailsRelease's; the
  # build is the verified native source tree and its supervised falcon
  # rehearsal, and health means the live page is this revision's page.
  class MasterWebRelease < RailsRelease
    HOME = "/home/master"
    BUNDLE = "/home/brgen/.bundle/gems" # brgen's installed bundle; see rc.d/master
    CONNECTED = ['name="master-runtime" content="preview"', 'name="master-runtime" content="connected"'].freeze

    # Only FleetRelease's detached transaction can activate a changed launcher.
    def stage_launcher_cutover!(owner:)
      with_delegated_host_lock do
        verify_host
        raise Failure, "MASTER cutover revision changed" unless pinned_revision == @sha
        lock_check = "test \"$(cat #{LOCK}/owner)\" = #{Shellwords.escape(owner)}"
        remote("doas -n /bin/sh -ec #{Shellwords.escape(lock_check)}")
        enabled_services
        transfer_and_stage!
      end
    end

    def verify_launcher_cutover!
      raise Failure, "MASTER cutover revision mismatch" unless remote("cat #{HOME}/app/REVISION").strip == @sha
      raise Failure, "MASTER cutover health failed" unless healthy?

      log "health0: #{@app.domain} #{health_claim}"
    end

    private

    def rails_app
      app = Inventory.new(root: @root).apps.find { |candidate| candidate.name == @name }
      raise Failure, "#{@name} is not the MASTER web release" unless app&.deploy_group == "master"
      raise Failure, "MASTER web has no database; --migrate does not apply" if @migrate

      app
    end

    def build
      @staged = MasterSource.new(root: @root).stage(@work)
      MasterSource.new(root: @root).verify(@staged, revision: @sha)
      sh!("package", "tar", "-C", @staged, "-czf", "#{@work}/release.tgz", ".", env: PACKAGE_ENV)
      log "build0: native source staged and verified, release #{File.size("#{@work}/release.tgz") / 1024} KB"
    rescue ArgumentError, IOError => e
      raise Failure, "build: #{e.message}"
    end

    def boot_check
      web = File.join(@staged, "RAILS/master")
      sh!("rehearse", RbConfig.ruby, "probe.rb", "--rehearse", env: { "BUNDLE_GEMFILE" => File.join(web, "Gemfile") }, chdir: web)
      log "boot0: staged tree passes the falcon rehearsal"
    end

    def shipped_sources = MasterSource::SCOPE

    def pending_migrations = [].tap { log "compat0: no database" }

    def transfer = copy("#{@work}/release.tgz", "#{@upload_dir}/master.tgz")

    def staged_root = "#{HOME}/release.new"
    def staged_app = "#{staged_root}/RAILS/master"
    def bundle_env = "BUNDLE_GEMFILE=#{staged_app}/Gemfile BUNDLE_PATH=#{BUNDLE} BUNDLE_FROZEN=true #{super}"

    # Read-only to the service user, as rc.d/master expects.
    def stage
      remote(<<~SH)
        doas sh -ec 'cd #{HOME}
        rm -rf release.new
        mkdir release.new
        nice -n 10 tar -xzf #{@upload_dir}/master.tgz -C release.new
        rm -f #{@upload_dir}/master.tgz
        echo #{@sha} > release.new/REVISION
        chown -R dev:_pub5ci release.new
        find release.new -type d -exec chmod 755 {} +'
      SH
    end

    def swap_script = "doas sh -ec 'cd #{HOME} && rm -rf app.prev && mv app app.prev && mv release.new app'"
    def restore_script = "doas sh -ec 'cd #{HOME} && rm -rf app.failed && mv app app.failed && mv app.prev app'"
    def health_claim = "answers /up and serves this revision's face"

    def installed_healthy?
      expected = File.read(File.join(@staged || @root, "RAILS/master/index.html"), encoding: "UTF-8").sub(*CONNECTED)
      status, body = public_get("/")
      public_get("/up").first == 200 && status == 200 && this_revisions_page?(body.to_s.dup.force_encoding("UTF-8"), expected)
    end

    # The server puts the tokens and the dot styles right after <style>, so the
    # live page is the shipped page plus one block. Same head, same tail and an
    # injection between them is this revision's page; the rehearsal has already
    # proved the exact styles. A page with no <style> must match exactly.
    def this_revisions_page?(body, expected)
      return body == expected unless (cut = expected.index("<style>"))

      head = expected[0, cut + "<style>".size]
      tail = expected[(cut + "<style>".size)..]
      body == expected || (body.start_with?("#{head}\n") && body.end_with?(tail) && body.size > expected.size)
    end
  end
end
