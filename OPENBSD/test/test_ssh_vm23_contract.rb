# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class SshVm23ContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  SOURCE = File.read(File.join(ROOT, "OPENBSD/lib/ssh_vm23.sh"))

  def test_tmux_session_name_and_command_are_quoted
    assert_includes SOURCE, 'typeset quoted_session=${(q)session}'
    assert_includes SOURCE, '${(q)cmd}'
    assert_includes SOURCE, 'tmux has-session -t ${quoted_session}'
    assert_includes SOURCE, 'then exit 75; fi'
    refute_includes SOURCE, "tmux kill-session"
  end

  def test_strict_ssh_identity_and_keepalives
    %w[BatchMode=yes StrictHostKeyChecking=yes IdentitiesOnly=yes ServerAliveInterval=15 ServerAliveCountMax=8].each do |option|
      assert_includes SOURCE, option
    end
    refute_includes SOURCE, "StrictHostKeyChecking=accept-new"
    assert_includes SOURCE, '[[ -f $SSH_KEY && -r $SSH_KEY ]]'
    assert_includes SOURCE, '-i "$SSH_KEY"'
  end

  def test_repo_root_resolves_above_openbsd_lib
    assert_includes SOURCE, 'SSH_VM23_REPO_ROOT=${SSH_VM23_SOURCE:h:h:h}'
    refute_includes SOURCE, 'SSH_VM23_REPO_ROOT=${SSH_VM23_SOURCE:h:h}'
  end

  def test_missing_legacy_preflight_refuses_instead_of_bypassing
    assert_includes SOURCE, '[[ -x $SSH_VM23_OPERATOR ]]'
    assert_includes SOURCE, "no SSH was opened"
    assert_includes SOURCE, 'vm23_rtfm "$*" || return $?'
    assert_operator SOURCE.index('vm23_rtfm "$*" || return $?'), :<, SOURCE.index('ssh "${VM23_SSH_OPTS[@]}"')
  end

  def test_local_release_plan_reads_canonical_endpoint_and_identity
    authority = YAML.safe_load_file(File.join(ROOT, "OPENBSD/data/operator.yml"))
    plan = File.read(File.join(ROOT, "MASTER/lib/master/release_plan.rb"))

    assert_equal "dev@brgen.no", authority.dig("meta", "vps")
    assert_equal "~/.ssh/id_ed25519_brgen", authority.dig("meta", "ssh_identity_file")
    assert_includes plan, 'config.fetch("meta").fetch("vps")'
    assert_includes plan, 'config.fetch("meta").fetch("ssh_identity_file")'
    assert_includes plan, "no SSH, builds or production changes"
  end
end
