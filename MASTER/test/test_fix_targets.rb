# frozen_string_literal: true

require_relative "helper"

module FixCheckoutFixture
  # A checkout with every tree present and one mission interrupted at admission.
  def interrupted_checkout(dir)
    checkout = File.join(dir, "checkout")
    Dir.mkdir(checkout)
    git_repo(checkout)
    Master::Fix::TREES.each { |tree| Dir.mkdir(File.join(checkout, tree)) }
    File.write(File.join(checkout, "MASTER", "constitution.yml"), "")
    File.write(File.join(checkout, "MASTER", "a.rb"), "x = 1\n")
    commit_all(checkout)
    state = File.join(dir, "state")
    begin
      Master::RepairJournal.new(root: checkout, base: state).run(["MASTER"]) do |mission, _ledger|
        mission.admit(["MASTER/a.rb"], [])
        raise Interrupt
      end
    rescue Interrupt
      nil
    end
    [checkout, state]
  end

  def cli_for(root, state, out)
    Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root, state_dir: state)
  end
end

class TestFixTargets < Minitest::Test
  include TestHelpers
  include FixCheckoutFixture

  def root = File.expand_path("../..", __dir__)

  def test_rows_name_every_tree_and_all_with_file_counts
    rows = Master::FixTargets.rows(root: root)

    assert_equal Master::Fix::TREES + [Master::FixTargets::ALL], rows.map(&:label)
    assert(rows.first(5).all? { |row| row.detail.match?(/\A\d+ files\z/) })
    refute_equal "0 files", rows.first.detail, "the checkout's own MASTER tree must be countable"
    assert_equal "every tree, each its own mission", rows.last.detail
    assert_equal rows.map(&:label), rows.map(&:value)
  end

  def test_an_unfinished_mission_is_named_instead_of_a_file_count
    Dir.mktmpdir do |dir|
      checkout = File.join(dir, "checkout")
      Dir.mkdir(checkout)
      git_repo(checkout)
      Master::Fix::TREES.each { |tree| Dir.mkdir(File.join(checkout, tree)) }
      File.write(File.join(checkout, "MASTER", "constitution.yml"), "")
      File.write(File.join(checkout, "MASTER", "a.rb"), "x = 1\n")
      commit_all(checkout)
      state = File.join(dir, "state")
      journal = Master::RepairJournal.new(root: checkout, base: state)
      begin
        journal.run(["MASTER"]) do |mission, _ledger|
          mission.admit(["MASTER/a.rb"], [])
          raise Interrupt
        end
      rescue Interrupt
        nil
      end

      rows = Master::FixTargets.rows(root: checkout, state_dir: state)

      assert_match(/\Aunfinished at \w+, (just now|.+ ago)\z/, rows.first.detail)
      assert_equal "0 files", rows[1].detail
      assert_equal "every tree, each its own mission", rows.last.detail
    end
  end

  def test_lead_counts_are_opt_in_and_kept_as_numbers
    Dir.mktmpdir do |dir|
      git_repo(dir)
      Dir.mkdir(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER", "a.rb"), "x = 1\n")
      commit_all(dir)

      plain = Master::FixTargets.rows(root: dir).first
      measured = Master::FixTargets.rows(root: dir, leads: true).first

      assert_equal "1 files", plain.detail
      assert_nil plain.leads
      assert_match(/\A1 files, \d+ leads\z/, measured.detail)
      assert_kind_of Integer, measured.leads
    end
  end

  def test_scope_of_reads_names_paths_and_all
    assert_equal Master::Fix::TREES, Master::Fix.scope_of([])
    assert_equal Master::Fix::TREES, Master::Fix.scope_of(["all"])
    assert_equal ["RAILS"], Master::Fix.scope_of(["RAILS/app/models/user.rb"])
    assert_equal %w[MASTER BIZ], Master::Fix.scope_of(%w[MASTER BIZ])
  end

  def test_age_reads_seconds_minutes_hours_and_days
    now = Time.now

    assert_equal "just now", Master::FixTargets.age((now - 5).iso8601, now: now)
    assert_equal "12m ago", Master::FixTargets.age((now - 720).iso8601, now: now)
    assert_equal "3h ago", Master::FixTargets.age((now - 10_800).iso8601, now: now)
    assert_equal "2d ago", Master::FixTargets.age((now - 172_800).iso8601, now: now)
    assert_equal "unknown time", Master::FixTargets.age(nil, now: now)
  end

  def test_a_missing_tree_still_yields_a_row
    Dir.mktmpdir do |dir|
      git_repo(dir)
      rows = Master::FixTargets.rows(root: dir)

      assert_equal ["0 files"] * 5, rows.first(5).map(&:detail)
    end
  end

  def test_endpoints_are_the_configured_and_installed_specs_only
    env = { "MASTER_MODEL" => "anthropic:claude", "MASTER_LOCAL_MODELS" => "ollama:qwen" }

    rows = Master::FixTargets.endpoint_rows(env: env, installed: ["ollama:qwen", "ollama:qwen"])

    assert_equal %w[anthropic:claude ollama:qwen], rows.map(&:label)
    assert_equal ["configured", "configured locally"], rows.map(&:detail)
  end

  def test_an_installed_model_is_marked_apart_from_the_configured_one
    rows = Master::FixTargets.endpoint_rows(env: {}, installed: ["ollama:qwen"])

    assert_equal ["ollama:qwen"], rows.map(&:label)
    assert_equal ["installed locally"], rows.map(&:detail)
  end

  def test_a_host_with_no_model_offers_no_endpoints
    assert_empty Master::FixTargets.endpoint_rows(env: {}, installed: [])
  end

  def test_choosing_a_target_keeps_the_environment_when_there_is_no_model_choice
    terminal = FakeTerminal.new(["j", "\r"])
    selection = Master::FixSelection.new(root: root, env: {}, input: terminal, output: terminal, installed: [])

    assert_equal [["RAILS"], {}], selection.choose
  end

  def test_choosing_an_endpoint_sets_the_model_for_that_run
    terminal = FakeTerminal.new(["j", "\r", "j", "\r"])
    selection = Master::FixSelection.new(root: root, env: {}, input: terminal, output: terminal,
                                         installed: ["ollama:a", "ollama:b"])

    target, env = selection.choose
    assert_equal ["RAILS"], target
    assert_equal "ollama:b", env["MASTER_MODEL"]
  end

  def test_quitting_the_target_list_chooses_nothing
    terminal = FakeTerminal.new(["q"])
    selection = Master::FixSelection.new(root: root, env: {}, input: terminal, output: terminal, installed: [])

    assert_nil selection.choose
  end

  def test_a_pipe_gets_the_numbered_list_and_can_decline
    input = StringIO.new("q\n")
    selection = Master::FixSelection.new(root: root, env: {}, input: input, output: StringIO.new, installed: [])

    assert_nil selection.choose
  end
end

class TestFixListing < Minitest::Test
  include TestHelpers

  def root = File.expand_path("../..", __dir__)

  def without_local_models(&block) = Master::Provider.stub(:installed_local_models, [], &block)

  def test_the_listing_names_every_target_and_admits_an_empty_endpoint_list
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: { "MASTER_SELECT" => "0" }, root: root)

    result = without_local_models { cli.fix(["--list"]) }

    assert_equal "PASS", result.status
    assert_match(/6 repair targets, 0 endpoints/, result.reason)
    assert_includes out.string, "  repair"
    Master::Fix::TREES.each { |tree| assert_includes out.string, tree }
    assert_includes out.string, "none reachable; a run stops at the model gate"
  end

  def test_the_listing_says_what_it_looked_for_when_nothing_is_reachable
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root)

    without_local_models do
      Master::Provider.stub(:absence_line, "no key for 9 providers; no listener on 11434") { cli.fix(["--list"]) }
    end

    assert_includes out.string, "looked for  no key for 9 providers; no listener on 11434"
  end

  def test_the_listing_can_be_read_as_json
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root)

    without_local_models { cli.fix(["--list", "--json"]) }

    data = JSON.parse(out.string)
    assert_equal Master::Fix::TREES + ["all"], data.fetch("targets").map { |row| row.fetch("name") }
    assert_empty data.fetch("endpoints")
    assert data.fetch("absence")
  end

  def test_a_pipe_is_not_offered_a_menu
    input = StringIO.new
    cli = Master::CLI.new(io: StringIO.new, input: input, env: {}, root: root)

    paths, env = cli.interactive_fix([], false)

    assert_empty paths
    assert_same env, cli.instance_variable_get(:@env)
  end
