# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "open3"
require_relative "../lib/utf8"
require_relative "../checks/installed_targets_check"

# Every OPENBSD check beside the defect it exists to catch.
#
# A check that only ever runs over this checkout and says clean proves nothing: it
# says clean just as well with its body gutted. So each pair here plants the
# shape the check must flag, watches it fail, and runs the committed tree for the
# shape it must not — the house decision of 2026-08-22.
class InstalledTargetsCheckFixtureTest < Minitest::Test
  CHECK = Deploy::InstalledTargetsCheck

  def setup
    @tmp = Dir.mktmpdir("installed-targets")
    CHECK.root = @tmp
  end

  def teardown
    CHECK.root = CHECK::DEFAULT_ROOT
    FileUtils.remove_entry(@tmp)
  end

  def plant(rel, body)
    path = File.join(@tmp, rel)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
  end

  def missing = CHECK.orphans.keys

  # The daily.local shape the check was written for: a guard on a target nothing
  # installs.
  def test_a_cron_target_nothing_installs_is_named
    plant("data/root.crontab", "*/5 * * * * /usr/local/bin/ghost.sh\n")

    assert_equal ["bin/ghost.sh"], missing
  end

  # resource_guard.sh is installed from the tree root and calls its crisis tier by
  # its installed path. A script the repo installs is a referrer like any crontab.
  def test_an_installed_script_naming_a_target_nothing_installs_is_named
    plant("BOOTSTRAP.sh", %(install -m 755 "${SCRIPT_DIR}/guard.sh" /usr/local/bin/guard.sh\n))
    plant("guard.sh", "[ -x /usr/local/bin/crisis.sh ] && /usr/local/bin/crisis.sh\n")

    assert_equal ["bin/crisis.sh"], missing
  end

  def test_an_install_line_provides_its_target
    plant("BOOTSTRAP.sh", <<~SH)
      install -m 755 "${SCRIPT_DIR}/guard.sh" /usr/local/bin/guard.sh
      install -m 755 "${SCRIPT_DIR}/crisis.sh" /usr/local/bin/crisis.sh
    SH
    plant("guard.sh", "/usr/local/bin/crisis.sh\n")
    plant("crisis.sh", "#!/bin/ksh\n")

    assert_empty missing
  end

  # libexec is copied wholesale like bin, and root dot-sources what is in it.
  def test_a_libexec_target_is_measured_and_shipping_it_provides_it
    plant("etc/daily.local", ". /usr/local/libexec/helper.ksh\n")

    assert_equal ["libexec/helper.ksh"], missing

    plant("usr/local/libexec/helper.ksh", "#!/bin/ksh\n")

    assert_empty missing
  end

  def test_a_directory_named_in_prose_is_not_a_target
    plant("etc/daily.local", "# nothing lives in /usr/local/bin/lib/ any more\n")

    assert_empty CHECK.referenced
  end

  def test_the_committed_tree_names_the_crisis_tier_and_provides_it
    CHECK.root = CHECK::DEFAULT_ROOT

    # Named by the guard itself, not by any file that mentions the path: a comment
    # elsewhere naming it would keep the key present with the guard unread.
    assert_includes CHECK.referenced.fetch("bin/emergency_cpu.sh", []), "mirror/usr/local/bin/resource_guard.sh",
                    "resource_guard.sh's crisis path is no longer read, so a missing install would pass"
    assert_includes CHECK.referenced.keys, "libexec/stale_ci_cleanup.ksh"
    assert_empty CHECK.orphans
  end
end

