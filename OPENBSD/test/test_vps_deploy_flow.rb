# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "open3"
require "shellwords"

# The sequence around the services: the pinned SHA, the preflight, the snapshot,
# the restore and the order. bin/vps-deploy cannot run here (it deploys), so each
# test runs one block of its source in zsh with doas, curl and sleep stubbed and a
# throwaway git remote standing in for github. Nothing reaches vm23.
class VpsDeployFlowTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  SOURCE = File.read(File.join(ROOT, "OPENBSD", "bin", "vps-deploy"), encoding: "UTF-8")
  MASTER_SH = File.read(File.join(ROOT, "OPENBSD", "bin", "vps_deploy_master.sh"), encoding: "UTF-8")
  PIN_BLOCK = SOURCE[/^deploy_refuse\(\).*?^fi$/m]
  FINISH_BLOCK = SOURCE[/^deploy_stage=start$.*?^trap 'exit 143' TERM$/m]
  # The sequence's own inventory read sits at a two-space indent inside the
  # target dispatch, after the pin; the restore-order hint arrays near the top
  # of the file are flush-left `DEPLOY_ALL=` lines that must not be captured
  # here, or the block would drag the durable receipt gate and the lock
  # setup into a harness that stubs neither.
  ORDER_BLOCK = SOURCE[/^  DEPLOY_ALL=\(.*?^choose_deploy_order\(\) \{.*?^\}$/m]
  # The script runs as root and does git as DEPLOY_USER through su; it records
  # stages, logs and retries through its own helpers. The blocks above call them,
  # so they come from the same source rather than being stubbed. Without its own
  # `log`, zsh falls through to its `log` builtin and every call errors.
  DEPLOY_USER_LINES = SOURCE[/^DEPLOY_USER=.*\n^DEPLOY_HOME=.*$/]
  # The production checkout is pinned only after workstation preflight. The
  # deployer never detaches it for a repository scan.
  # write_deploy_run_receipt is a no-op in the harness (no VPS_DEPLOY_RUN_ID),
  # but set_stage calls it, so the real definition must be present. The finish
  # block's failure path calls restore_started, which needs stop_origin and
  # wait_up; all three come from the same source, never from a stub.
  HELPER_NAMES = %w[run_as_deploy_user git_as_deploy_user log_ts log set_stage retry admin_service_retry write_deploy_run_receipt restore_started stop_origin wait_up].freeze
  HELPERS = HELPER_NAMES.to_h { |name| [name, SOURCE[/^#{name}\(\) \{.*?^\}$/m]] }
  HELPER_SOURCE = HELPERS.values.join("\n")
  # su stands in for root changing to the deploy user: it refuses any other user
  # or shape, then runs the snippet as this test's user.
  SU_STUB = <<~'ZSH'
    su() {
      [[ $# == 5 && $1 == -s && $2 == /bin/sh && -n $3 && $3 == "$DEPLOY_USER" && $4 == -c ]] \
        || { print -u2 "su stub: unexpected su $*"; return 1 }
      /bin/sh -c "$5"
    }
  ZSH

  def zsh(script)
    out, status = Open3.capture2e("zsh", "-c", script)
    [out, status.exitstatus]
  end

  # the pin and the preflight

  # A bare "github", a box checkout one commit behind it, and a stub preflight in the
  # box tree that passes unless the commit under test carries a file named BOOM.
  def with_box
    Dir.mktmpdir do |dir|
      git = ->(*a, chdir: dir) { Open3.capture2e("git", "-c", "user.email=t@t", "-c", "user.name=t", *a, chdir: chdir).first.strip }
      git.call("init", "-q", "--bare", "-b", "main", "origin.git")
      git.call("clone", "-q", "origin.git", "work")
      work = File.join(dir, "work")
      FileUtils.mkdir_p(File.join(work, "OPENBSD/lib"))
      FileUtils.mkdir_p(File.join(work, "MASTER/lib/operator"))
      FileUtils.cp(File.join(ROOT, "OPENBSD/lib/ruby_select.sh"), File.join(work, "OPENBSD/lib/"))
      File.write(File.join(work, "MASTER/lib/operator/canary.rb"),
                 "exit(File.exist?(File.join(File.expand_path('../../..', __dir__), 'BOOM')) ? 1 : 0)\n")
      File.write(File.join(work, "a"), "1")
      git.call("add", "-A", chdir: work)
      git.call("commit", "-qm", "one", chdir: work)
      git.call("push", "-q", "origin", "HEAD:main", chdir: work)
      git.call("clone", "-q", "origin.git", "box")
      yield dir, File.join(dir, "box"), work, git
    end
  end

  def push_commit(work, git, name, body = "x")
    File.write(File.join(work, name), body)
    git.call("add", "-A", chdir: work)
    git.call("commit", "-qm", name, chdir: work)
    git.call("push", "-q", "origin", "HEAD:main", chdir: work)
    git.call("rev-parse", "HEAD", chdir: work)
  end

  def run_pin(box, env = {})
    exports = env.map { |k, v| "export #{k}=#{v}" }.join("\n")
    zsh(<<~ZSH)
      repo=#{box}; lock_owner=1; deploy_stage=start; app=all
      # The real script sources OPENBSD/lib/ruby_select.sh before the pin; the
      # harness runs the pin block alone, so it names the interpreter itself.
      RUBY=#{RbConfig.ruby.shellescape}
      unset VPS_DEPLOY_USER VPS_DEPLOY_HOME
      #{DEPLOY_USER_LINES}
      #{HELPER_SOURCE}
      #{SU_STUB}
      admin_service() { print "amber brgen master sshd"; }
      #{exports}
      #{PIN_BLOCK}
      print "SHA=$VPS_DEPLOY_SHA"; print "STARTED=$VPS_DEPLOY_STARTED"
    ZSH
  end

  def test_the_pin_block_is_present
    refute_nil PIN_BLOCK, "the pin and preflight block is gone, the scan broke, or the block did"
    refute_nil DEPLOY_USER_LINES, "DEPLOY_USER and DEPLOY_HOME are no longer set where the harness reads them"
    HELPERS.each { |name, body| refute_nil body, "#{name}() is gone from vps-deploy" }
    refute_nil ORDER_BLOCK, "the sequence's inventory read and choose_deploy_order drifted; the order harness lost its block"
  end

  def test_git_in_the_pin_runs_as_the_deploy_user
    with_box do |_dir, box, work, git|
      tip = push_commit(work, git, "two")
      out, status = run_pin(box, VPS_DEPLOY_PREFLIGHT_SHA: tip)
      assert_equal 0, status, out
      assert_includes out, "git as dev)"
      refute_includes out, "su stub: unexpected"
    end
  end

  def test_missing_workstation_preflight_refuses_before_checkout_or_service_snapshot
    with_box do |_dir, box, work, git|
      before = git.call("rev-parse", "HEAD", chdir: box)
      tip = push_commit(work, git, "two")
      out, status = run_pin(box)
      assert_equal 1, status
      assert_includes out, "no workstation preflight attestation"
      assert_includes out, "Nothing was stopped"
      assert_equal before, git.call("rev-parse", "HEAD", chdir: box)
      refute_includes out, "STARTED="
      refute_includes out, "preflight on #{tip}"
    end
  end

  def test_vm23_never_runs_repository_scans_or_detaches_the_checkout
    refute_includes SOURCE, "preflight-boot"
    refute_includes SOURCE, 'canary.rb" --no-rehearse'
    refute_includes SOURCE, "git_as_deploy_user switch -q --detach"
    assert_includes SOURCE, "vm23 will not run repository scans or boot checks"
  end

  def test_an_attested_preflight_must_name_the_sha_that_will_deploy
    with_box do |_dir, box, work, git|
      tip = push_commit(work, git, "two")
      out, status = run_pin(box, VPS_DEPLOY_PREFLIGHT_SHA: "0" * 40)
      assert_equal 1, status
      assert_includes out, "preflight ran on #{'0' * 40} but this run would deploy #{tip}"
      out, status = run_pin(box, VPS_DEPLOY_PREFLIGHT_SHA: tip)
      assert_equal 0, status, out
      assert_includes out, "workstation preflight passed"
      refute_includes out, "preflight on #{tip} (syntax"
    end
  end

  def test_an_explicit_sha_is_deployed_not_whatever_main_is_by_then
    with_box do |_dir, box, work, git|
      middle = push_commit(work, git, "two")
      push_commit(work, git, "three")
      out, status = run_pin(box, VPS_DEPLOY_SHA: middle, VPS_DEPLOY_PREFLIGHT_SHA: middle)
      assert_equal 0, status, out
      assert_equal middle, git.call("rev-parse", "HEAD", chdir: box)
    end
  end

  def test_preflight_cannot_be_bypassed_by_recovery_flags
    with_box do |_dir, box, work, git|
      push_commit(work, git, "BOOM")
      [{}, { I_UNDERSTAND_FAST_DEPLOY: "1" }].each do |flags|
        out, status = run_pin(box, **flags.merge(VPS_DEPLOY_SKIP_PREFLIGHT: "1"))
        assert_equal 1, status
        assert_includes out, "no workstation preflight attestation"
      end
    end
  end

  def test_native_master_migration_refuses_before_shared_checkout_changes
    with_box do |_dir, box, work, git|
      before = git.call("rev-parse", "HEAD", chdir: box)
      FileUtils.mkdir_p(File.join(work, "RAILS/master"))
      tip = push_commit(work, git, "RAILS/master/config.ru", "run app")
      out, status = run_pin(box, VPS_DEPLOY_SHA: tip, VPS_DEPLOY_PREFLIGHT_SHA: tip)

      assert_equal 1, status
      assert_includes out, "native MASTER web migration and rollback not verified"
      assert_equal before, git.call("rev-parse", "HEAD", chdir: box)
      refute_includes out, "STARTED="
    end
  end

  def test_pin_must_be_reachable_from_origin_main
    with_box do |_dir, box, _work, git|
      before = git.call("rev-parse", "HEAD", chdir: box)
      File.write(File.join(box, "local-only"), "not published")
      git.call("add", "-A", chdir: box)
      git.call("commit", "-qm", "local-only", chdir: box)
      tip = git.call("rev-parse", "HEAD", chdir: box)
      git.call("reset", "--hard", before, chdir: box)
      out, status = run_pin(box, VPS_DEPLOY_SHA: tip, VPS_DEPLOY_PREFLIGHT_SHA: tip)

      assert_equal 1, status
      assert_includes out, "not reachable from fetched origin/main"
      assert_equal before, git.call("rev-parse", "HEAD", chdir: box)
    end
  end

  def test_a_sha_that_is_not_a_fast_forward_is_refused
    with_box do |_dir, box, work, git|
      first = git.call("rev-parse", "HEAD", chdir: work)
      push_commit(work, git, "two")
      git.call("pull", "-q", chdir: box)
      out, status = run_pin(box, VPS_DEPLOY_SHA: first, VPS_DEPLOY_PREFLIGHT_SHA: first)
      assert_equal 1, status
      assert_includes out, "not a fast-forward"
    end
  end

  def test_later_steps_check_the_pin_and_never_pull
    refute_match(/git -C "\$repo" pull/, SOURCE)
    assert_match(/rev-parse HEAD\) == "\$VPS_DEPLOY_SHA"/, SOURCE)
    assert_includes MASTER_SH, '[ "$head" = "$VPS_DEPLOY_SHA" ]'
    refute_includes SOURCE, "pulls origin/main"
    refute_includes MASTER_SH, "git pull"
    assert_includes SOURCE, "unset VPS_DEPLOY_ADMITTED_SHA"
    clear_token = SOURCE.index("unset VPS_DEPLOY_ADMITTED_SHA")
    pin = SOURCE.index('pin=$(git_as_deploy_user rev-parse')
    parent = SOURCE.index("if [[ $deploy_target_kind == all || $deploy_target_kind == group ]]; then")
    admission = SOURCE.index("  ensure_host_admission", parent)
    child = SOURCE.index('zsh "$0" "$one"', parent)

    refute_nil clear_token
    refute_nil pin
    refute_nil admission
    refute_nil child
    assert_operator clear_token, :<, pin, "caller-supplied admission must be cleared before pinning"
    assert_operator pin, :<, admission, "the SHA must be pinned before host admission"
    assert_operator admission, :<, child, "the parent must admit once before starting child deploys"
    assert_includes SOURCE, "VPS_DEPLOY_ADMITTED_SHA=$pin"
    assert_operator SOURCE.index("deploy_refuse()"), :<, SOURCE.index(ORDER_BLOCK), "the pin comes before any deploy"
  end

  # the restore

  # State lives in files: <dir>/up/<svc> exists when the service runs. `restart`
  # appends to <dir>/log and brings the service up after <delay> /up polls.
  def restore_run(dir, down:, started: "amber brgen bsdports master sshd", body: "exit 1", never: [], shed: nil)
    FileUtils.mkdir_p(File.join(dir, "up"))
    started.split.each { |svc| FileUtils.touch(File.join(dir, "up", svc)) unless down.include?(svc) }
    File.write(File.join(dir, "shed"), "#{shed}\n") if shed
    script = <<~ZSH
      app=all; repo=#{dir}; deploy_log=#{dir}/deploy.log; deploy_flag=#{dir}/.flag; lock_owner=1
      export VPS_DEPLOY_STARTED="#{started}" VPS_DEPLOY_POLL=1 VPS_DEPLOY_RESTORE_WAIT=3 VPS_DEPLOY_SHED_FILE=#{dir}/shed
      release_deploy_lock() { print released; }
      sleep() { :; }
      #{HELPER_SOURCE}
      admin_service() { doas rcctl "$@"; }
      doas() {
        [[ $1 == rcctl ]] || return 0
        case $2 in
          check) [[ -e #{dir}/up/$3 ]] ;;
          restart)
            print "restart $3" >> #{dir}/log
            [[ " #{never.join(' ')} " == *" $3 "* ]] && return 0
            # a ported service answers /up only on its second poll, like a booting Falcon
            if [[ -n ${deploy_ports[$3]:-} ]]; then touch #{dir}/pend_$3; else touch #{dir}/up/$3; fi
            return 0 ;;
        esac
      }
      curl() {
        local port=${${@[-1]##*:}%%/*} s
        for s in amber brgen bsdports master; do
          [[ $deploy_ports[$s] == $port ]] || continue
          [[ -e #{dir}/up/$s ]] && return 0
          [[ -e #{dir}/pend_$s ]] || return 1
          [[ -e #{dir}/polled_$s ]] || { touch #{dir}/polled_$s; return 1 }
          touch #{dir}/up/$s; print "up $s" >> #{dir}/log; return 0
        done
        return 1
      }
      typeset -A deploy_ports; deploy_ports=(master 41004 brgen 41001 amber 41002 bsdports 41003)
      load_deploy_ports() { return 0 }
      #{FINISH_BLOCK}
      #{body}
    ZSH
    out, status = zsh(script)
    [out, status, File.exist?(File.join(dir, "log")) ? File.read(File.join(dir, "log")).lines.map(&:strip) : []]
  end

  def test_a_halted_pass_restores_every_missing_service_one_at_a_time_in_serving_order
    Dir.mktmpdir do |dir|
      out, status, log = restore_run(dir, down: %w[master amber bsdports], body: "deploy_stage=all:master; halted_app=master; exit 1")
      assert_equal 1, status, "the failing exit status must survive the restore"
      assert_equal ["restart amber", "up amber", "restart bsdports", "up bsdports", "restart master", "up master"], log,
                   "serving order; each answers /up before the next is started; brgen was up"
      assert_includes out, "restore amber ok"
      assert_includes out, "restore master (stopped by this deploy)"
      assert_includes out, "all FAILED at stage \"all:master\""
      assert_includes out, "released"
      refute_includes out, "STILL DOWN"
    end
  end

  def test_a_service_that_never_answers_is_reported_and_does_not_stop_the_others
    Dir.mktmpdir do |dir|
      out, status, log = restore_run(dir, down: %w[brgen amber], never: %w[brgen])
      assert_equal 1, status
      assert_includes out, "restore brgen FAILED"
      assert_includes out, "STILL DOWN after restore: brgen"
      assert_includes out, "restore amber ok"
      assert_equal 2, log.count("restart brgen"), "one retry, then it is given up on"
      assert_includes log, "up amber"
      assert_includes out, "production is NOT fully restored"
    end
  end

  def test_shed_services_are_counted_apart_from_the_deploys_own_stops
    Dir.mktmpdir do |dir|
      out, = restore_run(dir, down: %w[amber bsdports brgen], shed: "bsdports", body: "own_stops+=(brgen); exit 1")
      assert_includes out, "restore brgen (stopped by this deploy)"
      assert_includes out, "restore bsdports (shed by resource_guard)"
      assert_includes out, "restore amber (down for another reason"
    end
  end

  def test_nothing_is_restored_when_everything_that_was_started_is_still_up
    Dir.mktmpdir do |dir|
      out, status, log = restore_run(dir, down: [])
      assert_equal 1, status
      assert_empty log
      refute_includes out, "restore "
    end
  end

  def test_a_clean_exit_restores_nothing_and_a_child_never_restores
    Dir.mktmpdir do |dir|
      _out, status, log = restore_run(dir, down: %w[amber], body: "exit 0")
      assert_equal 0, status
      assert_empty log
      _out, status, log = restore_run(dir, down: %w[amber], body: "lock_owner=0; exit 1")
      assert_equal 1, status
      assert_empty log, "only the process that owns the lock restores"
    end
  end

  def test_the_lock_is_released_whichever_way_the_run_ends
    Dir.mktmpdir do |dir|
      %w[exit\ 1 kill\ -TERM\ $$;\ sleep\ 5].each do |body|
        out, = restore_run(dir, down: [], body: body)
        assert_includes out, "released", body
      end
    end
  end

  def test_finish_trap_has_no_preflight_checkout_recovery_state
    finish = SOURCE[/^finish\(\) \{.*?^\}/m]
    refute_nil finish
    refute_includes SOURCE, "preflight_active"
    refute_includes SOURCE, "restore_preflight_checkout"
    assert_includes finish, "release_deploy_lock"
  end

  def test_master_deployer_requires_pinned_parent_admission
    assert_includes MASTER_SH, 'VPS_DEPLOY_SHA:-'
    assert_includes MASTER_SH, 'VPS_DEPLOY_ADMITTED_SHA:-'
    assert_includes MASTER_SH, 'VPS_DEPLOY_PREFLIGHT_SHA:-'
    refute_includes MASTER_SH, "git pull"
    refute_includes MASTER_SH, "--from-laptop"
  end

  # the order

  def order_run(dir, avail:, apps_up: true, started: "brgen mrdamascy amber bsdports master")
    File.write(File.join(dir, "guard.log"), "2026-10-12T06:30:02Z load=1.0 mem_avail=#{avail}% shed=0 deploy=0\n") if avail
    zsh(<<~ZSH)
      repo=#{dir}; RUBY=#{RbConfig.ruby}; VPS_DEPLOY_GUARD_LOG=#{dir}/guard.log; VPS_DEPLOY_STARTED="#{started}"
      VPS_DEPLOY_POLL=1
      typeset -A deploy_ports; deploy_ports=(master 41004 brgen 41001 amber 41002 bsdports 41003)
      deploy_ports[mrdamascy]=#{41_005}
      load_deploy_ports() { return 0 }
      wait_up() { #{apps_up ? 'return 0' : 'return 1'} }
      # The block reads the pinned checkout's inventory; this harness has none,
      # so it stands in with the order apps.yml produces today.
      inventory_names() {
        [[ $1 == all ]] || { print "brgen mrdamascy amber bsdports"; return 0 }
        [[ ${2:-0} == 1 ]] && { print "brgen mrdamascy amber bsdports master"; return 0 }
        print "master brgen mrdamascy amber bsdports"
      }
      deploy_refuse() { print -u2 "refused: $1"; exit 1 }
      typeset -a deploy_order
      #{ORDER_BLOCK}
      choose_deploy_order
      print "ORDER=${deploy_order}"
    ZSH
  end

  def test_master_leads_only_when_every_app_is_up_and_memory_allows
    Dir.mktmpdir do |dir|
      out, = order_run(dir, avail: 14)
      assert_includes out, "ORDER=master brgen mrdamascy amber bsdports"

      out, = order_run(dir, avail: 8)
      assert_includes out, "ORDER=brgen mrdamascy amber bsdports master"
      assert_includes out, "memory availability 8% is under 10%"

      out, = order_run(dir, avail: 14, apps_up: false)
      assert_includes out, "ORDER=brgen mrdamascy amber bsdports master"
      assert_includes out, "is not answering /up"
    end
  end

  # A stopped Rails app is the public outage: it goes before MASTER, so a MASTER
  # failure can no longer hold every site down (vm23, 2026-11-25).
  def test_a_stopped_rails_app_puts_master_last
    Dir.mktmpdir do |dir|
      out, = order_run(dir, avail: 14, started: "master")
      assert_includes out, "ORDER=brgen mrdamascy amber bsdports master"
      assert_includes out, "brgen is not running"
    end
  end

  def test_unreadable_memory_is_not_a_licence_to_put_master_first
    Dir.mktmpdir do |dir|
      out, = order_run(dir, avail: nil)
      assert_includes out, "ORDER=brgen mrdamascy amber bsdports master"
      assert_includes out, "unreadable"
    end
  end

  # Admission waits out a busy host instead of refusing at once (vm23,
  # 2026-11-25): a load over 2.0 that falls is admitted; one that never falls
  # is refused when the wait is spent. sleep is stubbed, so no time passes.
  LOAD_GATE = SOURCE[/^read_load_five\(\) \{.*?^\}\n.*?^admit_load_five\(\) \{.*?^\}/m]

  # The gate reads the load in a subshell, so the fake counts in a file.
  def load_gate_run(loads, wait:)
    counter = File.join(Dir.mktmpdir, "n")

    zsh(<<~ZSH)
      RUBY=#{RbConfig.ruby}; VPS_DEPLOY_ADMISSION_WAIT=#{wait}
      loads=(#{loads.join(" ")}); print 0 > #{counter}
      fake_sysctl() {
        local i=$(( $(<#{counter}) + 1 )); print $i > #{counter}
        print -r -- "{ 0.10 ${loads[$i]} 0.10 }"
      }
      VPS_DEPLOY_SYSCTL=fake_sysctl

      sleep() { : }
      log() { print -r -- "$*" }
      deploy_refuse() { print -u2 "refused: $1"; exit 1 }
      #{LOAD_GATE}
      admit_load_five
    ZSH
  end

  def test_admission_waits_for_a_busy_host_to_calm
    refute_nil LOAD_GATE, "the load gate functions are missing"
    out, status = load_gate_run(%w[3.50 2.40 1.20], wait: 900)
    assert_equal 0, status, out
    assert_includes out, "waiting for it to fall below 2.0"
    assert_match(/^1\.20$/, out)
  end

  def test_admission_refuses_when_the_wait_is_spent
    out, status = load_gate_run(%w[3.50 3.40 3.30], wait: 60)
    refute_equal 0, status
    assert_includes out, "is not below 2.0 after waiting 60s"
  end

  # the rest of the sequence

  def test_heavy_builds_are_not_part_of_the_remote_deploy_flow
    assert_includes SOURCE, "ensure_host_admission"
    assert_includes SOURCE, ".pub5-build-sha"
    refute_includes SOURCE, "rails_assets_precompile_as_app"
    refute_includes SOURCE, "ci-run.ksh"
    refute_includes SOURCE, "ensure_smart_turn_assets"
    assert_includes SOURCE, 'FLOW_APP="$app" MASTER_STRICT=deploy CHECK_AUTOFIX=0 "$RUBY"'
    assert_includes SOURCE, 'FLOW_APP="$app" MASTER_STRICT=deploy CHECK_AUTOFIX=0 CHECK_REQUIRE_LIVE=1 "$RUBY" "$repo/MASTER/checks/runner.rb" flow_journey'
  end

  def test_settle_boots_waits_only_for_running_services
    Dir.mktmpdir do |dir|
      out, status = zsh(<<~ZSH)
        repo=#{dir}; export VPS_DEPLOY_STARTED="brgen amber sshd"
        typeset -A deploy_ports; deploy_ports=(brgen 41001 amber 41002)
        load_deploy_ports() { return 0 }
        admin_service() { doas rcctl "$@"; }
        doas() { [[ $3 == brgen ]] }
        wait_up() { print "waited $1 $2"; return 0 }
        #{SOURCE[/^settle_boots\(\) \{.*?^\}$/m]}
        settle_boots
      ZSH
      assert_equal 0, status
      assert_includes out, "waited 41001"
      refute_includes out, "waited 41002", "a service that is down is not booting"
    end
  end
end