end

class TestFixDryRun < Minitest::Test
  include TestHelpers
  include FixCheckoutFixture

  def root = File.expand_path("../..", __dir__)

  def test_bare_dry_run_plans_every_tree_and_admits_there_is_no_endpoint
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root)

    result = cli.fix(["--dry-run"])

    assert_equal "INCONCLUSIVE", result.status
    assert_equal "dry run; nothing changed", result.reason
    assert_includes out.string, "scope     MASTER | RAILS | OPENBSD | STUDIO | BIZ"
    assert_includes out.string, "endpoint  none; the run stops at the model gate"
  end

  def test_a_named_scope_and_its_model_appear_in_the_plan
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: { "MASTER_MODEL" => "ollama:a" }, root: root)

    result = cli.fix(["--dry-run", "RAILS"])

    assert_equal "PASS", result.status
    assert_includes out.string, "scope     RAILS"
    assert_includes out.string, "endpoint  ollama:a"
  end

  def test_a_dry_run_can_be_read_as_json
    out = StringIO.new
    cli = Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root)

    cli.fix(["--dry-run", "RAILS", "--json"])

    data = JSON.parse(out.string)
    assert_equal [["RAILS"]], data.fetch("scope")
    assert_nil data.fetch("endpoint")
    assert data.fetch("free")
    assert_equal "INCONCLUSIVE", data.fetch("status")
  end

  def test_a_dry_run_names_the_checkpoint_it_would_continue
    Dir.mktmpdir do |dir|
      checkout, state = interrupted_checkout(dir)

      out = StringIO.new
      cli_for(checkout, state, out).fix(["--dry-run", "MASTER"])
      assert_match(/resume {4}unfinished at admitted/, out.string)

      other = StringIO.new
      cli_for(checkout, state, other).fix(["--dry-run", "BIZ"])
      refute_match(/resume /, other.string)
    end
  end

  def test_the_flag_may_follow_the_scope
    cli = Master::CLI.new(io: StringIO.new, input: StringIO.new, env: {}, root: root)

    result = cli.fix(["MASTER", "--dry-run"])

    assert_equal "INCONCLUSIVE", result.status
    assert_match(/dry run; nothing changed/, result.reason)
  end

  def test_free_admission_and_push_policy_are_reported
    plan = Master::Fix.plan(["MASTER", "--free"], root: root, env: { "MASTER_FIX_PUSH" => "0" })

    assert_equal [["MASTER"]], plan.scopes
    assert plan.free_only
    refute plan.push
  end

  def test_a_path_without_a_product_owner_is_refused
    cli = Master::CLI.new(io: StringIO.new, input: StringIO.new, env: {}, root: root)

    result = cli.fix(["--dry-run", "NOPE"])

    assert_equal "REFUSED", result.status
    assert_match(/no product owner/, result.reason)
  end

  def test_planning_a_scope_writes_nothing
    Dir.mktmpdir do |dir|
      Dir.mkdir(File.join(dir, "MASTER"))
      File.write(File.join(dir, "MASTER", "constitution.yml"), "")
      before = Dir.glob("#{dir}/**/*", File::FNM_DOTMATCH).sort

      plan = Master::Fix.plan([], root: dir, env: {})

      assert_equal Master::Fix::TREES.size, plan.scopes.size
      assert_equal before, Dir.glob("#{dir}/**/*", File::FNM_DOTMATCH).sort
    end
  end
end

class TestProviderAbsence < Minitest::Test
  include TestHelpers

  def test_absence_names_missing_keys_ports_and_the_relay
    line = Master::Provider.absence_line({}, probe: ->(_port) { false })

    assert_match(/no key for \d+ providers/, line)
    assert_includes line, "no listener on 11434, 8080, 3001"
    assert_includes line, "no MASTER_RELAY_DIR"
  end

  def test_absence_is_silent_when_a_key_a_listener_and_a_relay_exist
    env = Master::Provider::PRESETS.each_with_object({}) do |(_name, preset), acc|
      acc[preset[:key]] = "k" if preset[:key]
    end
    env["MASTER_RELAY_DIR"] = "/tmp/relay"

    assert_nil Master::Provider.absence_line(env, probe: ->(_port) { true })
  end
end