# OPERATOR.sh re-runs on a live box, so each destructive step has to be one a
# second run survives. The check reads the script for four guarantees; these
# hand it the script with one of them broken.
class IdempotencyFixtureTest < Minitest::Test
  OPENBSD = File.expand_path("..", __dir__)
  CHECK = File.join(OPENBSD, "checks", "verify_openbsd_idempotency.rb")
  BACKUP = "backup_directory /var/nsd/zones/master nsd-zones\n"
  DELETE = "rm -rf /var/nsd/etc/*(/) /var/nsd/zones/master/*(/)\n" # scan: intentional — fixture text, never run
  REST = <<~SH
    cp -R "${src}/home" "/var/backups/home"
    bin/rails db:prepare
    rcctl restart ${svc} || rcctl start ${svc}
  SH

  def verdict(body)
    Dir.mktmpdir("idempotency") do |dir|
      path = File.join(dir, "OPERATOR.sh")
      File.write(path, body)
      out, status = Open3.capture2e(RbConfig.ruby, CHECK, path)
      [status.success?, out]
    end
  end

  def test_the_zones_deleted_with_no_backup_is_refused
    ok, out = verdict(DELETE + REST)

    refute ok, "a zone wipe with no backup passed"
    assert_includes out, "nsd backup does not precede destructive delete"
  end

  def test_a_backup_taken_after_the_delete_is_refused
    ok, = verdict(DELETE + BACKUP + REST)

    refute ok, "a backup of zones already deleted passed"
  end

  def test_a_restart_with_no_start_fallback_is_refused
    ok, out = verdict(BACKUP + DELETE + REST.sub(" || rcctl start ${svc}", ""))

    refute ok
    assert_includes out, "missing restart/start fallback"
  end

  def test_the_snippet_with_every_guarantee_passes
    ok, out = verdict(BACKUP + DELETE + REST)

    assert ok, out
  end

  def test_the_committed_operator_script_passes
    out, status = Open3.capture2e(RbConfig.ruby, CHECK)

    assert status.success?, out
  end
end

# Every app deploy calls into RAILS/_deploy.sh. The identity check used to find
# the function by its spelling, which a comment satisfies as well as a definition.
class DeployIdentityFixtureTest < Minitest::Test
  OPENBSD = File.expand_path("..", __dir__)
  load File.join(OPENBSD, "checks", "verify_deploy_identity.rb")

  def missing(body)
    Dir.mktmpdir("identity") do |dir|
      File.write(File.join(dir, "helper.sh"), "need_cmd() { :; }\n")
      library = File.join(dir, "_deploy.sh")
      File.write(library, body)
      shell_functions_missing(library, %w[deploy_tracked_app need_cmd])
    end
  end

  def test_a_function_named_only_in_a_comment_is_missing
    assert_equal %w[deploy_tracked_app need_cmd], missing("# deploy_tracked_app() lives here\n")
  end

  def test_a_function_from_a_sourced_file_counts
    body = %(. "${${(%):-%x}:A:h}/helper.sh"\ndeploy_tracked_app() { :; }\n)

    assert_empty missing(body)
  end

  def test_the_committed_library_defines_every_shared_function
    assert_empty shell_functions_missing(File.join(OPENBSD, "..", "RAILS", "_deploy.sh"), SHARED_FUNCTIONS)
  end

  def test_the_run_fails_on_a_library_that_defines_nothing
    Dir.mktmpdir("identity") do |dir|
      library = File.join(dir, "_deploy.sh")
      File.write(library, "# deploy_tracked_app() lives here\n")
      out, status = Open3.capture2e(RbConfig.ruby, File.join(OPENBSD, "checks", "verify_deploy_identity.rb"), library)

      refute status.success?
      assert_includes out, "defines no deploy_tracked_app"
    end
  end

  def test_native_master_requires_source_not_a_rails_application
    Dir.mktmpdir("native-master") do |dir|
      Deploy::MasterRelease::REQUIRED.each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "fixture")
      end
      assert_empty native_master_source_failures(dir)
      File.delete(File.join(dir, "RAILS/master/config.ru"))
      assert_equal ["missing or symlinked native MASTER source: RAILS/master/config.ru"], native_master_source_failures(dir)
    end
  end

  def test_the_committed_tree_passes
    out, status = Open3.capture2e(RbConfig.ruby, File.join(OPENBSD, "checks", "verify_deploy_identity.rb"))

    assert status.success?, out
  end
