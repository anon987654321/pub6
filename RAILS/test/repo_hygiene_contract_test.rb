# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "yaml"

# What the repository may and may not hold, as distinct from what the checks
# measure. These assertions share no subject with the check registry: they are
# about scripts reaching for a utility OpenBSD lacks, key material and a
# knowledge corpus that must never be tracked, zone files that must be
# generated rather than hand-edited, and partials duplicated per app.
#
# They sat in deploy_checks_contract_test.rb until that file crossed its length
# ceiling, and the ceiling was right about the shape: one file was answering
# two questions.
class RepoHygieneContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  REPO_ROOT = File.expand_path("../..", __dir__)

  # Rails schema files create their tables with `force: :cascade`, so
  # `db:schema:load:queue` drops every table and recreates it empty. Running it
  # on every deploy — which _database.sh did until 2026-08-13 — discards every
  # enqueued background job as a side effect of deploying. brgen was carrying
  # 1670 and had 0 an hour later.
  #
  # It read as harmless because no Solid Queue worker runs on this box, so
  # nothing was going to execute them. That is an argument for fixing it before
  # a worker exists, not after: the first deploy with one would throw away the
  # password-reset emails enqueued while it was running.
  # OpenBSD ships neither lockf(1) nor flock(1) — both are FreeBSD/Linux
  # utilities. `command -v lockf` on vm23 prints nothing.
  #
  # vps_master_scan.sh called `lockf -k "$lock" env ... bin/cli "$@"`, so the
  # documented way to run a MASTER scan on the box exited with "command not
  # found" every time, having taken no lock and run no scan. The failure is
  # silent in the sense that matters: the script's own output says it locked.
  #
  # OPENBSD/bin/with-ci-lock is the same idea in Ruby, which this box has.
  def test_no_script_reaches_for_a_locking_utility_openbsd_lacks
    scripts = Dir.glob("#{File.expand_path("../OPENBSD", ROOT)}/**/*.{sh,ksh,zsh}") +
              Dir.glob("#{ROOT}/**/*.sh").reject { |p| p.include?("/vendor/") }

    offenders = scripts.flat_map do |path|
      lines = File.read(path, encoding: "UTF-8").lines
      lines.each_with_index.filter_map do |line, i|
        next if line.strip.start_with?("#")
        next unless line.match?(/(?:\A|[|;&(]|\s)(?:lockf|flock)\s+-/)
        next if guarded_by_command_v?(lines, i)

        "#{path.sub("#{File.dirname(ROOT)}/", "")}:#{i + 1}"
      end
    end

    assert_empty offenders, "OpenBSD has no lockf(1)/flock(1) — use OPENBSD/bin/with-ci-lock"
  end

  # `command -v flock` before the call is the sanctioned degrade: the script
  # takes the lock where there is one and runs unlocked where there is not,
  # which is what a portable script does with an optional utility. Without the
  # exemption every correctly guarded site reads as a failure, and a rule whose
  # failures are all false is one people learn to skip. Scoped to the enclosing
  # shell function, so a guard in one function does not excuse a bare call in
  # the next.
  def guarded_by_command_v?(lines, index)
    start = index.downto(0).find { |n| lines[n].match?(/\A[\w:.-]+\s*\(\)\s*\{/) } || 0
    lines[start..index].any? { |line| line.match?(/command -v\s+(?:lockf|flock)\b/) }
  end
  # /var/db/pub5/ci.lock and called itself the single source.
  def test_secondary_schema_load_is_guarded_by_an_initialisation_check
    source = File.read(File.join(ROOT, "_database.sh"), encoding: "UTF-8")

    assert_includes source, "secondary_db_initialized",
                    "the deploy must check before loading a secondary schema over live data"

    body = source[/rails_prepare_secondary_dbs_as_app\(\).*?\n}/m]

    refute_nil body, "rails_prepare_secondary_dbs_as_app no longer parses as one function"
    assert_includes body, "if secondary_db_initialized",
                    "db:schema:load must sit behind the guard, not beside it"

    guard_line = body.lines.index { |l| l.include?("if secondary_db_initialized") }
    load_line = body.lines.index { |l| l.include?("db:schema:load:${db}") && !l.strip.start_with?("#") }

    assert_operator guard_line, :<, load_line, "the guard must precede the load it guards"
  end

  def test_local_knowledge_corpus_is_not_tracked
    files = git_files("MASTER/knowledge")

    assert_empty files, "MASTER/knowledge is local-only and must remain untracked"
  end

  # Track unsigned zone sources and their SOA serial history, never signing material.
  def test_no_dnssec_key_material_is_tracked
    secrets = git_files("OPENBSD/mirror/var/nsd").grep(/\.private\z|\.zone\.signed\z|\/K[^\/]+\.key\z|\.ds\z/)

    assert_empty secrets, "DNSSEC key material must never be committed:\n  #{secrets.join("\n  ")}"
  end

  def test_every_nsd_zone_file_is_tracked_and_declared
    tracked = git_files("OPENBSD/mirror/var/nsd")
    conf = "OPENBSD/mirror/var/nsd/etc/nsd.conf"
    assert_includes tracked, conf

    zones = tracked.grep(%r{\AOPENBSD/mirror/var/nsd/zones/master/.+\.zone\z})
    names = zones.map { |path| File.basename(path, ".zone") }
    declared = File.read(File.join(REPO_ROOT, conf)).scan(/^zone:\s*\n\s*name:\s*"?([^"\s]+)"?/).flatten

    refute_empty names
    assert_equal names.sort, declared.sort
  end

  def test_master_owns_operator_surfaces
    %w[
      MASTER/bin/master
      MASTER/lib/master/deploy_inventory.rb
      MASTER/tools/rails/operator/release/master_source.rb
      MASTER/checks/integrity.rb
      MASTER/data/operator.yml
    ].each do |rel|
      assert File.file?(File.join(REPO_ROOT, rel)), "missing #{rel}"
    end
    # The Ruby selector is sourced by the deploy and weekly integrity scripts.
    # OPENBSD/TODO.md and OPENBSD/data/todo_gates.yml left this allowlist when
    # ROOT-TODO-01 folded the five tree ledgers into the root TODO.md.
    assert_empty git_files("OPENBSD").reject { |path|
      %w[OPENBSD/README.md OPENBSD/data/root.crontab OPENBSD/lib/ruby_select.sh].include?(path) ||
        path.start_with?("OPENBSD/mirror/")
    }, "operator tooling belongs in MASTER, not the host image"
  end

  def test_rails_has_no_retired_tools_requires
    offenders = Dir.glob("#{ROOT}/**/*.rb").flat_map do |path|
      File.readlines(path, encoding: "UTF-8").each_with_index.filter_map do |line, index|
        next unless line.match?(/\A\s*require_relative\s+["'][^"']*(?:\.\.\/)+tools\/operator\b/)

        "#{path.sub("#{REPO_ROOT}/", "")}:#{index + 1}"
      end
    end

    assert_empty offenders, "RAILS still requires the retired RAILS/tools/operator surface:\n  #{offenders.join("\n  ")}"
  end

  def test_rails_has_no_tools_surface
    refute_path_exists File.join(ROOT, "tools"),
                       "RAILS is an app/shared tree; executable Rails tooling belongs under MASTER/tools/rails"
    tracked = git_files(File.join("RAILS", "tools"))
    assert_empty tracked, "retired RAILS/tools paths remain tracked:\n  #{tracked.join("\n  ")}"
    assert_path_exists File.join(REPO_ROOT, "MASTER", "tools", "rails")
  end

  def test_shared_search_partials_are_not_duplicated_per_app
    %w[_search_loading.html.erb _search_suggestions.html.erb].each do |partial|
      canonical = File.join(ROOT, "__shared", "app", "views", "shared", partial)
      assert_path_exists canonical

      %w[amber brgen bsdports].each do |app|
        duplicate = File.join(ROOT, app, "app", "views", "shared", partial)
        refute_path_exists duplicate, "#{app} must use shared/#{partial} from the shared engine"
      end
    end
  end

  def test_comment_destroy_stream_is_shared
    canonical = File.join(ROOT, "__shared", "app", "views", "comments", "destroy.turbo_stream.erb")
    assert_path_exists canonical

    %w[amber brgen bsdports].each do |app|
      duplicate = File.join(ROOT, app, "app", "views", "comments", "destroy.turbo_stream.erb")
      refute_path_exists duplicate, "#{app} must use the shared comment destroy stream"
    end
  end

  def test_deploy_script_sources_only_existing_local_helpers
    script = File.read(File.join(ROOT, "_deploy.sh"), encoding: "UTF-8")
    # `${_deploy_sh_dir}` is RAILS itself; its `:h` form is the repository root,
    # which is how _deploy.sh reaches the OPENBSD tree. Both forms resolve.
    helpers = script.lines.filter_map do |line|
      match = line.match(/^\s*\.\s+"\$\{_deploy_sh_dir\}(:h)?\/([^"]+)"\s*$/)
      match && [ match[2], match[1] ? REPO_ROOT : ROOT ]
    end

    refute_empty helpers, "deploy orchestrator must declare its helper dependencies"
    helpers.each do |helper, base|
      assert File.file?(File.join(base, helper)),
             "_deploy.sh sources missing local helper #{helper}"
    end
  end

  private

  def git_files(path)
    output, status = Open3.capture2("git", "-C", REPO_ROOT, "ls-files", path)
    assert status.success?, "git ls-files failed for #{path}"
    output.lines.map(&:chomp).reject(&:empty?).sort
  end
end
