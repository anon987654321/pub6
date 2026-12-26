# frozen_string_literal: true

require_relative "helper"
require "erb"
require "shellwords"
require "stringio"
require_relative "../tools/rails/operator/release"

# The release's decisions, against a scripted vm23. Build and boot run for
# real only in `master deploy APP --release`; here they are stubbed so each
# test asks one question: does the release stop, wait or roll back when it must?
class TestRailsRelease < Minitest::Test
  include TestHelpers

  LOCK = /pub6-apply-busy/

  # Answers ssh by the first pattern the script matches; records every call.
  class FakeHost
    attr_reader :calls

    def initialize(answers)
      @answers = answers
      @calls = []
    end

    def call(*argv, env: {}, chdir: nil)
      @calls << argv
      # The script a pattern answers is the whole command line: single-string
      # ssh scripts pass through unchanged, and commands spread across argv
      # (the git helper) still match on their full form, not their last flag.
      script = argv.map(&:to_s).join(" ")
      _, answer = @answers.find { |pattern, _| script.match?(pattern) }
      return ["", true] if answer.nil?
      result = answer.first.is_a?(Array) ? (answer.size > 1 ? answer.shift : answer.first) : answer
      output, ok = result
      marker = script[/pub6-migrate-exit-[a-f0-9]{32}/]
      [marker ? output.gsub("MIGRATION_MARKER", marker) : output, ok]
    end

    def scripts = @calls.map(&:last)
  end

  def setup
    @root = File.realpath(Dir.mktmpdir)
    FileUtils.mkdir_p(File.join(@root, "RAILS", "city"))
    FileUtils.mkdir_p(File.join(@root, "MASTER", "data"))
    File.write(File.join(@root, "RAILS", "apps.yml"), <<~YAML)
      apps:
        city: { domain: city.no, port: 4000, deploy_script: RAILS/city/city.sh, deploy_root: RAILS/city }
        master: { domain: ai.city.no, port: 4001, deploy_script: RAILS/master/master.sh, deploy_root: RAILS/master }
    YAML
    File.write(File.join(@root, "MASTER", "data", "operator.yml"),
               "meta:\n  vps: dev@city.no\n  ssh_identity_file: ~/.ssh/none\n  hostname: city.example\n  platform: OpenBSD 7.8 amd64\n")
  end

  # An app that refuses to serve without some rows (Brgen's cities) declares
  # them in db/boot_fixtures.rb; the boot check loads them after the schema.
  def test_boot_check_loads_app_fixtures_only_when_the_app_declares_them
    Dir.mktmpdir do |work|
      calls = []
      subject = Deploy::RailsRelease.new(root: @root, app: "amber", runner: ->(*argv, **) { calls << argv; ["", true] })
      subject.instance_variable_set(:@work, work)
      subject.define_singleton_method(:app_dir) { work }
      subject.define_singleton_method(:spawn_boot_server) { |*| 0 }
      subject.define_singleton_method(:probe_boot_server) { |*| nil }
      subject.define_singleton_method(:stop_boot_server) { |*| nil }
      subject.send(:boot_check)
      assert_equal [%w[bin/rails db:schema:load]], calls
      FileUtils.mkdir_p(File.join(work, "db"))
      File.write(File.join(work, "db/boot_fixtures.rb"), "")
      calls.clear
      subject.send(:boot_check)
      assert_equal [%w[bin/rails db:schema:load], %w[bin/rails runner db/boot_fixtures.rb]], calls
    end
  end

  # Only a permanent HTTPS redirect to one of the app's own hosts counts as
  # the app answering a host deliberately.
  def test_boot_check_accepts_only_permanent_redirects_to_own_https_hosts
    subject = Deploy::RailsRelease.new(root: @root, app: "amber")
    subject.instance_variable_set(:@app, Struct.new(:domain).new("brgen.no"))
    subject.instance_variable_set(:@cutover_hosts, %w[mail.brgen.no www.brgen.no])
    hosts = %w[brgen.no www.brgen.no]
    assert subject.send(:own_redirect?, 301, "https://brgen.no/", hosts)
    assert subject.send(:own_redirect?, 308, "https://www.brgen.no/", hosts)
    refute subject.send(:own_redirect?, 302, "https://brgen.no/", hosts)
    refute subject.send(:own_redirect?, 301, "http://brgen.no/", hosts)
    refute subject.send(:own_redirect?, 301, "https://example.com/", hosts)
    refute subject.send(:own_redirect?, 301, nil, hosts)
    refute subject.send(:own_redirect?, 301, "https://bad host/", hosts)
  end

  def test_catalogue_load_has_no_build_migration_or_restart
    subject = Deploy::RailsRelease.new(root: @root, app: "amber")
    command = subject.send(:affiliate_load_command, "/tmp/pub6-affiliate-test")
    invocation = Shellwords.split(command.lines.find { |line| line.start_with?("doas ") })
    assert_equal %w[doas -n su -m amber -c], invocation.take(6)
    assert_equal %w[< /tmp/pub6-affiliate-test/snapshot.json], invocation.drop(7)
    load = Shellwords.split(invocation.fetch(6))
    assert_includes load, "AFFILIATE_SNAPSHOT=-"
    assert_equal %w[exec nice -n 10 /usr/local/bin/bundle exec bin/rails affiliate:catalog:load], load.last(8)
    refute_match(/bundle install|db:migrate|assets:precompile|rcctl restart/, invocation.fetch(6))
  end

  def teardown = FileUtils.rm_r(@root)

  def quiet = ["0.20 0.30 0.40\ntotal: 100 1K-blocks allocated, 50 used, 50 available\n", true]
  def busy = ["1.90 1.20 0.90\ntotal: 100 1K-blocks allocated, 50 used, 50 available\n", true]

  def host(overrides = {})
    FakeHost.new({
      LOCK => ["", true],
      /hostname; uname/ => ["city.example\nOpenBSD 7.8 amd64\n", true],
      /vm\.loadavg/ => quiet,
      /command -v falcon/ => ["/home/city/.bundle/gems/ruby/3.4/bin/falcon\n", true],
      /db\/migrate/ => ["", true],
      /REVISION/ => ["", true],
      /rcctl ls on/ => ["city\ncity_jobs\nsshd\n", true]
    }.merge(overrides))
  end

  def release(fake, health: [true], app: "city", migrate: false, pending: [])
    out = StringIO.new
    clock = Time.utc(2026, 12, 8, 17)
    subject = Deploy::RailsRelease.new(root: @root, app:, io: out, runner: fake, sleeper: ->(_) { clock += 30 }, clock: -> { clock },
                                       migrate:)
    work = File.join(@root, "work")
    FileUtils.mkdir_p(File.join(work, "export", "RAILS", "city", "db", "migrate"))
    pending.each { |name| File.write(File.join(work, "export", "RAILS", "city", "db", "migrate", name), "") }
    subject.define_singleton_method(:pinned_revision) { "a" * 40 }
    subject.define_singleton_method(:build) { @work = work }
    subject.define_singleton_method(:boot_check) { nil }
    subject.define_singleton_method(:healthy?) { health.shift }
    [subject.run, out.string]
  rescue Deploy::RailsRelease::Failure => e
    [e, out.string]
  end

  def test_release_refuses_wrong_hostname_architecture_or_os_version_before_build
    observations = [
      ["other.example", "OpenBSD 7.8 amd64"],
      ["city.example", "OpenBSD 7.8 arm64"],
      ["city.example", "OpenBSD 7.7 amd64"]
    ]
    observations.each do |hostname, platform|
      fake = host(/hostname; uname/ => ["#{hostname}\n#{platform}\n", true])
      subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new)
      subject.define_singleton_method(:pinned_revision) { "a" * 40 }
      subject.define_singleton_method(:build) { raise "rejected host reached build" }

      error = assert_raises(Deploy::RailsRelease::Failure) { subject.run }
      assert_includes error.message, "host identity"
      assert_includes error.message, [hostname, platform].inspect
      assert_equal ["hostname; uname -srm"], fake.scripts
    end
  end

  def test_unpinned_release_refuses_head_divergence_before_host_admission
    fake = host(/rev-parse --verify HEAD/ => ["a" * 40, true],
                /rev-parse --verify origin\/main/ => ["b" * 40, true])
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new)
    subject.define_singleton_method(:build) { raise "divergent revision reached build" }

    error = assert_raises(Deploy::RailsRelease::Failure) { subject.run }
    assert_includes error.message, "is not origin/main"
    assert_equal [
      %w[fetch --quiet origin main],
      %w[rev-parse --verify HEAD],
      %w[rev-parse --verify origin/main]
    ], fake.calls.map { |argv| argv.drop(4) }
  end

  def test_release_refuses_a_changed_ssh_host_key_before_build
    fake = host(/hostname; uname/ => ["Host key verification failed.\n", false])
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new)
    subject.define_singleton_method(:pinned_revision) { "a" * 40 }
    subject.define_singleton_method(:build) { raise "untrusted SSH host reached build" }

    error = assert_raises(Deploy::RailsRelease::Failure) { subject.run }
    assert_includes error.message, "Host key verification failed."
    assert_equal ["hostname; uname -srm"], fake.scripts
    assert_equal "ssh", fake.calls.first.first
    assert_includes fake.calls.first, "StrictHostKeyChecking=yes"
  end

  def test_unattended_retry_does_not_restart_an_already_healthy_revision
    # The default /REVISION/ answer ("") must be replaced, not shadowed:
    # FakeHost answers by the first matching pattern, so a narrower /cat/
    # override appended after it would never be read and the retry would
    # fall through into a full release instead of the no-restart short path.
    fake = host(/REVISION/ => ["#{"a" * 40}\n", true])
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new, reuse: true)
    subject.define_singleton_method(:pinned_revision) { "a" * 40 }
    subject.define_singleton_method(:installed_healthy?) { true }
    # A block given to define_singleton_method runs with the release object
    # as self, so flunk is not reachable from inside it; record the call and
    # hold the failure here in the test, where it belongs.
    built = false
    subject.define_singleton_method(:build) { built = true }

    assert_equal "a" * 40, subject.run
    refute built, "already healthy revision must not build"
    refute fake.scripts.any? { |script| script.include?("rcctl restart") || script.include?("tar -xzf") }
    assert_includes fake.scripts.last, "rmdir"
  end

  def test_uploads_have_unique_private_directories_and_bounded_cleanup
    fake = host
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new)
    subject.instance_variable_set(:@meta, { "vps" => "dev@city.no", "ssh_identity_file" => "~/.ssh/none" })
    subject.define_singleton_method(:transfer) {}
    subject.define_singleton_method(:stage) {}
    subject.define_singleton_method(:runnable!) {}
    2.times { subject.send(:transfer_and_stage!) }
    paths = fake.scripts.filter_map { |line| line[/mkdir -m 700 (\/tmp\/pub6-upload\.[0-9a-f]{32})/, 1] }
    assert_equal 2, paths.uniq.size
    paths.each do |path|
      assert_includes fake.scripts, "rm -f #{path}/master.tgz #{path}/app.tgz; rmdir #{path}"
    end
  end

  def test_pinned_child_releases_its_verified_commit_after_main_advances
    old = "a" * 40
    ahead = host(/branch --show-current/ => ["main", true], /rev-parse --verify HEAD/ => [old, true],
                 /rev-parse --verify origin\/main/ => ["b" * 40, true], /status --porcelain/ => ["", true])
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: ahead, io: StringIO.new, revision: old)
    assert_equal old, subject.send(:pinned_revision)

    diverged = host(/branch --show-current/ => ["main", true], /rev-parse --verify HEAD/ => [old, true],
                    /rev-parse --verify origin\/main/ => ["b" * 40, true], /status --porcelain/ => ["", true],
                    /merge-base/ => ["", false])
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: diverged, io: StringIO.new, revision: old)
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:pinned_revision) }
  end

  def test_pinned_fleet_child_refuses_a_different_revision_before_transfer
    fake = host
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new, revision: "b" * 40)
    subject.define_singleton_method(:pinned_revision) { "a" * 40 }

    error = assert_raises(Deploy::RailsRelease::Failure) { subject.run }
    assert_includes error.message, "fleet revision changed"
    assert_empty fake.calls
  end

  def test_release_ssh_disables_multiplexing_and_bounds_dead_connections
    options = Deploy::RailsRelease::SSH
    %w[BatchMode=yes StrictHostKeyChecking=yes ControlMaster=no ControlPath=none
       ServerAliveInterval=10 ServerAliveCountMax=3].each do |option|
      assert_includes options, option
    end
  end

  def mirror_transaction_fixture(target: "openbsd", path: "/usr/local/bin/config-drift-check")
    subject = Deploy::FleetRelease.new(root: @root, target:, state_dir: @root, runner: host, io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    subject.instance_variable_set(:@lock_owner, "fixture-owner")
    scripts = []
    stage = "/var/tmp/pub6-mirror.fixture"
    subject.define_singleton_method(:root_script) do |script|
      scripts << script
      stage if script.include?("mktemp -d")
    end
    subject.define_singleton_method(:await_mirror_state!) { |*, **| nil }
    subject.define_singleton_method(:verify_host) {}
    subject.define_singleton_method(:assert_revision!) {}
    if target == "dns"
      subject.define_singleton_method(:pinned_mirror_bytes) { |_| "" }
      subject.define_singleton_method(:verify_dns_update!) { |_| nil }
    end
    before = Digest::SHA256.hexdigest("old")
    after = Digest::SHA256.hexdigest("new")
    expected = { path => after }
    subject.define_singleton_method(:mirror_hashes) { |_| expected }
    subject.send(:apply_mirror_files!, { path => { bytes: "new", hash: after, mode: "755" } }, { path => before }, expected)

    assert subject.instance_variable_get(:@lock_handed_off)
    [scripts, path, before, after]
  end

  def test_mirror_transaction_records_preimages_and_refuses_foreign_rollback
    scripts, path, before, after = mirror_transaction_fixture
    manifest = scripts.find { |script| script.include?("/manifest.json") }
    worker = scripts.find { |script| script.include?("/worker;") }
    assert_includes manifest, before
    assert_includes manifest, after
    assert_includes manifest, path
    assert_includes worker, "foreign"
    assert_includes worker, "rollback-incomplete"
    assert_includes worker, "/running"
    assert_includes worker, before
    assert_includes worker, after
  end

  # Exercise the actual generated shell transaction in an isolated directory.
  # BSD stat metadata and time are simulated; file replacement, checksums,
  # arbitration, traps and restoration are real. This is not OpenBSD acceptance.
  def execute_mirror_fixture(decision)
    scripts, path, = mirror_transaction_fixture
    run_mirror_fixture(scripts, path, decision)
  end

  def run_mirror_fixture(scripts, path, decision)
    # The generating command is "umask 077; printf '%s' WORKER > stage/worker;
    # ...", so the escaped worker bytes are the fifth word, not the third.
    worker = Shellwords.split(scripts.find { |script| script.include?("/worker;") }).fetch(4)
    stage = File.join(@root, "pub6-mirror.fixture")
    lock = File.join(@root, "apply.lock")
    installed = File.join(@root, "installed")
    write_mirror_fixture(stage, lock, installed)
    shims = mirror_fixture_shims(decision, stage: stage, installed: installed)
    if block_given?
      yield(stage, installed)
      worker = worker.sub(/^PATH=/, "PATH=#{stage}:")
    end
    worker = worker.gsub("/var/tmp/pub6-mirror.fixture", stage)
                   .gsub("/var/tmp/pub6-mirror.", "#{@root}/pub6-mirror.")
                   .gsub(Deploy::RailsRelease::LOCK, lock)
                   .gsub(path, installed)
    # All original absolute production paths must be gone before execution.
    refute_includes worker, path
    refute_includes worker, Deploy::RailsRelease::LOCK
    refute_includes worker, "/var/tmp/pub6-mirror.fixture"
    # The parent chain in the generated preflight is for the original path.
    # Replace only its read-only directory checks with the test directory.
    worker = worker.gsub(/^safe_dir '[^']+'$/, "safe_dir '#{@root}'")
    output, status = Open3.capture2e("/bin/sh", "-e", "-c", shims + worker)
    [File.read(installed), stage, lock, status, output]
  end

  def execute_dns_mirror_fixture(reject_candidate:)
    scripts, path, = mirror_transaction_fixture(target: "dns", path: "/var/nsd/zones/master/amber.nu.zone")

    run_mirror_fixture(scripts, path, :commit) do |stage, installed|
      File.write("#{installed}.signed", "old")
      File.write("#{stage}/dns-signer", <<~RUBY)
        source = File.binread(#{installed.inspect})
        File.binwrite(#{(installed + ".signed").inspect}, source)
        puts "sign " + source
      RUBY
      File.write("#{stage}/nsd-checkzone", <<~SH, perm: 0o700)
        #!/bin/sh
        printf 'validate %s\\n' "${2##*/}"
        test "#{reject_candidate}" != true || test "${2##*/}" != 0.new || exit 7
      SH
      File.write("#{stage}/ldns-verify-zone", "#!/bin/sh\ntest -s \"$1\"\n", perm: 0o700)
      File.write("#{stage}/nsd-control", <<~SH, perm: 0o700)
        #!/bin/sh
        signed=$(cat '#{installed}.signed')
        printf 'nsd %s %s\\n' "$1" "$signed"
        test "$1" != reload || test "$signed" != new || exit 8
      SH
    end
  end

  def test_dns_candidate_rejected_by_validator_never_reaches_install_or_reload
    bytes, stage, lock, status, output = execute_dns_mirror_fixture(reject_candidate: true)
    assert_equal 7, status.exitstatus, output
    assert_equal "old", bytes
    assert_equal "old", File.read("#{@root}/installed.signed")
    assert_equal ["validate 0.old", "validate 0.new", "released"], output.lines.map(&:strip)
    assert File.file?("#{stage}/rolled-back")
    refute File.exist?("#{stage}/0.intent")
    refute File.exist?(lock)
  end

  def test_dns_reload_failure_restores_source_and_reloads_the_resigned_preimage
    bytes, stage, lock, status, output = execute_dns_mirror_fixture(reject_candidate: false)
    assert_equal 8, status.exitstatus, output
    assert_equal "old", bytes
    assert_equal "old", File.read("#{@root}/installed.signed")
    assert_equal ["validate 0.old", "validate 0.new", "nsd status old", "sign new",
                  "nsd reload new", "sign old", "nsd reload old", "nsd notify old", "released"],
                 output.lines.map(&:strip)
    assert File.file?("#{stage}/rolled-back")
    refute File.exist?("#{stage}/ready")
    refute File.exist?(lock)
  end

  def write_mirror_fixture(stage, lock, installed)
    [stage, lock].each { |directory| Dir.mkdir(directory, 0o700) }
    File.write(installed, "old")
    File.write(File.join(lock, "owner"), "fixture-owner", perm: 0o600)
    File.write(File.join(stage, "manifest.json"), JSON.generate(owner: "fixture-owner"), perm: 0o600)
    File.write(File.join(stage, "0.new"), "new")
    File.write(File.join(stage, "commit"), "commit")
    File.write(File.join(stage, "abort"), "abort")
  end

  def mirror_fixture_shims(decision, stage:, installed:)
    # Never test or change a production directory. Retain the actual generated
    # safe_dir call but give it fixture metadata independent of the test UID.
    <<~SH
      ruby() { #{Shellwords.escape(RbConfig.ruby)} "$@"; }
      stat() {
        case "$2" in
          %u) echo 0 ;;
          %l) echo 1 ;;
          %Lp) echo 755 ;;
          *) return 1 ;;
        esac
      }
      sha256() { #{Shellwords.escape(RbConfig.ruby)} -rdigest -e 'puts Digest::SHA256.file(ARGV.fetch(0)).hexdigest' "$2"; }
      sleep() {
        #{case decision
          when :commit then "ln #{stage}/commit #{stage}/decision"
          when :foreign then "printf foreign > #{installed}; ln #{stage}/abort #{stage}/decision"
          else ":"
          end}
      }
    SH
  end

  def test_terminal_lock_recovery_requires_matching_owner_and_finished_transaction
    lock = File.join(@root, "apply.lock")
    stage = File.join(@root, "pub6-mirror.fixture")
    [lock, stage].each { |path| Dir.mkdir(path, 0o700) }
    File.write(File.join(lock, "owner"), "fixture-owner", perm: 0o600)
    File.write(File.join(lock, "terminal"), stage, perm: 0o600)
    manifest = File.join(stage, "manifest.json")
    File.write(manifest, JSON.generate(owner: "foreign"), perm: 0o600)
    recover = -> { Open3.capture2e(RbConfig.ruby, "-e", Deploy::RailsRelease::TERMINAL_LOCK_REAPER, lock, "#{@root}/pub6-mirror.").first.strip }
    assert_equal "retained", recover.call
    File.write(manifest, JSON.generate(owner: "fixture-owner"))
    assert_equal "retained", recover.call
    File.write(File.join(stage, "rolled-back"), "", perm: 0o600)
    File.write(File.join(stage, "rollback-incomplete"), "", perm: 0o600)
    assert_equal "retained", recover.call
    File.unlink(File.join(stage, "rollback-incomplete"))
    assert_equal "released", recover.call
    refute File.exist?(lock)
    assert File.file?(File.join(stage, "released"))
    Dir.mkdir(lock, 0o700)
    File.write(File.join(lock, "owner"), "new-owner", perm: 0o600)
    assert_equal "retained", recover.call
    assert_equal "new-owner", File.read(File.join(lock, "owner"))
  end

  def test_terminal_acme_recovery_requires_abandonment_and_matching_exit
    lock = File.join(@root, "apply.lock")
    nonce = "a" * 32
    stage = File.join(@root, "pub6-acme.#{nonce}")
    [lock, stage].each { |path| Dir.mkdir(path, 0o700) }
    File.write(File.join(lock, "owner"), "fixture-owner", perm: 0o600)
    File.write(File.join(stage, "owner"), "fixture-owner", perm: 0o600)
    status = File.join(stage, "status")
    File.write(status, "pub6-acme-exit-#{nonce} 0\n", perm: 0o600)
    recover = -> { Open3.capture2e(RbConfig.ruby, "-e", Deploy::RailsRelease::TERMINAL_LOCK_REAPER, lock, "#{@root}/pub6-mirror.", "", "#{@root}/pub6-acme.").first.strip }
    assert_equal "retained", recover.call
    File.write(File.join(lock, "terminal"), stage, perm: 0o600)
    File.write(status, "pub6-acme-exit-#{nonce} 143\n")
    assert_equal "retained", recover.call
    File.write(status, "pub6-acme-exit-#{nonce} 2\n")
    File.write(File.join(stage, "owner"), "foreign")
    assert_equal "retained", recover.call
    File.write(File.join(stage, "owner"), "fixture-owner")
    assert_equal "released", recover.call
    refute File.exist?(lock)
    assert File.file?(File.join(stage, "released"))
  end

  def test_generated_mirror_worker_commits_only_on_acknowledgement
    bytes, stage, lock, status, output = execute_mirror_fixture(:commit)
    assert status.success?, output
    assert_equal "new", bytes
    assert File.file?(File.join(stage, "complete"))
    assert File.file?(File.join(stage, "released"))
    refute File.exist?(lock)
  end

  def test_generated_mirror_worker_restores_on_missing_acknowledgement
    bytes, stage, lock, status, = execute_mirror_fixture(:timeout)
    refute status.success?
    assert_equal "old", bytes
    assert File.file?(File.join(stage, "rolled-back"))
    assert File.file?(File.join(stage, "released"))
    refute File.exist?(lock)
  end

  def test_generated_mirror_worker_keeps_foreign_bytes_and_recovery_lock
    bytes, stage, lock, status, = execute_mirror_fixture(:foreign)
    refute status.success?
    assert_equal "foreign", bytes
    assert File.file?(File.join(stage, "rollback-incomplete"))
    refute File.file?(File.join(stage, "released"))
    assert File.directory?(lock)
  end

  # relayd answered rcctl check on 2026-12-17 and died a second later, so every
  # site was down while the release went on.
  def test_relayd_restarts_through_the_script_that_looks_again
    subject = Deploy::FleetRelease.allocate
    activation, restore = subject.send(:mirror_activation_steps, "/var/tmp/stage", {}, %w[httpd relayd], [])

    [activation, restore].each do |script|
      assert_includes script, "/usr/local/libexec/relayd-kick.ksh"
      assert_includes script, "/usr/sbin/rcctl restart httpd"
      refute_includes script, "rcctl restart relayd"
    end
    assert_includes restore, "relayd-kick.ksh && /usr/sbin/rcctl check relayd || failed=1"
  end

  def test_relayd_requires_known_keypair_syntax_and_certificate_files
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    checks = subject.send(:relayd_certificate_checks, "  tls keypair \"amber.nu\"\n")
    assert_includes checks, "test -s '/etc/ssl/amber.nu.crt'"
    assert_includes checks, "test -s '/etc/ssl/private/amber.nu.key'"
    assert checks.any? { |check| check.include?("-checkend 86400") }
    assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:relayd_certificate_checks, "  tls keypair \"../foreign\"\n")
    end
  end

  def test_rejected_mirror_requests_abort_before_confirmation_timeout
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: out)
    subject.instance_variable_set(:@lock_owner, "fixture-owner")
    calls = []
    stage = "/var/tmp/pub6-mirror.fixture"
    subject.define_singleton_method(:root_script) { |script| calls << script; "" }
    subject.define_singleton_method(:await_mirror_state!) { |_, state| calls << state }
    subject.define_singleton_method(:verify_host) {}
    subject.define_singleton_method(:mirror_hashes) { |_| {} }
    error = assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:run_mirror_transaction!, stage, "worker", {}, { "/etc/example" => "hash" }, [], nil, [], [], boot_enabled: nil)
    end
    assert_includes error.message, "postcondition failed"
    assert calls.any? { |line| line.include?("ln #{stage}/abort #{stage}/decision") && line.include?("fixture-owner") }
    assert_equal "rolled-back", calls.last
    assert subject.instance_variable_get(:@lock_handoff_complete)
    assert_includes out.string, "rollback confirmed"
  end

  # An advance of main while the mirror transaction waits no longer aborts it:
  # the commit being installed is pushed and verified. A history that left main
  # still rolls the transaction back, and an unconfirmed rollback refuses a retry.
  def test_revision_advance_during_mirror_commits_the_verified_commit
    subject, fake, stage = mirror_retry_fixture(confirmed: true)
    calls = []
    stub_mirror_retry_observability(subject, calls: calls, confirmed: true)
    subject.send(:run_mirror_transaction!, stage, "worker", {}, {}, [], nil, [], [], boot_enabled: nil)
    assert calls.any? { |line| line.include?("ln #{stage}/commit #{stage}/decision") }
    refute calls.any? { |line| line.include?("ln #{stage}/abort #{stage}/decision") }
    assert fake.calls.any? { |argv| argv.include?("--is-ancestor") }
    refute subject.instance_variable_get(:@mirror_revision_check)
  end

  def test_diverged_revision_during_mirror_rolls_back_and_refuses_retry_when_unconfirmed
    [true, false].each do |confirmed|
      subject, _fake, stage = mirror_retry_fixture(confirmed: confirmed, diverged: true)
      calls = []
      stub_mirror_retry_observability(subject, calls: calls, confirmed: confirmed)
      error = assert_raises(Deploy::RailsRelease::Failure) do
        subject.send(:run_mirror_transaction!, stage, "worker", {}, {}, [], nil, [], [], boot_enabled: nil)
      end
      refute_kind_of Deploy::RailsRelease::RevisionAdvanced, error
      assert calls.any? { |line| line.include?("ln #{stage}/abort #{stage}/decision") }
      refute calls.any? { |line| line.include?("ln #{stage}/commit #{stage}/decision") }
      refute subject.instance_variable_get(:@mirror_revision_check)
    end
  end

  def stub_mirror_retry_observability(subject, calls:, confirmed:)
    subject.define_singleton_method(:root_script) { |script| calls << script; "" }
    subject.define_singleton_method(:await_mirror_state!) do |_, state|
      calls << state
      raise Deploy::RailsRelease::Failure, "rollback unconfirmed" if state == "rolled-back" && !confirmed
    end
    subject.define_singleton_method(:verify_host) {}
    subject.define_singleton_method(:mirror_hashes) { |_| {} }
  end

  def mirror_retry_fixture(confirmed:, diverged: false)
    out = StringIO.new
    old = "a" * 40
    newer = "b" * 40
    overrides = { /branch --show-current/ => ["main", true], /rev-parse --verify HEAD/ => [old, true],
                  /rev-parse --verify origin\/main/ => [newer, true] }
    overrides[/merge-base/] = ["", false] if diverged
    fake = host(overrides)
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: fake, io: out)
    subject.instance_variable_set(:@sha, old)
    subject.instance_variable_set(:@lock_owner, "fixture-owner")
    [subject, fake, "/var/tmp/pub6-mirror.fixture"]
  end

  def test_uncertain_commit_does_not_issue_abort
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    calls = []
    stage = "/var/tmp/pub6-mirror.fixture"
    subject.define_singleton_method(:root_script) do |script|
      calls << script
      raise Deploy::RailsRelease::TransportUnconfirmed, "lost acknowledgement" if script.include?("ln #{stage}/commit")
      ""
    end
    subject.define_singleton_method(:await_mirror_state!) { |*, **| nil }
    subject.define_singleton_method(:verify_host) {}
    subject.define_singleton_method(:mirror_hashes) { |_| {} }
    subject.define_singleton_method(:assert_revision!) {}
    assert_raises(Deploy::RailsRelease::TransportUnconfirmed) do
      subject.send(:run_mirror_transaction!, stage, "worker", {}, {}, [], nil, [], [], boot_enabled: nil)
    end
    refute calls.any? { |line| line.include?("ln #{stage}/abort #{stage}/decision") }
    assert subject.instance_variable_get(:@lock_handed_off)
  end

  def test_mirror_worker_requires_release_evidence_after_acknowledgement
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    states = ["pending", "ready", "complete"]
    subject.define_singleton_method(:root_script) { |_| states.shift }
    subject.instance_variable_set(:@sleep, ->(_) {})
    subject.send(:await_mirror_state!, "/var/tmp/pub6-mirror.fixture", "ready")
    subject.send(:await_mirror_state!, "/var/tmp/pub6-mirror.fixture", "complete")
    assert_empty states
  end

  def test_mirror_worker_failure_is_not_a_successful_release
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: out)
    subject.define_singleton_method(:root_script) do |script|
      script.include?("cat '/var/tmp/pub6-mirror.fixture/worker.log'") ?
        "mirror0: unsafe directory: /var/nsd/zones/master\nuid=99 gid=99 mode=775 links=2\n" : "rollback-incomplete"
    end
    error = assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:await_mirror_state!, "/var/tmp/pub6-mirror.fixture", "complete")
    end
    assert_includes error.message, "rollback-incomplete"
    assert_includes out.string, "worker0: mirror0: unsafe directory: /var/nsd/zones/master"
    assert_includes out.string, "worker0: uid=99 gid=99 mode=775 links=2"
  end

  def test_authenticated_mirror_inventory_distinguishes_absence_and_unsafe_types
    subject = Deploy::FleetRelease.new(root: @root, target: "readiness", state_dir: @root, runner: host, io: StringIO.new)
    paths = %w[/etc/pf.conf /etc/doas.conf /etc/daily.local /etc/weekly.local]
    hash = "a" * 64
    subject.define_singleton_method(:root_script) do |script|
      raise "not a read-only inventory" unless script.include?("sha256 -q") && !script.match?(/\bdoas -n\b/)

      "#{paths[0]} #{hash}\n#{paths[1]} missing\n#{paths[2]} symlink\n#{paths[3]} nonregular\n"
    end
    assert_equal paths.zip([hash, "missing", "symlink", "nonregular"]).to_h, subject.send(:mirror_hashes, paths)
    entry = { hash: "b" * 64 }
    assert_includes subject.send(:mirror_blocker, paths[0], entry, hash), "separate configuration admission required"
    assert_includes subject.send(:mirror_blocker, paths[1], entry, "missing"), "missing installed file"
    assert_includes subject.send(:mirror_blocker, paths[2], entry, "symlink"), "unsafe installed file"
    subject.define_singleton_method(:root_script) { |_| "#{paths[0]} #{hash}\n" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:mirror_hashes, paths) }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:mirror_hashes, ["/etc/../etc/pf.conf"]) }
  end

  def test_migration_preimages_bind_reviewed_source_and_destination_only
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:mirror_preimage) { |*, **| nil }
    transitions = Deploy::FleetRelease::MIGRATION_PREIMAGES
    assert_equal 3, transitions.size
    transitions.each do |source, (before, after)|
      assert subject.send(:known_mirror_preimage?, source, before, desired: after)
      refute subject.send(:known_mirror_preimage?, source, before)
      refute subject.send(:known_mirror_preimage?, source, before, desired: "a" * 64)
      refute subject.send(:known_mirror_preimage?, source, "b" * 64, desired: after)
      refute subject.send(:known_mirror_preimage?, source, "missing", desired: after)
      refute subject.send(:known_mirror_preimage?, "OPENBSD/mirror/etc/pf.conf", before, desired: after)
      assert subject.send(:mirror_apply_path?, source.delete_prefix("OPENBSD/mirror"))
    end
  end

  def test_rails_task_migration_matches_current_mirror_bytes
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:mirror_preimage) { |*, **| nil }
    path = "/usr/local/libexec/rails-task.ksh"
    source = "OPENBSD/mirror#{path}"
    before, after = Deploy::FleetRelease::MIGRATION_PREIMAGES.fetch(source)
    bytes = File.binread(File.expand_path("../../#{source}", __dir__))
    assert_equal after, Digest::SHA256.hexdigest(bytes)
    entry = { source:, bytes:, hash: after }
    assert subject.send(:mirror_transition_admitted?, path, entry, before, readiness: true)
    assert subject.send(:mirror_transition_admitted?, path, entry, before)
    refute subject.send(:mirror_transition_admitted?, path, entry, "a" * 64)
    refute subject.send(:mirror_transition_admitted?, path, entry.merge(hash: "15f42a59e22f86c85c0c1bbb5eac78969afa60f109d44ed8098383eceb1eca3e"), before)
  end

  def test_preimage_search_is_not_limited_to_twenty_recent_changes
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    old = "previous installed bytes"
    revisions = 25.times.map { |i| format("%040x", i + 1) }
    seen = []
    subject.define_singleton_method(:git) do |*args|
      seen << args
      if args.first == "log"
        revisions.join("\n") + "\n"
      else
        "100644 blob #{args[1]}\tOPENBSD/mirror/usr/local/bin/example\n"
      end
    end
    subject.define_singleton_method(:mirror_blob) { |oid| oid == revisions.last ? old : oid }
    assert_equal old, subject.send(:mirror_preimage, "OPENBSD/mirror/usr/local/bin/example", Digest::SHA256.hexdigest(old))
    refute_includes seen.first, "-n"
  end

  def test_security_migration_is_exact_and_cannot_be_generalized
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:known_mirror_preimage?) { |*, **| true }
    Deploy::FleetRelease::SECURITY_PREIMAGES.each do |path, (before, after)|
      bytes = File.binread(File.expand_path("../../OPENBSD/mirror#{path}", __dir__))
      entry = { source: "OPENBSD/mirror#{path}", bytes: bytes, hash: after }
      assert_equal after, Digest::SHA256.hexdigest(bytes)
      assert subject.send(:mirror_transition_admitted?, path, entry, before)
      assert subject.send(:mirror_transition_admitted?, path, entry, before, readiness: true)
      refute subject.send(:mirror_transition_admitted?, path, entry, "a" * 64)
      refute subject.send(:mirror_transition_admitted?, path, entry.merge(hash: "b" * 64), before)
      refute subject.send(:mirror_transition_admitted?, path, entry.merge(bytes: "foreign"), before)
      refute subject.send(:mirror_transition_admitted?, path, entry.merge(source: "foreign"), before)
    end
  end

  def test_reviewed_script_migration_requires_exact_bytes_and_keeps_master_separate
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    transitions = Deploy::FleetRelease::SCRIPT_PREIMAGES
    assert_equal 8, transitions.size
    transitions.each do |path, (before, after)|
      bytes = File.binread(File.expand_path("../../OPENBSD/mirror#{path}", __dir__))
      entry = { source: "OPENBSD/mirror#{path}", bytes: bytes, hash: after }
      assert_equal after, Digest::SHA256.hexdigest(bytes)
      assert subject.send(:mirror_transition_admitted?, path, entry, before)
      assert subject.send(:mirror_transition_admitted?, path, entry, before, readiness: true)
      refute subject.send(:mirror_transition_admitted?, path, entry, "a" * 64)
      refute subject.send(:mirror_transition_admitted?, path, entry.merge(bytes: "unknown"), before)
      refute subject.send(:mirror_apply_path?, path)
      assert_includes bytes, "PUB6_ROOT=/home/dev/pub6" if path.start_with?("/etc/rc.d/")
    end
    %w[/etc/rc.d/master /etc/rc.conf.local /etc/rc.d/irc_gateway].each do |path|
      refute transitions.key?(path)
      refute subject.send(:mirror_apply_path?, path)
    end
  end

  def test_marker_migration_accepts_only_the_reviewed_intermediate_launchers
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    Deploy::FleetRelease::SCRIPT_INTERMEDIATE_PREIMAGES.each do |path, before|
      bytes = File.binread(File.expand_path("../../OPENBSD/mirror#{path}", __dir__))
      entry = { source: "OPENBSD/mirror#{path}", bytes: bytes, hash: Digest::SHA256.hexdigest(bytes) }
      assert subject.send(:mirror_transition_admitted?, path, entry, before)
      refute subject.send(:mirror_transition_admitted?, path, entry.merge(bytes: bytes + "\n"), before)
      assert_includes bytes, "/var/run/pub6-deploying-"
      refute_includes bytes, "/home/dev/pub5/.deploying"
    end
  end

  def test_boot_policy_preserves_flags_and_only_retires_named_packages
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    desired = "pf=YES\nhttpd_flags=\npkg_scripts=master brgen amber bsdports brgen_jobs\n"
    old = desired.sub("brgen_jobs", "mrdamascy brgen_jobs")
    assert_equal ["mrdamascy"], subject.send(:boot_policy, old, desired)
    assert_empty subject.send(:boot_policy, desired, desired)
    assert_empty subject.send(:boot_policy, desired + "mrdamascy_flags=NO\n", desired)
    assert_empty subject.send(:boot_policy, desired + "master_next_flags=NO\n", desired)
    [old.sub("pf=YES", "pf=NO"), old + "sshd_flags=NO\n", old.sub("amber ", ""), old.sub("mrdamascy", "other"),
     old + "pf=YES\n", old + "mrdamascy_flags=NO\n", desired + "mrdamascy_flags=\n",
     desired + "master_next_flags=YES\n", desired + "other_flags=NO\n"].each do |foreign|
      assert_raises(Deploy::RailsRelease::Failure) { subject.send(:boot_policy, foreign, desired) }
    end
  end

  def test_startup_review_binds_exact_bytes_and_is_manual_only
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    path = Deploy::FleetRelease::MASTER_LAUNCHER
    before, after = Digest::SHA256.hexdigest("old"), Digest::SHA256.hexdigest("new")
    entry = { source: "OPENBSD/mirror#{path}", bytes: "new", hash: after }
    refute subject.send(:startup_approved?, path, entry, before)
    subject.instance_variable_set(:@startup_review, { path => [before, after] })
    assert subject.send(:startup_approved?, path, entry, before)
    refute subject.send(:startup_approved?, path, entry, "a" * 64)
    refute subject.send(:startup_approved?, path, entry.merge(bytes: "foreign"), before)
    subject.instance_variable_set(:@name, "openbsd")
    refute subject.send(:startup_approved?, path, entry, before)
  end

  def test_reviewed_dns_approvals_do_not_read_the_terminal
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: out)
    approved = Deploy::FleetRelease::APPROVED_RETIREMENT
    File.stub(:open, ->(*) { flunk "reviewed approval opened terminal" }) do
      assert subject.send(:confirm_retirement!, approved.reverse)
      assert subject.send(:confirm_first_transfer!, "amber.nu", "fixture")
      assert subject.send(:confirm_first_transfer!, "bsdports.net", "fixture")
      assert subject.send(:confirm_unsigned_delegation!, "bsdports.net")
    end
    assert_includes out.string, "approved DNS retirement"
    assert_includes out.string, "approved first-transfer review"
    assert_includes out.string, "approved unsigned delegation review"
  end

  def test_scheduled_admission_neither_reuses_approval_nor_opens_terminal
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    previous = ENV["MASTER_DEPLOY_SCHEDULED"]
    ENV.delete("MASTER_DEPLOY_SCHEDULED")
    assert subject.send(:confirm_unsigned_delegation!, "bsdports.net")
    ENV["MASTER_DEPLOY_SCHEDULED"] = "1"
    File.stub(:open, ->(*) { flunk "scheduled admission opened terminal" }) do
      refute subject.send(:confirm_unsigned_delegation!, "bsdports.net")
      refute subject.send(:confirm_first_transfer!, "amber.nu", "fixture")
      assert_raises(Deploy::RailsRelease::Failure) { subject.send(:confirm_retirement!, Deploy::FleetRelease::APPROVED_RETIREMENT) }
      assert_raises(Deploy::RailsRelease::Failure) { subject.send(:review_startup_changes!) }
    end
  ensure
    ENV["MASTER_DEPLOY_SCHEDULED"] = previous
  end

  def test_unreviewed_dns_changes_still_require_confirmation
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    approved = Deploy::FleetRelease::APPROVED_RETIREMENT
    File.stub(:open, ->(*) { raise Errno::ENXIO }) do
      assert_raises(Deploy::RailsRelease::Failure) { subject.send(:confirm_retirement!, approved + ["unknown.no"]) }
      refute subject.send(:confirm_first_transfer!, "unknown.no", "fixture")
      refute subject.send(:confirm_unsigned_delegation!, "unknown.net")
    end
  end

  def test_master_launcher_worker_uses_old_stop_new_start_and_reversible_directories
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    before, after = "b" * 64, "c" * 64
    preflight, activate, restore, start, stop = subject.send(:master_launcher_steps, "/var/tmp/pub6-mirror.fixture", before, after)
    assert_includes preflight, "master.old-id"
    assert_includes preflight, "echo absent"
    assert_operator activate.index("rcctl stop master"), :<, activate.index("mv '/home/master/release.new'")
    assert_operator start.index(after), :<, start.index("rcctl start master")
    assert_includes stop, after
    assert_includes stop, "rcctl stop master"
    assert_includes restore, before
    assert_includes restore, "master.new-id"
    assert_operator restore.index(before), :<, restore.index("rcctl start master")
  end

  def test_mirror_apply_boundary_excludes_network_privilege_and_dns
    subject = Deploy::FleetRelease.new(root: @root, target: "openbsd", state_dir: @root, runner: host, io: StringIO.new)
    assert subject.send(:mirror_apply_path?, "/usr/local/bin/config-drift-check")
    assert subject.send(:mirror_apply_path?, "/usr/local/man/man8/vps-deploy.8")
    assert subject.send(:mirror_apply_path?, "/etc/httpd.conf")
    assert subject.send(:mirror_apply_path?, "/etc/relayd.conf")
    assert subject.send(:mirror_apply_path?, "/etc/acme-client.conf")
    %w[/etc/pf.conf /etc/doas.conf /etc/ssh/sshd_config /var/nsd/zones/master/brgen.no.zone /usr/local/bin/../bin/zap].each do |path|
      refute subject.send(:mirror_apply_path?, path)
    end
    refute subject.send(:known_mirror_preimage?, "OPENBSD/mirror/usr/local/bin/zap", "missing")
  end

  def test_follow_refuses_dirty_checkout_before_fetch_or_merge
    fake = host(/branch --show-current/ => ["main", true], /status --porcelain/ => [" M MASTER/bin/master", true])
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: File.join(@root, "state"), runner: fake, io: StringIO.new)
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.follow }
    assert_includes error.message, "clean main"
    refute fake.calls.any? { |argv| argv.include?("fetch") || argv.include?("merge") }
  end

  def test_follow_runs_updated_deployer_at_exact_revision
    sha = "a" * 40
    fake = host(/branch --show-current/ => ["main", true], /rev-parse --verify/ => [sha, true])
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: File.join(@root, "state"), runner: fake, io: StringIO.new)
    assert_equal sha, subject.follow
    assert fake.calls.any? { |argv| argv.include?("merge") && argv.include?("--ff-only") && argv.include?(sha) }
    assert_equal [RbConfig.ruby, File.join(@root, "MASTER/bin/master"), "deploy", "all", "--release"], fake.calls.last
  end

  def test_follow_streams_child_output_before_exit_and_preserves_failure
    out = StringIO.new
    signal = File.join(@root, "received")
    out.define_singleton_method(:write) do |line|
      File.write(signal, "yes") if line == "first\n"
      super(line)
    end
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    script = <<~RUBY
      $stdout.sync = true
      puts "first"
      200.times do
        break if File.exist?(ARGV.fetch(0))
        sleep 0.01
      end
      abort "output was buffered" unless File.exist?(ARGV.fetch(0))
      warn "second"
      exit 7
    RUBY
    result = subject.send(:stream_follow, RbConfig.ruby, "-e", script, signal, env: {}, chdir: @root)
    assert_equal ["", false], result
    assert_equal "first\nsecond\n", out.string
  end

  def test_follow_restarts_only_after_explicit_revision_advance
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: File.join(@root, "state"), runner: host, io: out)
    revisions = ["a" * 40, "b" * 40]
    dispatched = []
    subject.define_singleton_method(:sync_fleet_checkout) { @sha = revisions.shift }
    subject.instance_variable_set(:@follow_runner, lambda do |*argv, env:, chdir:|
      dispatched << env.fetch("MASTER_DEPLOY_REVISION")
      dispatched.one? ? ["", false, true] : ["", true, false]
    end)
    assert_equal "b" * 40, subject.follow
    assert_equal ["a" * 40, "b" * 40], dispatched
    assert_includes out.string, "attempt 2/3"
  end

  def test_follow_never_retries_unclassified_failure_or_same_revision
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: File.join(@root, "state"), runner: host, io: StringIO.new)
    subject.define_singleton_method(:sync_fleet_checkout) { @sha = "a" * 40 }
    calls = 0
    subject.instance_variable_set(:@follow_runner, ->(*, **) { calls += 1; ["", false, false] })
    assert_raises(Deploy::RailsRelease::Failure) { subject.follow }
    assert_equal 1, calls
    subject.instance_variable_set(:@follow_runner, ->(*, **) { calls += 1; ["", false, true] })
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.follow }
    assert_includes error.message, "did not advance"
    assert_equal 2, calls
  end

  def test_topology_snapshot_expires_when_scoped_transaction_returns
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    snapshot = { "brgen.no" => [42, ["key"]] }
    subject.send(:with_release_scope, "dns-topology") do
      subject.instance_variable_set(:@topology_snapshot, snapshot)
      assert_equal snapshot, subject.instance_variable_get(:@topology_snapshot)
    end
    assert_nil subject.instance_variable_get(:@topology_snapshot)
    assert_equal "all", subject.instance_variable_get(:@name)
    assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:with_release_scope, "dns-topology") do
        subject.instance_variable_set(:@topology_snapshot, snapshot)
        raise Deploy::RailsRelease::Failure, "transaction unconfirmed"
      end
    end
    assert_nil subject.instance_variable_get(:@topology_snapshot)
    assert_equal "all", subject.instance_variable_get(:@name)
  end

  def test_uncertain_transport_completion_retains_the_host_lock
    out = StringIO.new
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: out)
    subject.instance_variable_set(:@sha, "a" * 40)
    calls = []
    subject.define_singleton_method(:remote) { |script| calls << script; "" }
    Master::ProcessRunner.stub(:capture, ["connection lost", 255]) do
      subject.send(:locked) do
        error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:capture, "ssh", "fixture") }
        assert_includes error.message, "completion uncertain"
      end
    end
    refute calls.drop(1).any? { |script| script.include?("rmdir") }
    assert_includes out.string, "apply lock retained"
  end

  def test_delegated_child_uncertainty_retains_parent_lease
    parent = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    child = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new)
    parent.instance_variable_set(:@sha, "a" * 40)
    calls = []
    parent.define_singleton_method(:remote) { |script| calls << script; "" }
    Master::ProcessRunner.stub(:capture, ["connection lost", 255]) do
      assert_raises(Deploy::RailsRelease::TransportUnconfirmed) do
        parent.send(:locked) do
          child.send(:with_delegated_host_lock) { child.send(:capture, "ssh", "fixture") }
        end
      end
    end
    refute calls.drop(1).any? { |script| script.include?("rmdir") }
    assert parent.instance_variable_get(:@lock_handed_off)
    refute child.instance_variable_get(:@host_lock_active)
  end

  def test_successful_transport_allows_normal_lock_cleanup
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    calls = []
    subject.define_singleton_method(:remote) { |script| calls << script; "" }
    Master::ProcessRunner.stub(:capture, ["ok", 0]) do
      subject.send(:locked) do
        assert_equal ["ok", true], subject.send(:capture, "ssh", "fixture")
      end
    end
    assert calls.drop(1).any? { |script| script.include?("rmdir") }
  end

  def test_failed_verification_retains_first_and_last_diagnostics
    output = (1..25).map { |line| "diagnostic #{line}\n" }.join
    runner = FakeHost.new({ /verify/ => [output, false] })
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io: StringIO.new)
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:sh!, "MASTER verification", "rake", "verify") }
    assert_includes error.message, output
  end

  def test_fleet_verification_collects_independent_failures
    runner = FakeHost.new({ /rake verify/ => ["core failed", false], /bin\/ci/ => ["app failed", false] })
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io: StringIO.new)
    subject.define_singleton_method(:assert_revision!) {}
    apps = Deploy::Inventory.new(root: @root).ordered_apps
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:verify_apps!, apps) }
    assert_includes error.message, "core failed"
    assert_includes error.message, "city verification"
    assert_includes error.message, "master verification"
    assert_equal 3, runner.calls.size
  end

  def test_fleet_verification_never_certifies_an_advanced_revision
    out = StringIO.new
    runner = FakeHost.new({ /rake verify/ => ["fixture passed", true] })
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io: out)
    subject.instance_variable_set(:@sha, "1" * 40)
    subject.define_singleton_method(:git) { |*| "100644 blob #{"a" * 40}\tRAILS/city/app.rb\n" }
    attempts = 0
    subject.define_singleton_method(:assert_revision!) do
      attempts += 1
      raise Deploy::RailsRelease::RevisionAdvanced, "origin advanced" if attempts == 2
    end
    apps = Deploy::Inventory.new(root: @root).ordered_apps
    assert_raises(Deploy::RailsRelease::RevisionAdvanced) { subject.send(:verify_apps!, apps) }
    refute_includes out.string, "PASS"
    refute File.exist?(File.join(@root, "verified.json")), "rejected verification must not cache a pass"
    assert_equal 1, runner.calls.size
  end

  def test_fleet_verification_reuses_a_pass_only_for_identical_content
    runner = FakeHost.new({ /rake verify|bin\/ci/ => ["fixture passed", true] })
    apps = Deploy::Inventory.new(root: @root).ordered_apps
    listing = "100644 blob #{"a" * 40}\tRAILS/city/app.rb\n"
    release = lambda do |sha, io = StringIO.new|
      subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io:)
      subject.instance_variable_set(:@sha, sha)
      subject.define_singleton_method(:assert_revision!) {}
      subject.define_singleton_method(:git) { |*| listing }
      subject
    end
    release.call("1" * 40).send(:verify_apps!, apps)
    first = runner.calls.size
    out = StringIO.new
    release.call("2" * 40, out).send(:verify_apps!, apps)
    assert_equal first, runner.calls.size, "unchanged content ran its checks again"
    assert_includes out.string, "content verified at 111111111111"
    listing = listing.sub("a" * 40, "b" * 40)
    release.call("3" * 40).send(:verify_apps!, apps)
    assert_equal first * 2, runner.calls.size, "changed content reused an old pass"
  ensure
    FileUtils.rm_f(File.join(@root, "verified.json"))
  end

  FakeApp = Struct.new(:name, :deploy_group, :deploy_root)

  def parallel_release(runner)
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io: StringIO.new)
    subject.instance_variable_set(:@sha, "1" * 40)
    subject.define_singleton_method(:assert_revision!) {}
    subject.define_singleton_method(:git) { |*| "100644 blob #{"a" * 40}\tRAILS/city/app.rb\n" }
    subject
  end

  def test_applications_verify_together_after_master
    lock = Mutex.new
    running = 0
    peak = 0
    order = []
    envs = {}
    runner = lambda do |*argv, chdir:, env:|
      name = File.basename(chdir)
      lock.synchronize { order << name; envs[name] = env; running += 1; peak = [peak, running].max }
      sleep 0.15
      lock.synchronize { running -= 1 }
      ["passed", true]
    end
    apps = [FakeApp.new("master", "master", "RAILS/master"), FakeApp.new("brgen", "rails", "RAILS/brgen"),
            FakeApp.new("amber", "rails", "RAILS/amber"), FakeApp.new("bsdports", "rails", "RAILS/bsdports")]
    parallel_release(runner).send(:verify_apps!, apps)
    assert_equal "MASTER", order.first, "MASTER verifies before any application starts"
    assert_equal 4, peak, "the four applications verify at the same time"
    assert_equal({}, envs["master"], "the first application keeps the default advisory update")
    assert_equal({ "BUNDLER_AUDIT_UPDATE" => "0" }, envs["brgen"], "only one application updates the shared advisory database")
    assert_equal({ "BUNDLER_AUDIT_UPDATE" => "0" }, envs["bsdports"])
  ensure
    FileUtils.rm_f(File.join(@root, "verified.json"))
  end

  def test_one_failing_application_is_named_and_the_others_still_finish
    ran = Queue.new
    runner = lambda do |*_argv, chdir:, env:|
      name = File.basename(chdir)
      ran << name
      name == "amber" ? ["boom", false] : ["passed", true]
    end
    apps = [FakeApp.new("brgen", "rails", "RAILS/brgen"), FakeApp.new("amber", "rails", "RAILS/amber"),
            FakeApp.new("bsdports", "rails", "RAILS/bsdports")]
    error = assert_raises(Deploy::RailsRelease::Failure) { parallel_release(runner).send(:verify_apps!, apps) }
    assert_includes error.message, "amber verification"
    refute_includes error.message, "brgen verification"
    assert_equal %w[amber brgen bsdports], Array.new(ran.size) { ran.pop }.sort, "a failure in one application stopped another"
  ensure
    FileUtils.rm_f(File.join(@root, "verified.json"))
  end

  def test_verification_key_binds_loaded_tls_library
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@sha, "1" * 40)
    subject.define_singleton_method(:git) { |*| "100644 blob #{"a" * 40}\tRAILS/city/app.rb\n" }
    runtime = subject.send(:verification_runtime)
    assert_includes runtime, OpenSSL::OPENSSL_LIBRARY_VERSION
    subject.define_singleton_method(:verification_runtime) { runtime }
    key = -> { subject.send(:verification_key, "MASTER") }
    before = key.call
    assert_equal before, key.call
    runtime = runtime[0...-1] + ["different TLS library"]
    refute_equal before, key.call
  end

  def test_verification_key_covers_cross_application_and_tree_inputs
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@sha, "1" * 40)
    tree = { "RAILS/brgen/app/views/a.html.erb" => "a", "RAILS/amber/app/assets/stylesheets/b.scss" => "b",
             "RAILS/__shared/c.rb" => "c", "STUDIO/d.rb" => "d", "MASTER/test/e.rb" => "e",
             "MASTER/tools/f.rb" => "f", "BIZ/g.html" => "g" }
    subject.define_singleton_method(:git) { |*| tree.map { |path, oid| "100644 blob #{oid}\t#{path}\n" }.join }
    key = -> { subject.send(:verification_key, "brgen") }
    before = key.call
    assert_equal before, key.call
    refute_equal before, subject.send(:verification_key, "MASTER")
    tree.keys.each do |path|
      tree[path] += "x"
      refute_equal before, key.call, "#{path} must invalidate the brgen pass"
      before = key.call
    end
  end

  # A screenshot or a ledger tick is no input to an application check. It still
  # invalidates MASTER, whose suites read both, and any other path invalidates all.
  def test_verification_key_ignores_outputs_and_ledgers_for_applications_only
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@sha, "1" * 40)
    tree = { "RAILS/brgen/app/a.rb" => "a", "RAILS/test/screenshots/screenshot_x.png" => "p",
             "TODO.md" => "t", "RAILS/TODO.md" => "r", "RAILS/test/other.rb" => "o" }
    subject.define_singleton_method(:git) { |*| tree.map { |path, oid| "100644 blob #{oid}\t#{path}\n" }.join }
    app = -> { subject.send(:verification_key, "brgen") }
    master = -> { subject.send(:verification_key, "MASTER") }
    app_before = app.call
    master_before = master.call
    %w[RAILS/test/screenshots/screenshot_x.png TODO.md RAILS/TODO.md].each do |path|
      tree[path] += "x"
      assert_equal app_before, app.call, "#{path} is no input to an application check"
      refute_equal master_before, master.call, "#{path} still invalidates MASTER"
      master_before = master.call
    end
    tree["RAILS/test/screenshots/new.png"] = "n"
    assert_equal app_before, app.call
    %w[RAILS/brgen/app/a.rb RAILS/test/other.rb].each do |path|
      tree[path] += "x"
      refute_equal app_before, app.call, "#{path} must invalidate the application pass"
      app_before = app.call
    end
  end

  def test_fleet_verification_bounds_a_real_local_subprocess
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:verification_timeout) { 1 }
    argv = [RbConfig.ruby, "-e", '$stdout.sync = true; puts "first diagnostic"; sleep 30']
    started = Master::ProcessRunner.clock
    out, ok = subject.send(:capture_verification, *argv, chdir: @root, env: {})
    refute ok
    assert_includes out, "first diagnostic"
    assert_match(/timeout|timed out|timed-out/i, out)
    assert_operator Master::ProcessRunner.clock - started, :<, 10
  end

  def test_fleet_verify_spawn_failure_does_not_skip_other_apps
    calls = 0
    runner = lambda do |*, **|
      calls += 1
      raise Errno::ENOENT, "fixture" if calls == 1
      ["", true]
    end
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner:, io: StringIO.new)
    subject.define_singleton_method(:assert_revision!) {}
    apps = Deploy::Inventory.new(root: @root).ordered_apps
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:verify_apps!, apps) }
    assert_includes error.message, "MASTER verification"
    assert_equal 3, calls
  end

  def test_fleet_verification_precedes_remote_preparation
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:select_fleet_apps) { [nil, [:app]] }
    subject.define_singleton_method(:prepare_fleet_release!) {}
    subject.define_singleton_method(:settled_apps) { |_| [] }
    order = []
    subject.define_singleton_method(:preflight_host_gems!) { |_| order << :host }
    subject.define_singleton_method(:verify_apps!) { |_| order << :verify; raise Deploy::RailsRelease::Failure, "local proof failed" }
    subject.define_singleton_method(:manual_fleet_preparation!) { raise "remote preparation must not run" }
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.run }
    assert_equal "local proof failed", error.message
    assert_equal %i[host verify], order, "the host answers before the suites spend their minutes"
  end

  Gem2 = Struct.new(:name, :deploy_root)

  # One run names every gap, not one gem per thirteen-minute verification.
  def test_host_preflight_names_every_missing_gem_at_once
    out = StringIO.new
    listing = ["crass-1.0.10", "rack-3.2.9", "prism-2.3.0", "json-3.3.1", "nokogiri-1.19.7"]
    fake = host(/specifications/ => ["rack-3.2.9.gemspec\ncrass-1.0.8.gemspec\nprism-2.1.0.gemspec\n" \
                                      "json-3.3.10.gemspec\nnokogiri-1.19.7-x86_64-openbsd.gemspec\n", true])
    subject = Deploy::FleetRelease.new(root: @root, target: "rails", state_dir: @root, runner: fake, io: out)
    subject.instance_variable_set(:@meta, { "vps" => "dev@city.example", "ssh_identity_file" => "~/.ssh/none" })
    subject.define_singleton_method(:production_gems) { |_| listing }
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:preflight_host_gems!, [Gem2.new("brgen", "/x")]) }
    assert_includes error.message, "vm23 lacks 3 installed gems"
    %w[brgen:\ crass-1.0.10 brgen:\ prism-2.3.0 brgen:\ json-3.3.1].each { |gap| assert_includes error.message, gap }
    refute_includes error.message, "rack-3.2.9"
    refute_includes error.message, "nokogiri", "a platform suffix still counts as installed"
    assert fake.scripts.any? { |line| line.include?("/home/brgen/.bundle/gems/ruby/*/specifications") }
  end

  def test_host_preflight_passes_when_the_host_carries_everything
    out = StringIO.new
    fake = host(/specifications/ => ["rack-3.2.9.gemspec\njson-3.3.1.gemspec\n", true])
    subject = Deploy::FleetRelease.new(root: @root, target: "rails", state_dir: @root, runner: fake, io: out)
    subject.instance_variable_set(:@meta, { "vps" => "dev@city.example", "ssh_identity_file" => "~/.ssh/none" })
    subject.define_singleton_method(:production_gems) { |_| %w[rack-3.2.9 json-3.3.1] }
    subject.send(:preflight_host_gems!, [Gem2.new("brgen", "/x")])
    assert_includes out.string, "every production gem is installed on vm23"
    subject.send(:preflight_host_gems!, [])
  end

  def test_production_gems_asks_bundler_for_registry_specs_and_ignores_noise
    Dir.mktmpdir do |dir|
      subject = Deploy::FleetRelease.new(root: @root, target: "rails", state_dir: @root, io: StringIO.new)
      listed = ["warning: something noisy\n", "rack-3.2.9\n", "json-3.3.1\n", "Fetching gem metadata\n"].join
      Open3.stub(:capture2e, [listed, Struct.new(:success?).new(true)]) do
        assert_equal %w[rack-3.2.9 json-3.3.1], subject.send(:production_gems, Gem2.new("brgen", dir))
      end
      Open3.stub(:capture2e, ["no gemfile\n", Struct.new(:success?).new(false)]) do
        assert_raises(Deploy::RailsRelease::Failure) { subject.send(:production_gems, Gem2.new("brgen", dir)) }
      end
    end
  end

  App = Struct.new(:name, :deploy_group)

  # Suites, builds and restarts are spent only on what changed. An app that
  # stopped answering meanwhile is released like any other, suite first.
  def test_fleet_spends_nothing_on_unchanged_apps
    out = StringIO.new
    answers = { "same" => [true, true], "sick" => [true, false], "changed" => [false] }
    ran = []
    factory = lambda do |app, **|
      Object.new.tap do |release|
        release.define_singleton_method(:settled?) { answers.fetch(app.name).shift }
        release.define_singleton_method(:run) { ran << app.name; "a" * 40 }
      end
    end
    subject = Deploy::FleetRelease.new(root: @root, target: "rails", state_dir: @root, io: out, release_factory: factory)
    subject.instance_variable_set(:@sha, "a" * 40)
    verified = []
    subject.define_singleton_method(:assert_revision!) {}
    subject.define_singleton_method(:verify_apps!) { |apps| verified.concat(apps.map(&:name)) }
    apps = answers.keys.map { |name| App.new(name, "rails") }

    settled = subject.send(:settled_apps, apps)
    assert_equal %w[same sick], settled.map(&:name)
    assert_includes out.string, "plan0: ship changed; unchanged same sick"
    subject.send(:release_remaining_apps!, apps, [], settled)
    assert_equal %w[sick], verified
    assert_equal answers.keys, ran, "each release still proves itself under the lock"
  end

  def test_a_coordinated_cutover_owes_the_suite_an_unchanged_app_skipped
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@cutover_routes, { "city" => {} })
    subject.instance_variable_set(:@startup_review, { Deploy::FleetRelease::MASTER_LAUNCHER => %w[a b] })
    apps = [App.new("city", "rails"), App.new("other", "rails"), App.new("master", "master")]
    assert_equal %w[city master], subject.send(:forced_apps, apps).map(&:name)
  end

  # Against a real history: only what the application ships or loads counts.
  def test_a_commit_the_application_does_not_ship_leaves_it_current
    FileUtils.mkdir_p(%w[MASTER/contracts MASTER/lib/master RAILS/city/test].map { |path| File.join(@root, path) })
    write = ->(path, text) { File.write(File.join(@root, path), text) }
    write.call("MASTER/contracts/client.rb", "require_relative \"../lib/master/runner\"\n")
    write.call("MASTER/lib/master/runner.rb", "1\n")
    git = ->(*args) { Open3.capture2e("git", "-C", @root, "-c", "user.name=t", "-c", "user.email=t@t", *args).first.strip }
    git.call("init", "-q", "-b", "main")
    commit = -> { git.call("add", "-A"); git.call("commit", "-qm", "x"); git.call("rev-parse", "HEAD") }
    live = commit.call
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new)
    subject.instance_variable_set(:@app, subject.send(:rails_app))
    current = lambda do
      subject.instance_variable_set(:@sha, commit.call)
      subject.send(:unchanged_since?, live)
    end

    write.call("MASTER/README.md", "words\n")
    write.call("RAILS/city/test/a_test.rb", "1\n")
    assert current.call, "documents and tests are not served"
    write.call("MASTER/lib/master/runner.rb", "2\n")
    refute current.call, "a file the contract requires is loaded by the application"
    refute subject.send(:unchanged_since?, ""), "no recorded revision"
    refute subject.send(:unchanged_since?, "b" * 40), "a revision this history does not know"
  end

  def test_stage_timing_does_not_hide_failure
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    assert_equal :value, subject.send(:timed_stage, "test") { :value }
    assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:timed_stage, "failed") { raise Deploy::RailsRelease::Failure, "fixture" }
    end
    assert_includes out.string, "stage0: test: start"
    assert_includes out.string, "(interrupted or failed)"
  end

  def test_completed_handoff_does_not_keep_revision_restart_blocked
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    calls = []
    subject.define_singleton_method(:remote) { |script| calls << script; "" }
    subject.send(:locked) do
      subject.instance_variable_set(:@lock_handed_off, true)
      subject.instance_variable_set(:@lock_handoff_complete, true)
    end
    refute subject.instance_variable_get(:@lock_handed_off)
    assert_equal 1, calls.size
    refute calls.drop(1).any? { |script| script.include?("rmdir") }
    subject.send(:locked) { subject.instance_variable_set(:@lock_handed_off, true) }
    assert subject.instance_variable_get(:@lock_handed_off)
    assert_equal 2, calls.size
  end

  def test_known_zone_updates_defer_only_before_mutation
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    path = "/var/nsd/zones/master/ready.no.zone"
    calls = []
    subject.define_singleton_method(:known_mirror_preimage?) { |*args, **kwargs| args.last == "a" * 64 }
    subject.define_singleton_method(:release_mirror!) { |dns_path:| calls << [@name, dns_path] }
    subject.send(:reconcile_known_zone_update!, path, "b" * 64, "desired")
    assert_empty calls
    assert_includes out.string, "unknown record drift"
    subject.send(:reconcile_known_zone_update!, path, "a" * 64, "desired")
    assert_equal [["dns", path]], calls
    assert_equal "all", subject.instance_variable_get(:@name)
    subject.define_singleton_method(:release_mirror!) { |**| raise Deploy::FleetRelease::DnsBaselinePending, "secondary unavailable" }
    subject.send(:reconcile_known_zone_update!, path, "a" * 64, "desired")
    assert_includes out.string, "zone update deferred"
    subject.instance_variable_set(:@lock_handed_off, true)
    assert_raises(Deploy::FleetRelease::DnsBaselinePending) { subject.send(:reconcile_known_zone_update!, path, "a" * 64, "desired") }
    subject.instance_variable_set(:@lock_handed_off, false)
    subject.define_singleton_method(:release_mirror!) { |**| raise Deploy::RailsRelease::Failure, "activation unconfirmed" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:reconcile_known_zone_update!, path, "a" * 64, "desired") }
  end

  # A push after verification does not change what was tested. The pushed,
  # verified commit goes out; a commit that is not on main still refuses.
  def test_main_advance_releases_the_verified_commit_only_when_it_is_an_ancestor
    old = "a" * 40
    new_sha = "b" * 40
    out = StringIO.new
    fake = host(/branch --show-current/ => ["main", true], /rev-parse --verify HEAD/ => [old, true],
                /rev-parse --verify origin\/main/ => [new_sha, true])
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: fake, io: out)
    subject.instance_variable_set(:@sha, old)
    assert_nil subject.send(:assert_revision!)
    assert fake.calls.any? { |argv| argv.include?("merge-base") && argv.include?("--is-ancestor") }
    assert_equal 1, out.string.scan("releasing the verified aaaaaaaa").size
    subject.send(:assert_revision!)
    assert_equal 1, out.string.scan("releasing the verified").size, "the advance is logged once"

    diverged = host(/branch --show-current/ => ["main", true], /rev-parse --verify HEAD/ => [old, true],
                    /rev-parse --verify origin\/main/ => [new_sha, true], /merge-base/ => ["", false])
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: diverged, io: StringIO.new)
    subject.instance_variable_set(:@sha, old)
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:assert_revision!) }
    refute_kind_of Deploy::RailsRelease::RevisionAdvanced, error

    subject.instance_variable_set(:@lock_handed_off, true)
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:assert_revision!) }
    refute_kind_of Deploy::RailsRelease::RevisionAdvanced, error
  end

  def test_follow_retry_signal_requires_token_and_inconclusive_exit
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    env = { "MASTER_DEPLOY_RETRY_TOKEN" => "f" * 48 }
    script = 'puts "redeploy-retry0: #{ENV.fetch("MASTER_DEPLOY_RETRY_TOKEN")}"; exit Integer(ARGV.first)'
    assert_equal ["", false, true], subject.send(:stream_follow, RbConfig.ruby, "-e", script, "2", env: env, chdir: @root)
    assert_equal ["", false, false], subject.send(:stream_follow, RbConfig.ruby, "-e", script, "1", env: env, chdir: @root)
    assert_equal ["", false, false], subject.send(:stream_follow, RbConfig.ruby, "-e", 'puts "redeploy-retry0: wrong"; exit 2', env: env, chdir: @root)
    refute_includes out.string, "f" * 48
  end

  def test_scheduled_follow_does_not_repeat_a_failed_revision
    sha = "a" * 40
    fake = host(/branch --show-current/ => ["main", true], /rev-parse --verify/ => [sha, true],
                /--release/ => ["failure", false])
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: File.join(@root, "state"), runner: fake, io: StringIO.new)
    previous = ENV["MASTER_DEPLOY_SCHEDULED"]
    ENV["MASTER_DEPLOY_SCHEDULED"] = "1"
    assert_raises(Deploy::RailsRelease::Failure) { subject.follow }
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.follow }
    assert_includes error.message, "already attempted"
    assert_equal 1, fake.calls.count { |argv| argv.include?("--release") }
  ensure
    ENV["MASTER_DEPLOY_SCHEDULED"] = previous
  end

  def test_manual_redeploy_orders_first_use_stages_and_rechecks_observed_state
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: out)
    calls = []
    reviews = []
    stub_fleet_domain_stages(subject, calls: calls, reviews: reviews)
    StaticDns.stub(:certificates, { "new.no" => [] }) do
      subject.send(:prepare_fleet_domains!)
      assert_equal [:filesystem, [:confirm, ["retired.no"]], :sign, "acme", "dns-topology", [:secondary, ["new.no"]], :soa_contacts, :public_dns, "httpd", :certificates], calls
      calls.clear
      subject.send(:prepare_fleet_domains!)
      assert_equal [:soa_contacts, :retry_secondary, :public_dns, :certificates], calls
    end
    assert_equal "all", subject.instance_variable_get(:@name)
    assert_nil reviews.first.last
    assert_equal :confirm_unsigned_delegation!, reviews.assoc("dns-topology").last.name
    assert_nil reviews.assoc("httpd").last
  end

  def stub_fleet_domain_stages(subject, calls:, reviews:)
    stub_dns_stage_observability(subject, calls: calls, reviews: reviews)
    cert = ""
    subject.define_singleton_method(:certificate_chain) { |_| cert }
    subject.define_singleton_method(:issue_certificates!) { calls << :certificates; cert = "installed" }
    subject.define_singleton_method(:assert_revision!) {}
  end

  def stub_dns_stage_observability(subject, calls:, reviews:)
    zone = "/var/nsd/zones/master/new.no.zone"
    acme = Deploy::FleetRelease::ACME_CONFIG
    nsd = Deploy::FleetRelease::NSD_CONFIG
    httpd = Deploy::FleetRelease::HTTP_CONFIG
    actual = { zone => "missing", "#{zone}.signed" => "missing", acme => "a" * 64, nsd => "b" * 64, httpd => "d" * 64 }
    subject.define_singleton_method(:admitted_dns_paths) { [zone] }
    subject.define_singleton_method(:pinned_mirror_bytes) { |path| path == nsd ? "zone:\n  name: new.no\n" : "new acme" }
    subject.define_singleton_method(:mirror_hashes) { |paths| actual.slice(*paths) }
    subject.define_singleton_method(:mirror_preimage) { |*, **| "zone:\n  name: retired.no\n" }
    subject.define_singleton_method(:confirm_retirement!) { |names| calls << [:confirm, names] }
    subject.define_singleton_method(:reconcile_dns_directory!) { calls << :filesystem }
    subject.define_singleton_method(:prepare_dns_sources!) do
      calls << :sign
      actual[zone] = actual["#{zone}.signed"] = "c" * 64
    end
    subject.define_singleton_method(:release_mirror!) do |confirm_unsigned: nil|
      calls << @name
      reviews << [@name, confirm_unsigned]
      path = { "acme" => acme, "dns-topology" => nsd, "httpd" => httpd }.fetch(@name)
      actual[path] = Digest::SHA256.hexdigest(pinned_mirror_bytes(path))
    end
    subject.define_singleton_method(:wait_for_secondary!) { |domains| calls << [:secondary, domains] }
    subject.define_singleton_method(:repair_soa_contacts!) { calls << :soa_contacts }
    subject.define_singleton_method(:retry_secondary_transfers!) { calls << :retry_secondary }
    subject.define_singleton_method(:verify_public_domains!) { calls << :public_dns }
  end

  def test_topology_transaction_forwards_review_without_granting_it_to_scoped_release
    subject = Deploy::FleetRelease.new(root: @root, target: "dns-topology", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:topology_snapshot) { { "bsdports.net" => [1, ["public key"]] } }
    seen = []
    check = ->(domain, keys, confirm_unsigned:, preserve_existing:) { seen << [domain, keys, confirm_unsigned]; assert preserve_existing.respond_to?(:call) }
    review = ->(_) { true }
    StaticDns.stub(:parent_ds_compatible!, check) do
      subject.send(:prepare_topology_update!, confirm_unsigned: review)
      subject.send(:prepare_topology_update!)
    end
    assert_equal [["bsdports.net", ["public key"], review], ["bsdports.net", ["public key"], nil]], seen
  end

  def test_existing_primary_continuity_does_not_require_secondary_before_activation
    subject = Deploy::FleetRelease.new(root: @root, target: "dns-topology", state_dir: @root, io: StringIO.new)
    key = "257 3 13 YWJj"
    calls = []
    query = lambda do |server, domain, type|
      calls << [server, domain, type]
      raise IOError, "secondary unavailable" unless server == "192.0.2.1"

      case type
      when "SOA" then ["ns.brgen.no. hostmaster.brgen.no. 42 3600 600 86400 3600"]
      when "DNSKEY" then [key]
      when "NS" then %w[ns.brgen.no. ns.hyp.net.]
      end
    end
    StaticDns.stub(:nameserver, "192.0.2.1") do
      StaticDns.stub(:query_authority, query) do
        assert subject.send(:existing_authorities_match?, "bsdports.org", 42, [key])
        refute subject.send(:existing_authorities_match?, "bsdports.org", 43, [key])
        refute subject.send(:existing_authorities_match?, "bsdports.org", 42, ["257 3 13 ZGVm"])
      end
    end
    assert_equal ["192.0.2.1"], calls.map(&:first).uniq
    assert_equal ["bsdports.org"], subject.instance_variable_get(:@unsigned_preserved_domains)
  end

  def test_topology_collects_all_parent_ds_failures
    subject = Deploy::FleetRelease.new(root: @root, target: "dns-topology", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:topology_snapshot) { { "a.org" => [1, ["key"]], "b.net" => [2, ["key"]] } }
    check = ->(domain, *, **){ raise IOError, "#{domain}: parent DS mismatch" }
    StaticDns.stub(:parent_ds_compatible!, check) do
      error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:prepare_topology_update!) }
      assert_includes error.message, "a.org: parent DS mismatch"
      assert_includes error.message, "b.net: parent DS mismatch"
    end
  end

  def test_dns_signer_releases_lock_only_after_confirmed_exit
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:root_script) do |script|
      marker = script[/pub6-dns-exit-[a-f0-9]{32}/]
      "signer failed\n#{marker} 1\n"
    end
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:run_dns_bootstrap!, "exit 1") }
    assert_includes error.message, "signer failed"
    refute subject.instance_variable_get(:@lock_handed_off)

    subject.define_singleton_method(:root_script) { |_| "disconnected" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:run_dns_bootstrap!, "exit 1") }
    assert subject.instance_variable_get(:@lock_handed_off)

    subject.define_singleton_method(:root_script) do |script|
      marker = script[/pub6-dns-exit-[a-f0-9]{32}/]
      "signed\n#{marker} 0\n"
    end
    assert_equal "signed", subject.send(:run_dns_bootstrap!, "true")
    refute subject.instance_variable_get(:@lock_handed_off)
  end

  def test_acme_issuance_distinguishes_completed_failure_from_ambiguous_exit
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@lock_owner, "test-owner")
    status = 1
    marker = nil
    subject.define_singleton_method(:root_script) do |script|
      marker = script[/pub6-acme-exit-[a-f0-9]{32}/] if script.include?("acme-client")
      raise "missing lock check" unless script.include?("test-owner")
      "ACME output\n#{marker} #{status}\n"
    end
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:run_acme_issuance!, "amber.nu") }
    assert_includes error.message, "ACME issuance failed (exit 1)"
    refute subject.instance_variable_get(:@lock_handed_off)
    [0, 2].each do |code|
      status = code
      assert_equal "ACME output", subject.send(:run_acme_issuance!, "amber.nu")
      refute subject.instance_variable_get(:@lock_handed_off)
    end
    status = 999
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:run_acme_issuance!, "amber.nu") }
    assert subject.instance_variable_get(:@lock_handed_off)
    subject.define_singleton_method(:root_script) { |_| raise Deploy::RailsRelease::Failure, "SSH lost" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:run_acme_issuance!, "amber.nu") }
    assert subject.instance_variable_get(:@lock_handed_off)
  end

  def test_acme_recovers_nonce_bound_receipt_after_lost_transport
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@lock_owner, "test-owner")
    calls = []
    subject.define_singleton_method(:root_script) do |script|
      calls << script
      if calls.one?
        raise Deploy::RailsRelease::Failure, "SSH lost"
      end
      marker = calls.first[/pub6-acme-exit-[a-f0-9]{32}/]
      raise "missing owner check" unless script.include?("test-owner")
      raise "receipt check repeats issuance" if script.include?("acme-client")
      "#{marker} 0\n"
    end
    assert_equal "", subject.send(:run_acme_issuance!, "amber.nu")
    assert_equal 2, calls.length
    assert_includes calls.first, "/status.new"
    assert_includes calls.first, "nohup /bin/sh"
    assert_includes calls.first, "worker.log"
    refute subject.instance_variable_get(:@lock_handed_off)
  end

  def test_acme_challenge_mask_is_separate_from_private_receipts
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@lock_owner, "test-owner")
    payload = nil
    subject.define_singleton_method(:acme_worker_script) do |script:, **options|
      payload = script
      super(script:, **options)
    end
    subject.define_singleton_method(:root_script) { |_| "" }
    subject.send(:launch_acme_worker!, "amber.nu", stage: "/var/tmp/pub6-acme.fixture", marker: "fixture", owner: "test-owner")
    assert_includes payload, "umask 022\nexec /usr/sbin/acme-client"
    worker = subject.send(:acme_worker_script, script: payload, stage: "/var/tmp/pub6-acme.fixture", marker: "fixture", owner: "test-owner")
    assert worker.start_with?("umask 077\n")
  end

  def test_acme_exit_receipt_rejects_ambiguous_or_signalled_completion
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    marker = "pub6-acme-exit-fixture"
    assert_equal 2, subject.send(:acme_exit_status, "#{marker} 2\nSSH diagnostic\n", marker)
    assert_nil subject.send(:acme_exit_status, "#{marker} 143\n", marker)
    assert_nil subject.send(:acme_exit_status, "#{marker} 0\n#{marker} 1\n", marker)
    assert_nil subject.send(:acme_exit_status, "foreign 0\n", marker)
  end

  def test_certificate_preflight_isolates_domain_and_san_failures
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    stub_certificate_preflight(subject, calls: calls)
    missing = { "dns.no" => [], "http.no" => ["www.http.no"], "ready.no" => [] }
    StaticDns.stub(:primary_glue_errors, []) do
      StaticDns.stub(:registry_delegation_errors, []) do
        blocked = subject.send(:certificate_preflight_failures, missing)
        assert_equal({ "dns.no" => ["dns.no: wrong address"],
                       "http.no" => ["www.http.no: HTTP-01 probe failed"] }, blocked)
      end
    end
    assert_equal [:revision, %w[http.no www.http.no ready.no]], calls
    calls.clear
    StaticDns.stub(:primary_glue_errors, ["primary glue mismatch"]) do
      StaticDns.stub(:registry_delegation_errors, []) do
        assert_raises(Deploy::RailsRelease::Failure) { subject.send(:certificate_preflight_failures, missing) }
      end
    end
    assert_empty calls
  end

  def test_certificate_secondary_outage_requires_exact_fresh_evidence
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    domain = "late.no"
    outage = "#{domain}: authoritative check failed: authoritative ns.hyp.net SOA unavailable: SERVFAIL"
    authority = { replication: [outage], dnssec: [] }
    primary = []
    subject.define_singleton_method(:verify_primary_topology!) { primary << :verified }
    with_certificate_dns_evidence(domain, authority) do
      assert_equal [outage], subject.send(:certificate_dns_findings, domain, [])
      subject.instance_variable_set(:@degraded_dns_domains, [domain])
      assert_empty subject.send(:certificate_dns_findings, domain, [])
      subject.define_singleton_method(:manual_fleet?) { false }
      assert_equal [outage], subject.send(:certificate_dns_findings, domain, [])
      subject.define_singleton_method(:manual_fleet?) { true }
    end
    with_certificate_dns_evidence(domain, authority, ingress: ["wrong address"]) do
      assert_equal [outage, "wrong address"], subject.send(:certificate_dns_findings, domain, [])
    end
    with_certificate_dns_evidence(domain, authority, unsigned: []) do
      assert_equal [outage], subject.send(:certificate_dns_findings, domain, [])
    end
    with_certificate_dns_evidence(domain, { replication: [outage, "DNSKEY mismatch"], dnssec: [] }) do
      assert_equal [outage, "DNSKEY mismatch"], subject.send(:certificate_dns_findings, domain, [])
    end
    assert_equal [:verified], primary
  end

  def with_certificate_dns_evidence(domain, authority, unsigned: [domain], ingress: [], &block)
    StaticDns.stub(:deployment_unsigned_domains, unsigned) do
      StaticDns.stub(:registry_delegation_errors, []) do
        StaticDns.stub(:public_errors, []) do
          StaticDns.stub(:authority_findings, authority) do
            StaticDns.stub(:address_errors, ingress, &block)
          end
        end
      end
    end
  end

  def test_degraded_preparation_includes_missing_certificate_candidates
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:dns_source_state) { { missing: false, topology_changed: false } }
    subject.define_singleton_method(:stage_fleet_domains!) { |*| }
    subject.define_singleton_method(:verify_public_domains!) do
      raise Deploy::FleetRelease::PublicDnsPending.new(["brgen.no"], secondary_only: ["late.no"])
    end
    subject.define_singleton_method(:admit_secondary_degradation!) { |_| true }
    subject.define_singleton_method(:prepare_http_challenge_config!) { calls << :http }
    subject.define_singleton_method(:prepare_ready_certificates!) { |domains| calls << domains }
    subject.define_singleton_method(:assert_revision!) { calls << :revision }
    subject.send(:prepare_fleet_domains!)
    assert_equal [:http, %w[brgen.no late.no], :revision], calls
  end

  def stub_certificate_preflight(subject, calls:)
    subject.define_singleton_method(:assert_revision!) { calls << :revision }
    subject.define_singleton_method(:certificate_dns_findings) do |domain, _|
      domain == "dns.no" ? ["dns.no: wrong address"] : []
    end
    subject.define_singleton_method(:probe_http_challenge!) do |hosts|
      calls << hosts
      { "www.http.no" => "www.http.no: HTTP-01 probe failed" }
    end
  end

  def test_certificate_batch_retains_independent_successes_after_definite_failure
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:assert_revision!) {}
    subject.define_singleton_method(:issue_certificate!) do |domain|
      calls << [:issue, domain]
      raise Deploy::RailsRelease::Failure, "ACME rejected order" if domain == "late.no"
    end
    subject.define_singleton_method(:certificate_chain) { |_| "chain" }
    subject.define_singleton_method(:verify_certificate_chain!) { |domain, *, **| calls << [:verify, domain] }
    subject.define_singleton_method(:ensure_certificate_link!) { |name, _| calls << [:link, name] }

    handles = { "late.no" => [], "ready.no" => ["www.ready.no"], "existing.no" => [] }
    completed, failures = subject.send(:issue_admitted_certificates!, handles, handles.slice("late.no", "ready.no"))
    assert_equal %w[ready.no existing.no], completed
    assert_equal ["late.no: ACME rejected order"], failures
    assert_equal [[:issue, "late.no"], [:issue, "ready.no"], [:verify, "ready.no"], [:link, "ready.no"],
                  [:verify, "existing.no"], [:link, "existing.no"]], calls
  end

  def test_certificate_batch_stops_after_ambiguous_issuance_or_revision_change
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:assert_revision!) {}
    subject.define_singleton_method(:issue_certificate!) do |domain|
      calls << domain
      @lock_handed_off = true
      raise Deploy::RailsRelease::Failure, "SSH lost"
    end
    handles = { "late.no" => [], "ready.no" => [] }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:issue_admitted_certificates!, handles, handles) }
    assert_equal ["late.no"], calls
    assert subject.instance_variable_get(:@lock_handed_off)

    subject.instance_variable_set(:@lock_handed_off, false)
    calls.clear
    subject.define_singleton_method(:assert_revision!) { raise Deploy::RailsRelease::Failure, "revision changed" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:issue_admitted_certificates!, handles, handles) }
    assert_empty calls
  end

  def test_dns_directory_preflight_reports_unsafe_metadata_without_mutation
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    scripts = []
    subject.define_singleton_method(:root_script) do |script|
      scripts << script
      raise Deploy::RailsRelease::Failure, "dns0: unsafe directory: /var/nsd/zones/master uid=99 gid=99 mode=775"
    end
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:verify_dns_directory!) }
    assert_includes error.message, "/var/nsd/zones/master uid=99 gid=99 mode=775"
    assert_equal 1, scripts.size
    assert_includes scripts.first, 'stat -f %u "$dir"'
    assert_includes scripts.first, 'stat -f %g "$dir"'
    assert_includes scripts.first, 'stat -f %Lp "$dir"'
    refute_match(/\b(?:chmod|chown|rm|mv)\b/, scripts.first)
  end

  def test_dns_directory_reconciliation_is_scoped_to_observed_owner_and_mode
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    subject.instance_variable_set(:@lock_owner, "release all fixture")
    scripts = []
    subject.define_singleton_method(:root_script) { |script| scripts << script; "dns0: reconciled directory\n" }
    subject.send(:verify_dns_directory!, repair: true)
    script = scripts.fetch(0)
    assert_includes script, 'test "$dir" = /var/nsd/zones/master'
    assert_includes script, '97:97:750'
    assert_includes script, 'id -u _nsd'
    assert_includes script, 'id -g _nsd'
    assert_includes script, 'chown -h 0 "$dir"'
    assert_includes script, '0:97:750'
    assert_includes script, '/var/run/pub6-apply.lock/owner'
    refute_includes script, 'chown -R'
    refute_includes script, 'chmod'
    assert_includes out.string, "reconciled directory"
    subject.instance_variable_set(:@lock_owner, nil)
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:verify_dns_directory!, repair: true) }
    assert_equal 1, scripts.size
  end

  def test_dns_file_ownership_repair_checks_all_files_before_any_chown
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@lock_owner, "release all fixture")
    path = "/var/nsd/zones/master/brgen.no.zone"
    subject.define_singleton_method(:admitted_dns_paths) { [path] }
    assert_raises(Deploy::RailsRelease::Failure) do
      subject.send(:reconcile_dns_file_ownership!, ["/var/nsd/zones/master/retired.no.zone"])
    end
    script = subject.send(:dns_file_ownership_script, [path])
    assert_ownership_script_shape(script, path: path)
    source = File.join(@root, "brgen.no.zone")
    signed = "#{source}.signed"
    owner = File.join(@root, "owner")
    File.write(source, "unsigned public records\n")
    File.write(signed, "signed public records\n")
    File.write(owner, "release all fixture\n")
    script = script.gsub(path, source).gsub("#{Deploy::RailsRelease::LOCK}/owner", owner)
    verify_ownership_execution(script, source: source, signed: signed)
    subject.instance_variable_set(:@lock_owner, nil)
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:dns_file_ownership_script, [path]) }
  end

  def assert_ownership_script_shape(script, path:)
    assert_includes script, "#{path}.signed"
    assert_includes script, "97:97:640"
    assert_includes script, "0:97:640:1"
    assert_includes script, 'chown -h 0 "$file"'
    assert_includes script, 'sha256 -q "$file"'
    refute_includes script, "chown -R"
    refute_includes script, ".private"
    refute_includes script, "chmod"
  end

  def verify_ownership_execution(script, source:, signed:)
    # Simulate BSD ownership metadata while checking real bytes, links, and
    # shell control flow in an isolated directory. No privileged host writes.
    shims = dns_ownership_shims
    File.write("#{signed}.unsafe", "")
    _, status = Open3.capture2e("/bin/sh", "-ec", shims + script)
    refute status.success?
    refute File.exist?("#{source}.root")
    File.unlink("#{signed}.unsafe")
    output, status = Open3.capture2e("/bin/sh", "-ec", shims + script)
    assert status.success?, output
    assert File.exist?("#{source}.root")
    assert File.exist?("#{signed}.root")
    assert_equal "unsigned public records\n", File.read(source)
    assert_equal "signed public records\n", File.read(signed)
    output, status = Open3.capture2e("/bin/sh", "-ec", shims + script)
    assert status.success?, output
    assert_empty output
  end

  def dns_ownership_shims
    <<~SH
      stat() {
        file="$3"
        uid=97
        test ! -f "$file.root" || uid=0
        mode=640
        test ! -f "$file.unsafe" || mode=660
        case "$2" in
          %u) echo "$uid" ;;
          %g) echo 97 ;;
          %Lp) echo "$mode" ;;
          %l) echo 1 ;;
          %d:%i) echo 1:42 ;;
          %u:%g:%Lp) echo "$uid:97:$mode" ;;
          %u:%g:%Lp:%l) echo "$uid:97:$mode:1" ;;
          *) return 1 ;;
        esac
      }
      id() { echo 97; }
      sha256() { #{Shellwords.escape(RbConfig.ruby)} -rdigest -e 'puts Digest::SHA256.file(ARGV.fetch(0)).hexdigest' "$2"; }
      chown() { test "$1" = -h && test "$2" = 0 && touch "$3.root"; }
    SH
  end

  def test_contact_repair_accepts_exact_legacy_bytes_without_history_only
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    path = "/var/nsd/zones/master/oshlo.no.zone"
    before = "$ORIGIN oshlo.no.\n@ IN SOA ns.brgen.no. hostmaster.oshlo.no. (\n    2026091201 1800 900 604800 86400)\n@ IN MX 0 .\n@ IN A 192.0.2.1\n"
    desired = before.sub("hostmaster.oshlo.no.", "hostmaster.brgen.no.").sub("2026091201", "2026121002")
    digest = Digest::SHA256.hexdigest(before)
    calls = []
    subject.define_singleton_method(:admitted_dns_paths) { [path] }
    subject.define_singleton_method(:mirror_preimage) { |*| nil }
    subject.define_singleton_method(:root_script) { |script| calls << script; before }
    assert_equal before, subject.send(:soa_contact_preimage, path, digest, desired)
    assert_includes calls.first, "test ! -L"
    assert_includes calls.first, "65536"
    assert_nil subject.send(:soa_contact_preimage, path, digest, desired.sub("192.0.2.1", "192.0.2.2"))
    assert_nil subject.send(:soa_contact_preimage, path, "0" * 64, desired)
    assert_nil subject.send(:soa_contact_preimage, "/var/nsd/zones/master/retired.no.zone", digest, desired)
    assert_nil subject.send(:soa_contact_preimage, path, "symlink", desired)
    assert_equal 3, calls.size
  end

  def test_contact_admission_reuses_only_exact_reviewed_bytes
    subject = Deploy::FleetRelease.new(root: @root, target: "dns", state_dir: @root, io: StringIO.new)
    path = "/var/nsd/zones/master/oshlo.no.zone"
    before = "$ORIGIN oshlo.no.\n@ IN SOA ns.brgen.no. hostmaster.oshlo.no. (\n    2026091201 1800 900 604800 86400)\n@ IN MX 0 .\n@ IN A 192.0.2.1\n"
    desired = before.sub("hostmaster.oshlo.no.", "hostmaster.brgen.no.").sub("2026091201", "2026121002")
    subject.instance_variable_set(:@soa_contact_repair, path)
    subject.instance_variable_set(:@soa_contact_reviewed_bytes, before)
    subject.define_singleton_method(:root_script) { |_| raise "unexpected second source read" }
    changed = { path => { bytes: desired } }
    actual = { path => Digest::SHA256.hexdigest(before) }
    assert_equal before, subject.send(:soa_contact_admission, changed, actual)
    assert_nil subject.send(:soa_contact_admission, changed, { path => "0" * 64 })
    assert_nil subject.send(:soa_contact_admission, { path => { bytes: desired.sub("192.0.2.1", "192.0.2.2") } }, actual)
    subject.instance_variable_set(:@soa_contact_reviewed_bytes, nil)
    assert_nil subject.send(:soa_contact_admission, changed, actual)
  end

  def test_unchanged_topology_notifies_only_pending_secondary_zones_under_lock
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:admitted_dns_paths) { %w[/var/nsd/zones/master/ready.no.zone /var/nsd/zones/master/late.no.zone] }
    subject.define_singleton_method(:locked) { |&block| calls << :lock; block.call; calls << :unlock }
    subject.define_singleton_method(:assert_revision!) { calls << :revision }
    subject.define_singleton_method(:verify_dns_topology!) { calls << :topology }
    subject.define_singleton_method(:verify_primary_topology!) { calls << :primary }
    subject.define_singleton_method(:root_script) { |script| calls << script; "ok" }
    subject.define_singleton_method(:wait_for_secondary!) { |domains, wait:| calls << [domains, wait] }
    probe = ->(root:, domains:) { raise IOError, "secondary SERVFAIL" if domains == ["late.no"]; ["DS"] }
    StaticDns.stub(:ds_records, probe) { subject.send(:retry_secondary_transfers!) }
    assert_equal [:lock, :revision, :topology, :primary, "nsd-control stats_noreset", "nsd-control notify late.no", "nsd-control zonestatus late.no", :unlock, [["late.no"], false]], calls
  end

  def test_uncertain_secondary_notification_stops_the_batch
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:admitted_dns_paths) { %w[/var/nsd/zones/master/first.no.zone /var/nsd/zones/master/second.no.zone] }
    subject.define_singleton_method(:locked) { |&block| block.call }
    %i[assert_revision! verify_dns_topology! verify_primary_topology!].each do |method|
      subject.define_singleton_method(method) {}
    end
    subject.define_singleton_method(:root_script) do |script|
      calls << script
      raise Deploy::RailsRelease::TransportUnconfirmed, "lost transport" if script.start_with?("nsd-control notify")
      ""
    end
    probe = ->(**) { raise IOError, "secondary SERVFAIL" }
    StaticDns.stub(:ds_records, probe) do
      assert_raises(Deploy::RailsRelease::TransportUnconfirmed) { subject.send(:retry_secondary_transfers!) }
    end
    assert_equal ["nsd-control stats_noreset", "nsd-control notify first.no"], calls
  end

  def test_secondary_observation_preserves_the_lock_context_on_failure
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.instance_variable_set(:@host_lock_active, true)
    observed = []
    subject.define_singleton_method(:root_script) do |script|
      observed << [script, @host_lock_active]
      raise Deploy::RailsRelease::Failure, "lost read-only probe"
    end
    assert_equal({}, subject.send(:secondary_transfer_counters))
    subject.send(:report_secondary_status!, "first.no")
    assert_equal [["nsd-control stats_noreset", false], ["nsd-control zonestatus first.no", false]], observed
    assert subject.instance_variable_get(:@host_lock_active)
    refute subject.instance_variable_get(:@lock_handed_off)
  end

  def test_transfer_counters_are_read_only_and_do_not_infer_provider_identity
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    samples = ["num.raxfr=2\nnum.rixfr=1\nnum.queries=900\nnum.rcode.REFUSED=3\n",
               "num.raxfr=4\nnum.rixfr=1\nnum.queries=950\nnum.rcode.REFUSED=6\n",
               "num.raxfr=0\nnum.rixfr=0\nnum.rcode.REFUSED=0\n"]
    subject.define_singleton_method(:root_script) do |command|
      raise "unexpected command" unless command == "nsd-control stats_noreset"
      samples.shift
    end
    before = subject.send(:secondary_transfer_counters)
    assert_equal({ "num.raxfr" => 2, "num.rixfr" => 1, "num.rcode.REFUSED" => 3 }, before)
    subject.send(:report_secondary_transfer_delta, before)
    assert_includes out.string, "num.raxfr delta=2"
    assert_includes out.string, "num.rixfr delta=0"
    assert_includes out.string, "num.rcode.REFUSED delta=3"
    assert_includes out.string, "provider identity and zone receipt unproved"
    refute_includes out.string, "num.queries"
    subject.send(:report_secondary_transfer_delta, before)
    assert_includes out.string, "delta unavailable"
  end

  def test_secondary_wait_retries_only_pending_domains_and_stops_at_deadline
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    now = Time.utc(2026, 12, 10)
    subject.instance_variable_set(:@clock, -> { now })
    subject.instance_variable_set(:@sleep, ->(seconds) { now += seconds })
    calls = []
    statuses = []
    evidence = []
    probe = stub_secondary_wait(subject, calls: calls, statuses: statuses, evidence: evidence)
    StaticDns.stub(:ds_records, probe) do
      subject.send(:wait_for_secondary!, %w[ready.no late.no])
    end
    assert_equal 1, calls.count("ready.no")
    assert_equal 25, calls.count("late.no")
    assert_equal ["late.no"], statuses
    assert_equal ["late.no"], evidence
    assert_includes out.string, "ready.no: authoritative replicas agree"
    assert_includes out.string, "late.no: awaiting secondary"
    assert_equal 1, out.string.scan("late.no: awaiting secondary").size
    assert_includes out.string, "late.no: secondary still pending after 25 probes; last error: secondary pending"
  end

  def stub_secondary_wait(subject, calls:, statuses:, evidence:)
    subject.define_singleton_method(:report_secondary_status!) { |domain| statuses << domain }
    subject.define_singleton_method(:report_secondary_transfer_evidence!) { |domains| evidence.concat(domains) }
    lambda do |root:, domains:|
      calls.concat(domains)
      raise IOError, "secondary pending" if domains == ["late.no"]

      ["ready.no. IN DS 1 13 2 ab"]
    end
  end

  def test_existing_secondary_outage_does_not_wait_or_claim_success
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    subject.instance_variable_set(:@sleep, ->(_) { flunk "existing topology must not wait" })
    subject.define_singleton_method(:report_secondary_status!) { |_| }
    subject.define_singleton_method(:report_secondary_transfer_evidence!) { |_| }
    calls = []
    probe = lambda do |root:, domains:|
      calls.concat(domains)
      raise IOError, "secondary SERVFAIL"
    end
    StaticDns.stub(:ds_records, probe) do
      subject.send(:wait_for_secondary!, %w[a.no b.no], wait: false)
    end
    assert_equal %w[a.no b.no], calls
    assert_includes out.string, "a.no: secondary still pending after 1 probes"
    refute_includes out.string, "authoritative replicas agree"
  end

  def test_manual_redeploy_prepares_only_independently_admitted_certificates
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:dns_source_state) { { missing: false, topology_changed: false, acme_changed: false } }
    subject.define_singleton_method(:stage_fleet_domains!) { |*| }
    subject.define_singleton_method(:verify_public_domains!) { raise Deploy::FleetRelease::PublicDnsPending.new(["ready.no"]) }
    subject.define_singleton_method(:pinned_mirror_bytes) { |_| "known" }
    subject.define_singleton_method(:mirror_hashes) { |paths| paths.to_h { |path| [path, Digest::SHA256.hexdigest("known")] } }
    calls = []
    subject.define_singleton_method(:issue_certificates!) { |domains: nil| calls << domains }
    subject.define_singleton_method(:prepare_http_challenge_config!) { flunk "must not change HTTP while public DNS is pending" }
    assert_raises(Deploy::FleetRelease::PublicDnsPending) { subject.send(:prepare_fleet_domains!) }
    assert_equal [["ready.no"]], calls
    subject.define_singleton_method(:mirror_hashes) { |paths| paths.to_h { |path| [path, "missing"] } }
    assert_raises(Deploy::FleetRelease::PublicDnsPending) { subject.send(:prepare_fleet_domains!) }
    assert_equal [["ready.no"]], calls
  end

  def test_public_domain_verification_reports_secondary_outage_without_crashing
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    domains = %w[brgen.no late.no]
    subject.define_singleton_method(:web_hostnames) { domains }
    subject.define_singleton_method(:recommend_initial_ds!) { |_| }
    findings = { replication: ["late.no: authoritative check failed: authoritative ns.hyp.net SOA unavailable: SERVFAIL"], dnssec: [] }
    StaticDns.stub(:zone_declarations, domains.map { |domain| [domain, nil] }) do
      StaticDns.stub(:deployment_unsigned_domains, domains) do
        StaticDns.stub(:registry_delegation_errors, []) do
          StaticDns.stub(:primary_glue_errors, []) do
            StaticDns.stub(:authority_findings, findings) do
              StaticDns.stub(:public_errors, []) do
                StaticDns.stub(:address_errors, []) do
                  error = assert_raises(Deploy::FleetRelease::PublicDnsPending) { subject.send(:verify_public_domains!) }
                  assert_equal ["brgen.no"], error.ready_domains
                  assert_equal ["late.no"], error.secondary_only
                end
              end
            end
          end
        end
      end
    end
  end

  def test_secondary_degradation_is_exact_and_manual
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    domains = %w[brgen.no late.no]
    findings = { delegation: [], dnssec: [], ingress: [],
                 replication: ["late.no: authoritative check failed: authoritative ns.hyp.net SOA unavailable: SERVFAIL"] }
    assert_equal ["late.no"], subject.send(:secondary_only_domains, findings, domains, domains)
    assert_empty subject.send(:secondary_only_domains, findings.merge(ingress: ["late.no: wrong address"]), domains, domains)
    assert_empty subject.send(:secondary_only_domains, findings, domains, ["brgen.no"])
    assert_empty subject.send(:secondary_only_domains, findings.merge(replication: ["late.no: authoritative DNSKEY mismatch"]), domains, domains)
    assert_empty subject.send(:secondary_only_domains, findings.merge(replication: ["brgen.no: authoritative check failed: authoritative ns.hyp.net SOA unavailable: SERVFAIL"]), domains, domains)
    assert_empty subject.send(:secondary_only_domains, findings.merge(replication: ["late.no: authoritative check failed: authoritative 192.0.2.1 SOA unavailable: SERVFAIL"]), domains, domains)
  end

  def test_partial_follow_signal_requires_authenticated_token_and_exit
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    env = { "MASTER_DEPLOY_RETRY_TOKEN" => "f" * 48 }
    script = 'puts "redeploy-partial0: #{ENV.fetch("MASTER_DEPLOY_RETRY_TOKEN")}"; exit Integer(ARGV.first)'
    assert_equal ["", false, false, true], subject.send(:stream_follow, RbConfig.ruby, "-e", script, "2", env: env, chdir: @root)
    assert_equal ["", false, false], subject.send(:stream_follow, RbConfig.ruby, "-e", script, "1", env: env, chdir: @root)
  end

  def test_partial_admission_attributes_host_failures_and_refuses_unknown_findings
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    domains = %w[brgen.no oshlo.no stvanger.no]
    assert_equal ["brgen.no"], subject.send(:independently_ready_domains, domains, ["www.oshlo.no: wrong address", "stvanger.no dns.google: DS unavailable"])
    assert_empty subject.send(:independently_ready_domains, domains, ["unknown global failure"])
    assert_equal domains, subject.send(:independently_ready_domains, domains, [])
  end

  def test_partial_certificate_aliases_do_not_touch_blocked_owners
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:pinned_mirror_bytes) { |_| "fixture" }
    subject.define_singleton_method(:relayd_keypair_names) { |_| %w[ready.no ai.ready.no late.no www.late.no] }
    calls = []
    subject.define_singleton_method(:ensure_certificate_link!) { |name, owner| calls << [name, owner] }
    subject.send(:ensure_relayd_keypair_links!, { "ready.no" => ["ai.ready.no"], "late.no" => ["www.late.no"] }, owners: ["ready.no"])
    assert_equal [["ai.ready.no", "ready.no"]], calls
  end

  def test_manual_redeploy_stops_before_certificates_when_registrar_is_pending
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: host, io: StringIO.new)
    subject.define_singleton_method(:admitted_dns_paths) { [] }
    subject.define_singleton_method(:pinned_mirror_bytes) { |_| "known" }
    subject.define_singleton_method(:mirror_hashes) { |paths| paths.to_h { |path| [path, Digest::SHA256.hexdigest("known")] } }
    subject.define_singleton_method(:verify_public_domains!) { raise Deploy::RailsRelease::Failure, "registrar pending" }
    subject.define_singleton_method(:issue_certificates!) { raise "must not issue" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:prepare_fleet_domains!) }
    previous = ENV["MASTER_DEPLOY_SCHEDULED"]
    ENV["MASTER_DEPLOY_SCHEDULED"] = "1"
    refute subject.send(:manual_fleet?)
  ensure
    ENV["MASTER_DEPLOY_SCHEDULED"] = previous
  end

  def test_manual_preparation_refuses_unresolved_lock_before_dns_or_startup
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    state = "occupied"
    calls = []
    subject.define_singleton_method(:root_script) { |_| state }
    subject.define_singleton_method(:report_apply_lock) { calls << :diagnostics }
    subject.define_singleton_method(:recover_completed_mirror_lock) { calls << :recover; false }
    subject.define_singleton_method(:prepare_fleet_domains!) { calls << :dns }
    subject.define_singleton_method(:review_startup_changes!) { calls << :startup }
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:manual_fleet_preparation!) }
    assert_includes error.message, "before preparation"
    assert_equal [:diagnostics], calls
    calls.clear
    state = "terminal"
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:manual_fleet_preparation!) }
    assert_equal [:recover, :diagnostics], calls
    calls.clear
    state = "absent"
    subject.send(:manual_fleet_preparation!)
    assert_equal [:dns, :startup], calls
  end

  def test_readiness_reports_certificate_blockers_even_when_public_dns_is_pending
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "readiness", state_dir: @root, io: out)
    subject.define_singleton_method(:preflight_apply_lock!) {}
    subject.define_singleton_method(:admitted_dns_paths) { [] }
    subject.define_singleton_method(:mirror_entries) { |_| {} }
    subject.define_singleton_method(:mirror_hashes) { |_| {} }
    subject.define_singleton_method(:fleet_readiness_gates) { |*| [{}, []] }
    subject.define_singleton_method(:verify_public_domains!) do
      raise Deploy::FleetRelease::PublicDnsPending.new([])
    end
    subject.define_singleton_method(:admit_secondary_degradation!) { |_| flunk "readiness must not admit degradation" }
    subject.define_singleton_method(:verify_readiness_certificates!) { |issues| issues << "amber.nu: certificate chain missing or incomplete" }
    subject.define_singleton_method(:verify_relayd_readiness!) { |*| flunk "invalid certificates must block relayd" }
    assert_raises(Deploy::RailsRelease::Failure) { subject.send(:fleet_readiness!, nil) }
    assert_includes out.string, "BLOCKED public DNS admission incomplete"
    assert_includes out.string, "BLOCKED amber.nu: certificate chain missing or incomplete"
    refute_includes out.string, "readiness0: PASS"
  end

  def test_readiness_never_recovers_or_mutates_an_occupied_lease
    subject = Deploy::FleetRelease.new(root: @root, target: "readiness", state_dir: @root, io: StringIO.new)
    calls = []
    subject.define_singleton_method(:root_script) { |_| "terminal" }
    subject.define_singleton_method(:report_apply_lock) { calls << :diagnostics }
    subject.define_singleton_method(:recover_completed_mirror_lock) { flunk "readiness must not remove a lock" }
    subject.define_singleton_method(:admitted_dns_paths) { flunk "readiness must stop before DNS" }
    error = assert_raises(Deploy::RailsRelease::Failure) { subject.send(:fleet_readiness!, nil) }
    assert_includes error.message, "before preparation"
    assert_equal [:diagnostics], calls
  end

  def test_fleet_refuses_production_before_inventory
    fake = host
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, runner: fake, io: StringIO.new)
    assert_raises(Deploy::RailsRelease::Failure) { subject.run }
    assert_empty fake.calls
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end

  def test_production_refusal_precedes_everything
    fake = host
    previous = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    error, = release(fake)
    assert_kind_of Deploy::RailsRelease::Failure, error
    assert_includes error.message, "production host"
  ensure
    ENV["MASTER_PRODUCTION"] = previous
    assert_empty fake.calls
  end

  def test_only_rails_apps_are_released
    error, = release(host, app: "master")
    assert_includes error.message, "not a Rails app release"
  end

  def test_load_and_swap_readings_parse_on_openbsd_and_macos
    assert_equal({ one: 1.8, five: 2.03, fifteen: 2.13 }, Deploy::RailsRelease.loads("1.80 2.03 2.13"))
    assert_equal 7.94, Deploy::RailsRelease.loads("{ 7.94 4.61 3.67 }")[:one]
    assert_equal 352_348, Deploy::RailsRelease.swap_used("total: 1294336 1K-blocks allocated, 352348 used, 941988 available")
    assert_raises(Deploy::RailsRelease::Failure) { Deploy::RailsRelease.loads("") }
  end

  def test_admission_needs_every_average_low_and_swap_steady
    idle = { load: { one: 0.3, five: 0.4, fifteen: 0.5 }, swap: 100 }
    assert Deploy::RailsRelease.quiet?(idle, idle)
    refute Deploy::RailsRelease.quiet?(idle, idle.merge(swap: 101)), "growing swap is pressure"
    refute Deploy::RailsRelease.quiet?(idle, idle.merge(load: { one: 0.3, five: 0.4, fifteen: 1.05 })), "sustained 15-minute pressure refuses"
    refute Deploy::RailsRelease.quiet?(idle, idle.merge(load: { one: 0.3, five: 1.05, fifteen: 0.5 })), "sustained 5-minute pressure refuses"
    assert Deploy::RailsRelease.quiet?(idle, idle.merge(load: { one: 0.6, five: 0.9, fifteen: 0.95 })), "a settling single vCPU is admitted"
    refute Deploy::RailsRelease.quiet?(idle, idle.merge(load: { one: 1.2, five: 0.4, fifteen: 0.5 }))
  end

  def test_admission_reports_all_active_pressure_gates
    before = { load: { one: 1.27, five: 1.33, fifteen: 1.17 }, swap: 803_272 }
    after = { load: { one: 0.83, five: 1.21, fifteen: 1.13 }, swap: 803_148 }
    assert_equal ["five-minute load 1.21 >= 1.0", "fifteen-minute load 1.13 >= 1.0"],
                 Deploy::RailsRelease.pressure(before, after)
    assert_equal ["one-minute load 1.0 >= 1.0", "swap growing by 1 KB"],
                 Deploy::RailsRelease.pressure(before, { load: { one: 1.0, five: 0.9, fifteen: 0.9 }, swap: 803_273 })
  end

  def test_a_held_lock_changes_nothing
    fake = host(LOCK => ["mkdir: File exists", false])
    error, = release(fake)
    assert_includes error.message, "apply lock unavailable"
    assert fake.scripts.any? { |script| script.include?("stat") && script.include?("owner") }
    refute fake.scripts.reject { |script| script.match?(LOCK) }.any? { |script| script.include?("rmdir") || script.include?("rm -f") }
    refute fake.scripts.any? { |s| s.match?(/vm\.loadavg|tar -xzf|rcctl restart/) }
  end

  def test_apply_lock_waits_only_for_explicit_contention
    fake = host(LOCK => [["pub6-apply-busy", true], ["", true]])
    revision, out = release(fake)
    assert_equal "a" * 40, revision
    assert_equal 2, fake.scripts.count { |script| script.match?(LOCK) }
    assert_includes out, "busy; waiting 5s"
  end

  def test_apply_lock_contention_has_a_bound
    fake = host(LOCK => ["pub6-apply-busy", true])
    error, = release(fake)
    assert_includes error.message, "apply lock stayed occupied"
    assert_equal Deploy::RailsRelease::LOCK_ATTEMPTS, fake.scripts.count { |script| script.match?(LOCK) }
    refute fake.scripts.any? { |script| script.include?("vm.loadavg") }
  end

  def test_apply_lock_claim_never_removes_another_owners_directory
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new)
    subject.instance_variable_set(:@lock_owner, "fixture-owner")
    lock = File.join(@root, "apply.lock")
    script = subject.send(:apply_lock_claim_script).gsub(Deploy::RailsRelease::LOCK, lock)
    output, status = Open3.capture2e("/bin/sh", "-ec", script)
    assert status.success?, output
    assert_equal "fixture-owner", File.read(File.join(lock, "owner")).strip
    output, status = Open3.capture2e("/bin/sh", "-ec", script)
    assert status.success?, output
    assert_equal "pub6-apply-busy", output.strip
    assert_equal "fixture-owner", File.read(File.join(lock, "owner")).strip
  end

  def test_read_only_admission_failure_does_not_retain_the_apply_lock
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new)
    subject.instance_variable_set(:@host_lock_active, true)
    subject.define_singleton_method(:remote) { |_| capture("ssh", "fixture") }
    Master::ProcessRunner.stub(:capture, ["connection lost", 255]) do
      assert_equal ["connection lost", false], subject.send(:admission_read, "fixture")
    end
    assert subject.instance_variable_get(:@host_lock_active)
    refute subject.instance_variable_get(:@lock_handed_off)
  end

  def test_a_bundle_vm23_cannot_resolve_never_replaces_the_live_release
    fake = host(/command -v falcon/ => ["Could not find sass-embedded-1.108.2 in locally installed gems (Bundler::GemNotFound)\n", false])
    error, = release(fake)
    assert_includes error.message, "live release untouched"
    assert_includes error.message, "sass-embedded-1.108.2"
    assert fake.scripts.any? { |s| s.include?("rm -rf /home/city/release.new") }
    refute fake.scripts.any? { |s| s.include?("mv app app.prev") || s.include?("rcctl restart") }
    assert fake.scripts.last.include?("rmdir"), "the lock is released"
  end

  def test_the_runnable_check_resolves_every_gem_not_just_the_server
    fake = host
    release(fake)
    check = fake.scripts.find { |s| s.include?("command -v falcon") }
    assert_match(/bundle check .*&& .*command -v falcon/m, check)
  end

  # The generated script, run by a real shell against a private home.
  def run_remote(script, home, stubs = {})
    bin = File.join(home, "bin")
    FileUtils.mkdir_p(bin)
    { "doas" => 'exec "$@"', "chown" => "exit 0" }.merge(stubs).each do |name, body|
      File.write(File.join(bin, name), "#!/bin/sh\n#{body}\n", perm: 0o755)
    end
    env = { "PATH" => "#{bin}:/usr/bin:/bin" }
    Open3.capture2e(env, "/bin/sh", "-c", script.gsub("/home/", "#{home}/").gsub("/usr/local/bin/", "#{bin}/"))
  end

  def remote_subject(app, home)
    subject = Deploy::RailsRelease.new(root: @root, app:, io: StringIO.new)
    subject.instance_variable_set(:@sha, "a" * 40)
    subject.instance_variable_set(:@work, home)
    subject.instance_variable_set(:@upload_dir, home)
    subject.instance_variable_set(:@app, Struct.new(:deploy_root).new("RAILS/#{app}"))
    subject.define_singleton_method(:copy) { |*| nil }
    subject
  end

  def test_a_damaged_archive_stops_before_the_live_contracts_move
    Dir.mktmpdir do |home|
      FileUtils.mkdir_p("#{home}/dev/pub6")
      File.write("#{home}/dev/pub6/live", "serving")
      File.binwrite("#{home}/master.tgz", "not an archive")
      scripts = []
      subject = remote_subject("city", home)
      subject.define_singleton_method(:remote) { |script| scripts << script; "" }
      subject.send(:transfer)
      _, status = run_remote(scripts.last, home)
      refute status.success?, "a failed extract must fail the step"
      assert_equal "serving", File.read("#{home}/dev/pub6/live")
      refute_path_exists "#{home}/dev/pub6.prev"
    end
  end

  def test_a_damaged_archive_never_stages_a_release
    [Deploy::RailsRelease, Deploy::MasterWebRelease].each do |kind|
      Dir.mktmpdir do |home|
        app = kind == Deploy::MasterWebRelease ? "master" : "city"
        FileUtils.mkdir_p("#{home}/#{app}/app")
        %w[app.tgz master.tgz].each { |name| File.binwrite("#{home}/#{name}", "not an archive") }
        script = nil
        subject = remote_subject(app, home)
        staging = kind.instance_method(:stage).bind_call(kind.allocate.tap do |release|
          subject.instance_variables.each { |name| release.instance_variable_set(name, subject.instance_variable_get(name)) }
          release.define_singleton_method(:remote) { |text| script = text }
        end)
        assert_equal script, staging
        _, status = run_remote(script, home)
        refute status.success?, kind.name
        refute_path_exists "#{home}/#{app}/release.new/REVISION"
      end
    end
  end

  # A second path to one SQLite file has a second journal. On 2026-12-17 a
  # rollback replayed a stale one and damaged the live database.
  def with_staged_release
    Dir.mktmpdir do |dir|
      home = File.realpath(dir)
      FileUtils.mkdir_p(%W[#{home}/city/app/storage #{home}/city/__shared #{home}/src/city/storage #{home}/src/__shared])
      File.write("#{home}/city/app/REVISION", "b" * 40)
      File.write("#{home}/city/app/storage/production.sqlite3", "rows")
      File.write("#{home}/city/app/storage/production.sqlite3-wal", "unfinished")
      File.write("#{home}/src/city/REVISION", "a" * 40)
      File.write("#{home}/src/city/storage/.keep", "")
      system("tar", "-czf", "#{home}/app.tgz", "-C", "#{home}/src", "city", "__shared", exception: true)
      subject = remote_subject("city", home)
      script = nil
      subject.define_singleton_method(:remote) { |text| script = text }
      subject.send(:stage)
      script = script.gsub("#{home}/app.tgz", "/upload/app.tgz").gsub("/upload/", "#{home}/")
      output, status = run_remote(script, home)
      assert status.success?, output
      yield home, subject
    end
  end

  def assert_one_storage(home)
    real = Dir["#{home}/city/**/storage"].reject { |path| File.symlink?(path) }
    assert_equal ["#{home}/city/app/storage"], real
    assert_equal 1, File.stat("#{home}/city/app/storage/production.sqlite3").nlink
    assert_equal "unfinished", File.read("#{home}/city/app/storage/production.sqlite3-wal")
  end

  def test_every_shell_shebang_the_mirror_carries_has_a_syntax_check
    fleet = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    ["#!/bin/sh", "#! /bin/sh", "#!/usr/bin/env sh"].each do |line|
      fleet.send(:verify_mirror_syntax!, "OPENBSD/mirror/usr/local/bin/job.sh", "#{line}\necho ok\n")
      assert_raises(Deploy::RailsRelease::Failure) do
        fleet.send(:verify_mirror_syntax!, "OPENBSD/mirror/usr/local/bin/job.sh", "#{line}\nif true\n")
      end
    end
  end

  def test_storage_is_one_directory_through_stage_swap_and_restore
    with_staged_release do |home, subject|
      assert_equal "rows", File.read("#{home}/city/release.new/app/storage/production.sqlite3")
      assert_one_storage(home)
      { swap_script: "a" * 40, restore_script: "b" * 40 }.each do |step, revision|
        output, status = run_remote(subject.send(step), home)
        assert status.success?, output
        assert_equal revision, File.read("#{home}/city/app/REVISION")
        assert_one_storage(home)
      end
    end
  end

  def test_fleet_cutover_moves_the_one_storage_directory_and_back
    with_staged_release do |home, _|
      fleet = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
      fleet.instance_variable_set(:@sha, "a" * 40)
      stage = "#{home}/stage"
      FileUtils.mkdir_p(stage)
      shims = { "rcctl" => "exit 0" }
      marker = "#{stage}/city.intent"
      preflight = fleet.send(:cutover_preflight, "city", "b" * 40, ["city"], "/home/city", stage, "T1")
      activate, undo = fleet.send(:cutover_activation, "city", ["city"], "/home/city", stage, "T1")
      restore = fleet.send(:cutover_restore_snippet, "city", "/home/city", marker, "b" * 40, ["city"], undo)
      dir_id = "dir_id() { ls -di \"$1\" | { read -r id _; echo \"$id\"; }; }\n"
      run = lambda do |steps|
        script = "set -e\nfailed=0\n#{dir_id}#{Array(steps).join("\n")}\ntest \"$failed\" = 0\n"
        output, status = run_remote(script.gsub("/usr/sbin/rcctl", "rcctl"), home, shims)
        assert status.success?, output
      end
      run.call(preflight + activate)
      assert_equal "a" * 40, File.read("#{home}/city/app/REVISION")
      assert_one_storage(home)
      run.call(restore)
      assert_equal "b" * 40, File.read("#{home}/city/app/REVISION")
      assert_one_storage(home)
    end
  end

  def test_the_runnable_check_fails_when_falcon_is_missing
    fake = host
    release(fake)
    check = fake.scripts.find { |s| s.include?("command -v falcon") }
    Dir.mktmpdir do |home|
      FileUtils.mkdir_p("#{home}/city/release.new/app")
      stubs = { "su" => 'while [ "$1" != -c ]; do shift; done; exec /bin/sh -c "$2"',
                "bundle" => '[ "$1" = check ] && exit 0; shift; exec "$@"' }
      refute run_remote(check, home, stubs).last.success?, "no falcon on the path"
      output, status = run_remote(check, home, stubs.merge("falcon" => "exit 0"))
      assert status.success?, output
      assert_includes output, "bin/falcon"
    end
  end

  def test_boot_check_never_loads_a_schema_into_an_inherited_database
    before = ENV["DATABASE_URL"]
    ENV["DATABASE_URL"] = "sqlite3:/elsewhere"
    environments = []
    subject = Deploy::RailsRelease.new(root: @root, app: "city", io: StringIO.new,
                                       runner: ->(*, env: {}, **) { environments << env; ["", true] })
    subject.define_singleton_method(:app_dir) { "/nonexistent" }
    subject.define_singleton_method(:spawn_boot_server) { |env, _| environments << env; 0 }
    subject.define_singleton_method(:probe_boot_server) { |*| nil }
    subject.define_singleton_method(:stop_boot_server) { |*| nil }
    subject.send(:boot_check)
    assert_equal 2, environments.size
    environments.each { |env| assert_equal [true, nil], [env.key?("DATABASE_URL"), env["DATABASE_URL"]] }
  ensure
    ENV["DATABASE_URL"] = before
  end

  def test_sqlite_seed_and_test_inputs_do_not_select_production_storage
    inputs = { "AFFILIATE_CATALOGUE_DB_DIR" => "/fixture/catalogue", "TEST_DB_ID" => "-isolated" }
    previous = inputs.keys.to_h { |key| [key, ENV[key]] }
    ENV.update(inputs)

    %w[amber brgen bsdports].each do |app|
      path = File.expand_path("../../RAILS/#{app}/config/database.yml", __dir__)
      config = YAML.safe_load(ERB.new(File.read(path)).result, aliases: true)
      %w[primary cache queue cable].each do |role|
        suffix = role == "primary" ? "" : "_#{role}"
        production = config.fetch("production").fetch(role)
        development = config.fetch("development").fetch(role)
        isolated = config.fetch("test").fetch(role)

        assert_equal "sqlite3", production.fetch("adapter"), "#{app} #{role}"
        assert_equal "storage/production#{suffix}.sqlite3", production.fetch("database"), "#{app} #{role}"
        assert_equal "storage/development#{suffix}.sqlite3", development.fetch("database"), "#{app} #{role}"
        root = app == "bsdports" ? "storage" : inputs.fetch("AFFILIATE_CATALOGUE_DB_DIR")
        assert_equal "#{root}/test#{suffix}-isolated.sqlite3", isolated.fetch("database"), "#{app} #{role}"
      end
    end
  ensure
    ENV.update(previous) if previous
  end

  def test_revision_advance_after_staging_refuses_activation
    fake = host
    subject = Deploy::RailsRelease.new(root: @root, app: "city", runner: fake, io: StringIO.new,
                                       sleeper: ->(_) {}, revision: "a" * 40)
    checks = 0
    subject.define_singleton_method(:pinned_revision) do
      checks += 1
      raise Deploy::RailsRelease::RevisionAdvanced, "main advanced during staging" if checks == 4

      "a" * 40
    end
    subject.define_singleton_method(:build) {}
    subject.define_singleton_method(:boot_check) {}
    subject.define_singleton_method(:admit) {}
    subject.define_singleton_method(:pending_migrations) { [] }
    subject.define_singleton_method(:transfer) {}
    subject.define_singleton_method(:stage) {}
    subject.define_singleton_method(:runnable!) {}
    assert_raises(Deploy::RailsRelease::RevisionAdvanced) { subject.run }
    refute fake.scripts.any? { |script| script.include?("mv app app.prev") || script.include?("rcctl restart") }
    assert_includes fake.scripts.last, "rmdir"
  end

  def test_unconfirmed_application_swap_or_restore_retains_lock
    fake = host(/mv app app.prev/ => ["SSH lost during swap", false])
    error, = release(fake)
    assert_kind_of Deploy::RailsRelease::Failure, error
    refute fake.scripts.reject { |script| script.match?(LOCK) }.any? { |script| script.include?("rmdir /var/run/pub6-apply.lock") || script.include?("rcctl restart") }

    fake = host(/mv app.prev app/ => ["SSH lost during restore", false])
    error, = release(fake, health: [false])
    assert_kind_of Deploy::RailsRelease::Failure, error
    refute fake.scripts.reject { |script| script.match?(LOCK) }.any? { |script| script.include?("rmdir /var/run/pub6-apply.lock") }
  end

  def test_fleet_cannot_report_pass_after_revision_advance
    out = StringIO.new
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: out)
    subject.define_singleton_method(:verify_fleet_postconditions!) {}
    subject.define_singleton_method(:assert_revision!) { raise Deploy::RailsRelease::RevisionAdvanced, "main advanced" }
    assert_raises(Deploy::RailsRelease::RevisionAdvanced) { subject.send(:complete_fleet_release!, ["city"]) }
    refute_includes out.string, "fleet0: PASS"
  end

  def test_a_service_that_fails_to_start_is_rolled_back
    fake = host(/rcctl restart city\z/ => [["city(failed)", false], ["", true]])
    error, out = release(fake)
    assert_includes error.message, "city did not start after the restart; previous release restored"
    swap = fake.scripts.index { |s| s.include?("mv app app.prev") }
    back = fake.scripts.index { |s| s.include?("mv app.prev app") }
    assert swap && back && swap < back
    assert_includes out, "rollback0: city restarted"
    refute fake.scripts.include?("doas rcctl restart city_jobs") && fake.scripts.index("doas rcctl restart city_jobs") < back
  end

  def test_a_busy_box_waits_then_releases
    fake = host(/vm\.loadavg/ => [busy, busy, quiet])
    sha, out = release(fake)
    assert_equal "a" * 40, sha
    assert_includes out, "admission0: waiting"
    assert_equal 3, fake.scripts.grep(/vm\.loadavg/).size
    assert_includes out, "health0: city.no answers"
    restarts = fake.scripts.grep(/rcctl restart/)
    assert_equal ["doas rcctl restart city", "doas rcctl restart city_jobs"], restarts
  end

  def test_a_box_that_stays_busy_is_refused_without_change
    fake = host(/vm\.loadavg/ => [busy])
    error, = release(fake)
    assert_includes error.message, "stayed busy"
    refute fake.calls.any? { |argv| argv.first == "scp" }
  end

  def test_bursts_on_an_idle_processor_do_not_hold_a_release
    line = ->(idle) { [" r b w avm fre\n 2 111 1123M 109M 3474 0 47 3 0 122 138 192 2589 537 16 7 77\n 0 113 1123M 109M 413 0 0 0 0 0 0 14 231 89 #{100 - idle} 0 #{idle}\n", true] }
    _, out = release(host(/vm\.loadavg/ => [busy], /vmstat/ => line.call(94)))
    assert_includes out, "processor 94% idle"
    error, = release(host(/vm\.loadavg/ => [busy], /vmstat/ => line.call(20)))
    assert_includes error.message, "stayed busy"
  end

  def test_failed_health_restores_the_previous_release
    fake = host
    error, out = release(fake, health: [false])
    assert_includes error.message, "previous release restored"
    assert fake.scripts.any? { |s| s.include?("mv app.prev app") }
    assert_includes out, "rollback0"
    refute fake.scripts.include?("doas rcctl restart city_jobs") && fake.scripts.index("doas rcctl restart city_jobs") < fake.scripts.index { |s| s.include?("mv app.prev app") }
  end

  def test_pending_migrations_need_the_explicit_migrate_flag
    error, = release(host, pending: %w[20261209000000_create_rows.rb])
    assert_includes error.message, "rerun with --migrate"
  end

  def test_migrate_backs_up_then_migrates_the_staged_release_before_the_swap
    fake = host(/\.backup/ => ["ok\nMIGRATION_MARKER 0\n", true], /db:migrate:primary/ => ["MIGRATION_MARKER 0\n", true])
    sha, out = release(fake, migrate: true, pending: %w[20261209000000_create_rows.rb])
    assert_equal "a" * 40, sha
    backup = fake.scripts.index { |s| s.include?(".backup") }
    migrate = fake.scripts.index { |s| s.include?("db:migrate:primary") }
    swap = fake.scripts.index { |s| s.include?("mv app app.prev") }
    assert backup && migrate && swap && backup < migrate && migrate < swap
    assert_includes fake.scripts[migrate], "cd /home/city/release.new/app"
    assert_includes fake.scripts[migrate], ". /etc/city.env"
    assert_match(%r{backup0: /home/city/production\.sqlite3\.before-aaaaaaaaaaaa-[a-f0-9]{16} integrity ok}, out)
    assert_includes out, "migrate0: 1 migrations applied"
  end

  def test_a_failed_migration_never_replaces_the_live_release
    fake = host(/\.backup/ => ["ok\nMIGRATION_MARKER 0\n", true], /db:migrate:primary/ => ["bin/rails aborted!\nLoadError: boom\n\tfrom /a.rb:1\nMIGRATION_MARKER 1\n", true])
    error, = release(fake, migrate: true, pending: %w[20261209000000_create_rows.rb])
    assert_includes error.message, "live release files untouched, database may have changed"
    assert_includes error.message, "production.sqlite3.before-aaaaaaaaaaaa"
    assert_includes error.message, "LoadError: boom"
    assert fake.scripts.any? { |s| s.include?("rm -rf /home/city/release.new") }
    refute fake.scripts.any? { |s| s.include?("mv app app.prev") || s.include?("rcctl restart") }
  end

  def test_unconfirmed_migration_retains_stage_and_apply_lock
    fake = host(/\.backup/ => ["ok\nMIGRATION_MARKER 0\n", true], /db:migrate:primary/ => ["SSH lost", false])
    error, = release(fake, migrate: true, pending: %w[20261209000000_create_rows.rb])
    assert_kind_of Deploy::RailsRelease::MigrationUnconfirmed, error
    assert_includes error.message, "apply lock and stage retained"
    refute fake.scripts.reject { |script| script.match?(LOCK) }.any? { |s| s.include?("rm -rf /home/city/release.new") || s.include?("mv app app.prev") ||
                                     s.include?("rmdir /var/run/pub6-apply.lock") || s.include?("rcctl restart") }
  end

  def test_cutover_retains_fleet_lock_if_child_migration_is_unconfirmed
    subject = Deploy::FleetRelease.new(root: @root, target: "all", state_dir: @root, io: StringIO.new)
    subject.define_singleton_method(:assert_revision!) {}
    child = Object.new
    child.define_singleton_method(:migrate_cutover!) { raise Deploy::RailsRelease::MigrationUnconfirmed, "SSH lost" }
    assert_raises(Deploy::RailsRelease::MigrationUnconfirmed) { subject.send(:migrate_cutover_children!, [child]) }
    assert subject.instance_variable_get(:@lock_handed_off)
  end

  def test_a_backup_that_fails_its_integrity_check_stops_before_migrating
    fake = host(/\.backup/ => ["*** in database main ***\nMIGRATION_MARKER 0\n", true])
    error, = release(fake, migrate: true, pending: %w[20261209000000_create_rows.rb])
    assert_includes error.message, "integrity"
    refute fake.scripts.any? { |s| s.include?("db:migrate:primary") || s.include?("mv app app.prev") }
  end

  FACE = %(<meta name="master-runtime" content="preview"><title>face</title>)

  # The MASTER face through the same host steps; health reads the live page.
  def master_release(fake, pages: nil, migrate: false, face: FACE)
    out = StringIO.new
    clock = Time.utc(2026, 12, 9, 22)
    subject = Deploy::MasterWebRelease.new(root: @root, app: "master", io: out, runner: fake, sleeper: ->(_) { clock += 30 },
                                           clock: -> { clock }, migrate:)
    staged = File.join(@root, "work", "staged")
    FileUtils.mkdir_p(File.join(staged, "RAILS", "master"))
    File.write(File.join(staged, "RAILS", "master", "index.html"), face)
    subject.define_singleton_method(:pinned_revision) { "b" * 40 }
    subject.define_singleton_method(:build) { @staged = staged }
    subject.define_singleton_method(:boot_check) { nil }
    live = pages || [FACE.sub("preview", "connected")]
    subject.define_singleton_method(:public_get) { |path| path == "/up" ? [200, "ok"] : [200, live.size > 1 ? live.shift : live.first] }
    [subject.run, out.string]
  rescue Deploy::RailsRelease::Failure => e
    [e, out.string]
  end

  def master_host(overrides = {}) = host({ /rcctl ls on/ => ["master\nsshd\n", true] }.merge(overrides))

  def test_the_master_face_swaps_its_release_tree_and_proves_the_live_page
    fake = master_host
    sha, out = master_release(fake)
    assert_equal "b" * 40, sha
    assert fake.scripts.any? { |s| s.include?("cd /home/master\nrm -rf release.new\n") }
    assert_includes fake.scripts, "doas sh -ec 'cd /home/master && rm -rf app.prev && mv app app.prev && mv release.new app'"
    check = fake.scripts.find { |s| s.include?("command -v falcon") }
    assert_includes check, "cd /home/master/release.new/RAILS/master"
    assert_includes check, "BUNDLE_GEMFILE=/home/master/release.new/RAILS/master/Gemfile BUNDLE_PATH=/home/brgen/.bundle/gems"
    assert_equal ["doas rcctl restart master"], fake.scripts.grep(/rcctl restart/)
    assert_includes out, "health0: ai.city.no answers /up and serves this revision's face"
    refute fake.scripts.any? { |s| s.include?("/home/dev/pub6") }, "the face carries its own MASTER source"
  end

  def test_a_master_face_still_serving_the_old_page_is_rolled_back
    fake = master_host
    error, out = master_release(fake, pages: ["<html>old face</html>"])
    assert_includes error.message, "previous release restored"
    assert_includes fake.scripts, "doas sh -ec 'cd /home/master && rm -rf app.failed && mv app app.failed && mv app.prev app'"
    assert_includes out, "rollback0: master restarted"
  end

STYLED = %(<meta name="master-runtime" content="preview"><style>\nbody { margin: 0 }\n</style><title>face</title>)

# The server injects the tokens and the dot styles after <style>, so the live
# page is the shipped page plus a block. Health still proves it is this
# revision's page: same head, same tail, and the injection between them.
def test_the_master_face_with_injected_styles_is_this_revisions_page
  live = STYLED.sub("preview", "connected").sub("<style>", "<style>\n:root { --paper: #fff }\n.dot { color: red }\n")
  sha, out = master_release(master_host, pages: [live], face: STYLED)
  assert_equal "b" * 40, sha
  assert_includes out, "health0: ai.city.no answers /up and serves this revision's face"
end

def test_a_master_face_from_another_revision_is_not_taken_for_this_one_because_it_has_styles
  other = STYLED.sub("<title>face</title>", "<title>older</title>").sub("preview", "connected").sub("<style>", "<style>\n:root { --paper: #fff }\n")
  error, = master_release(master_host, pages: [other], face: STYLED)
  assert_includes error.message, "previous release restored"
end

  def test_the_master_face_refuses_migrate_before_touching_the_host
    fake = master_host
    error, = master_release(fake, migrate: true)
    assert_includes error.message, "no database"
    assert_empty fake.calls
  end

  def test_a_disabled_service_is_not_started
    fake = host(/rcctl ls on/ => ["sshd\n", true])
    error, = release(fake)
    assert_includes error.message, "operator decision"
    refute fake.scripts.any? { |s| s.include?("mv app app.prev") }
    refute fake.calls.any? { |argv| argv.first == "scp" }, "nothing is sent for a release that cannot start"
  end
end