end

require_relative "../checks/port_inventory"

# port_inventory handed the fleet with one port moved, so each mirror it reads
# must notice apps.yml and its copy no longer agree.
class PortInventoryFixtureTest < Minitest::Test
  CHECK = Deploy::PortInventoryCheck

  def apps = @apps ||= Deploy::Inventory.new(root: CHECK::ROOT).apps

  # The fleet as apps.yml would describe it after brgen moved to port 40000.
  def moved = apps.map { |app| app.name == "brgen" ? app.dup.tap { |a| a.port = 40_000 } : app }

  def findings(check, fleet, *rest)
    result = Deploy::CheckResult.new
    CHECK.new.send(check, result, fleet, *rest)
    result.failures
  end

  def test_relayd_forwarding_to_the_old_port_fails
    old = apps.find { |app| app.name == "brgen" }.port

    assert_includes findings(:check_relayd_ports, moved),
                    "brgen: relayd.conf forwards to port #{old}, apps.yml says 40000"
  end

  def test_a_smoke_probe_on_the_old_port_fails
    assert_match(/probes port \d{5}, which no app in apps.yml listens on \(line names brgen\)/,
                 findings(:check_smoke_probes, moved).join(" | "))
  end

  # A probe that names one app and another app's port warms the wrong process,
  # and the bare `smoke <app> <port>` form is read as well as the URL form.
  def test_a_probe_naming_one_app_on_another_apps_port_fails
    named, other = apps.first(2)
    Dir.mktmpdir("smoke") do |dir|
      File.write(File.join(dir, "smoke.sh"), <<~SH)
        smoke #{named.name} #{other.port}
        curl -fsS http://127.0.0.1:#{named.port}/up
      SH
      result = Deploy::CheckResult.new
      CHECK.new.send(:check_smoke_probes, result, apps, root: dir, scripts: ["smoke.sh"])

      assert_equal ["smoke.sh:1 probes port #{other.port}, which no app in apps.yml listens on (line names #{named.name})"],
                   result.failures
    end
  end

  def test_operator_app_ports_on_the_old_port_fails
    assert_includes findings(:check_openbsd_ports, moved).join(" | "), "brgen: BOOTSTRAP.sh APP_PORTS"
  end

  def test_two_apps_on_one_port_fail
    clash = apps.first(2).map(&:dup).each { |app| app.port = 40_000 }

    assert_equal ["port collision 40000: #{clash.map(&:name).join(', ')}"], findings(:check_uniques, clash, :port)
  end

  def test_the_committed_tree_passes
    result = CHECK.run

    assert_equal :passed, result.outcome, result.failures.join("\n")
    assert_operator apps.size, :>=, 3
  end
end

# shell_syntax_check parses each script with the interpreter its shebang names.
class ShellSyntaxFixtureTest < Minitest::Test
  CHECK = File.expand_path("../checks/shell_syntax_check.rb", __dir__)

  def scan(files)
    Dir.mktmpdir("shell-syntax") do |root|
      files.each do |rel, body|
        path = File.join(root, "OPENBSD", rel)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, body)
      end
      out, status = Open3.capture2e({ "SHELL_SYNTAX_ROOT" => root }, RbConfig.ruby, CHECK)
      [status.success?, out]
    end
  end

  def test_a_script_that_does_not_parse_fails_and_is_named
    ok, out = scan("bin/broken" => "#!/usr/bin/env zsh\nif [[ -n x ]]; then\n  print hi\n",
                   "fine.sh" => "#!/bin/sh\necho ok\n")

    refute ok
    assert_includes out, "1 of 2 scripts do not parse"
    assert_includes out, "zsh -n OPENBSD/bin/broken"
  end

  # The shebang picks the parser: `set -A` is ksh and a syntax error to nothing
  # else that matters here, so a ksh script must not be read by sh.
  def test_each_script_is_parsed_by_its_own_shebang
    ok, out = scan("mirror/usr/local/bin/warm.sh" => "#!/bin/ksh\nset -A T a b\nfor t in \"${T[@]}\"; do print $t; done\n")

    assert ok, out
    assert_includes out, "1 scripts parse"
  end

  def test_a_tree_with_no_shebangs_is_a_broken_scan
    ok, out = scan("notes.sh" => "echo no shebang\n")

    refute ok
    assert_includes out, "the scan is broken"
  end

  def test_the_committed_tree_parses
    out, status = Open3.capture2e(RbConfig.ruby, CHECK)

    assert status.success?, out
  end
end

class DeploySmokeFixtureTest < Minitest::Test
  OPENBSD = File.expand_path("..", __dir__)
  require File.join(OPENBSD, "checks", "deploy_smoke_check.rb")

  PUBLIC = %w[/up].freeze

  def rc_findings(body)
    failures = []
    check_master_rc(failures, body, PUBLIC)
    failures
  end

  def httpd_findings(body)
    failures = []
    check_httpd(failures, body)
    failures
  end

  ACME_LOCATION = <<~HTTPD.gsub(/^/, "  ")
    location "/.well-known/acme-challenge/*" {
      root "/acme"
      request strip 2
    }
  HTTPD
  HTTPS_REDIRECT = <<~HTTPD.gsub(/^/, "  ")
    location * {
      block return 301 "https://$HTTP_HOST$REQUEST_URI"
    }
  HTTPD

  def httpd_server(*locations) = "server \"*\" {\n  listen on 0.0.0.0 port 80\n#{locations.join}}\n"

  # The HSTS preload list requires port 80 to redirect (operator, 2026-11-26).
  def test_httpd_acme_then_https_redirect_contract_passes
    assert_empty httpd_findings(httpd_server(ACME_LOCATION, HTTPS_REDIRECT))
  end

  def test_httpd_without_the_redirect_or_with_it_ahead_of_acme_is_rejected
    missing = httpd_findings(httpd_server(ACME_LOCATION)).join("\n")
    assert_includes missing, "only the ACME location, then one catch-all redirect"
    assert_includes missing, "the catch-all must be exactly a 301"

    reversed = httpd_findings(httpd_server(HTTPS_REDIRECT, ACME_LOCATION)).join("\n")
    assert_includes reversed, "only the ACME location, then one catch-all redirect"
  end

  def test_httpd_redirect_and_secondary_site_are_rejected
    source = <<~HTTPD
      server "*" {
        listen on 0.0.0.0 port 80
        location "/.well-known/acme-challenge/*" {
          root "/acme"
          request strip 2
        }
        location * {
          block return 301 "https://$HTTP_HOST$REQUEST_URI"
        }
      }
      server "brgen.no" {
        listen on 127.0.0.1 port 6666
        root "/postpro"
      }
    HTTPD

    findings = httpd_findings(source)
    assert_includes findings.join("\\n"), "must have exactly one server block"
    assert_includes findings.join("\\n"), "non-ACME content is forbidden"
  end

  def test_a_warmup_that_needs_a_token_is_refused
    body = %(curl -fsS "http://127.0.0.1:${PORT}/chat/metrics?token=${TOKEN}"\n)
    named = rc_findings(body).join(" | ")

    assert_includes named, "carries a credential"
    assert_includes named, "uses an authenticated metrics route"
    assert_includes named, "no unauthenticated loopback health request"
  end

  def test_a_start_block_with_nothing_to_warm_is_refused
    assert_includes rc_findings("rcctl restart relayd\n"), "rc.d/master: no warmup request to the local port"
  end

  # The query string is the script's own business, which the old check was not:
  # it wanted `chat/message?message=ping` spelled exactly.
  def test_any_credential_free_warmup_through_a_public_path_passes
    body = %(curl -fsS "http://127.0.0.1:${PORT}/up"\ncurl -fsS "http://127.0.0.1:${PORT}/chat/message?message=hello"\n)

    assert_empty rc_findings(body)
  end

  # The line rc.d/master carried: a restart printed the operator token into
  # ~/vps-deploy.log. Placeholders only; no real token belongs in a test.
  def test_a_script_that_prints_a_token_value_is_refused
    ruby = %q(puts t ? "web: #{u}/?token=#{t}" : "web: #{u}") + "\n"
    shell = %(print "web: ${url}/?token=${WEB_TOKEN}"\nlogger -t master "open $url?token=$tok"\n)

    assert_equal ["rc.d/master:1"], TokenEcho.echoes(ruby, "rc.d/master")
    assert_equal ["bin/x:1", "bin/x:2"], TokenEcho.echoes(shell, "bin/x")
  end

  def test_a_request_that_sends_a_token_prints_nothing
    body = %(curl -fsS "http://127.0.0.1:${PORT}/chat/metrics?token=${TOKEN}"\n) +
           %q(middleware.call(env.merge("QUERY_STRING" => "token=#{token}"))) + "\n" +
           %(puts "web: token set, /pair issue for a code"\n)

    assert_empty TokenEcho.echoes(body, "bin/smoke")
  end

  def test_no_tracked_script_prints_a_token_value
    failures = []
    TokenEcho.check(failures, ROOT)
    scripts = TokenEcho.candidates(ROOT)

    assert_empty failures
    assert_operator scripts.size, :>, 100, "the scan read almost nothing, so its silence is not a finding"
    assert_includes scripts, "OPENBSD/mirror/etc/rc.d/master"
  end

  def test_master_smoke_requires_falcon_without_webrick_fallback
    calls = []
    runner = Object.new
    runner.define_singleton_method(:capture) do |args, cwd:, timeout:|
      calls << [args, cwd, timeout]
      args.include?("--rehearse") ? ["bundle unavailable\nfull diagnostics\n", 1] : ["source passed", 0]
    end

    failures = []
    check_master_web(failures, runner:)
    assert_equal [
      [RbConfig.ruby, "RAILS/test/master_web_face_contract_test.rb"],
      [RbConfig.ruby, "RAILS/master/probe.rb", "--rehearse"]
    ], calls.map(&:first)
    assert_equal ["RAILS/master/probe.rb --rehearse: exit 1\nbundle unavailable\nfull diagnostics\n"], failures
  end

  def test_the_legacy_start_block_uses_the_current_runtime_health_route
    failures = []
    check_master_rc(failures)

    assert_empty failures
    assert_equal ["/up"], master_loopback_health_paths
  end

  def test_a_relayd_host_route_that_is_missing_is_named
    relayd = File.read(RELAYD)
    port = YAML.safe_load_file(APPS_YML).dig("apps", "brgen", "port")
    failures = []
    assert_forward(relayd.sub(/^\s*match request header "Host" value "brgen\.no" forward to <brgen>.*$/, ""),
                   failures, "brgen", port, "brgen.no")

    assert_equal ["relayd: missing Host route for brgen.no in brgen"], failures
  end

  def test_the_committed_tree_passes
    out, status = Open3.capture2e(RbConfig.ruby, File.join(OPENBSD, "checks", "deploy_smoke_check.rb"))

    assert status.success?, out
  end
end

class DeployPlaceholderFixtureTest < Minitest::Test
  def test_uppercase_template_tokens_are_detected
    assert_equal ["%APP_NAME%", "%APP_PORT%"],
                 template_placeholders("APP_NAME=%APP_NAME%\nAPP_PORT=%APP_PORT%\n")
  end

  def test_literal_percent_signs_are_not_template_placeholders
    assert_empty template_placeholders("printf '%s' 100% ready\nURL=/path/%20value\n")
  end
end
