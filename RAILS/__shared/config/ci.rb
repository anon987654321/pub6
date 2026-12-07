# frozen_string_literal: true

# Run using bin/ci. Steps are named in snake_case because the name is the whole
# of what a passing step prints: `ci0 at brgen: 14 of 14 steps passed in 6m 12s`,
# with each step's output in log/ci.log (Operator::Dmesg::CiRun says why).
require "rbconfig"
require_relative "test_scope"

abort "ci0: production host: CI prohibited" if ENV["PUB5_CI_GUARD"] == "1" ||
  File.exist?("/var/db/pub4_vps") || File.exist?("/etc/relayd.conf")
require_relative "../../../MASTER/lib/master/production_host"
abort "ci0: production host: CI prohibited" if Master::ProductionHost.detected?

ENV["GIT_CEILING_DIRECTORIES"] ||= "/"
# Refresh by default. This was "0", and the step below only passes --update
# when it is "1", so a clean bundler-audit meant "clean against whatever
# ruby-advisory-db shipped inside the installed gem" — a sentence about the
# gem release date, not about this tree. Set it to 0 to opt out where there is
# no network.
ENV["BUNDLER_AUDIT_UPDATE"] ||= "1"
ENV["NPM_CONFIG_CACHE"] ||= File.expand_path("~/.npm")
monorepo_rails = ENV["PUB5_RAILS_ROOT"].to_s.strip
monorepo_rails = File.expand_path("../..", __dir__) if monorepo_rails.empty?
ENV["PUB5_RAILS_ROOT"] ||= monorepo_rails if File.directory?(File.join(monorepo_rails, "__shared"))
master_rails_tools = File.expand_path("../MASTER/tools/rails", monorepo_rails)
unless File.directory?(master_rails_tools)
  abort "ci0: missing Rails operator tools in #{master_rails_tools}; restore required pub6 tooling before running bin/ci"
end
require File.join(master_rails_tools, "operator", "ci_guard")
require File.join(master_rails_tools, "operator", "dmesg")
require File.join(master_rails_tools, "operator", "ci_step_cache")

vps_host = ENV["PUB5_CI_GUARD"] == "1" || File.exist?("/var/db/pub4_vps") || File.exist?("/etc/relayd.conf")

app = ENV["PUB5_CI_APP"].to_s
app = File.basename(Dir.getwd) if app.empty?
# cwd is /home/brgen/app on the VPS, so basename is "app" and --app app
# looks for RAILS/app, which is not a Rails app and has no ../shared gem.
app = File.basename(File.expand_path("..")) if app == "app"

Operator::CiGuard.run! do
  Operator::Dmesg::CiRun.run(app) do
    # On vm23 the tree is already /home/<app>/app. bin/setup's db:prepare
    # loads development configs against that tree and dies (nil configurations).
    # Test DB has its own step below; production is migrated after CI.
    # brgen, amber and bsdports dropped their generated bin/setup on 2026-10-08
    # (27251ab77e); calling it anyway failed every local run of those apps.
    if vps_host
      step "setup", "echo 'vps: skip bin/setup'"
    elsif File.exist?("bin/setup")
      step "setup", "bin/setup --skip-server"
    else
      step "setup", "echo 'setup: this app has no bin/setup; test_db_prepare prepares the test DB'"
    end
    css_builder = [
      File.join(master_rails_tools, "build_all_css.rb"),
    ].find { |candidate| File.readable?(candidate) }
    # A step that could not run is not a step that passed. These else branches
    # used to `echo ... skipping`, which exits 0, so a checkout missing the CSS
    # builder or a design lint reported a full green CI having measured none of
    # them. MASTER/bin/operator premerge's header argues exactly this and implements
    # exit-3 for it.
    if css_builder
      step "css_build", "#{RbConfig.ruby} #{css_builder} --app #{app}"
    else
      step "css_build", "echo 'tools/build_all_css.rb not found in any known location' >&2; exit 1"
    end
    master_tools_root = File.expand_path("..", master_rails_tools)
    tool_roots = [
      master_tools_root,
      File.join(master_rails_tools, "operator"),
    ].select { |root| File.directory?(root) }

    # Rails-facing lints have two deliberate homes: broadly shared source
    # instruments under MASTER/tools, and operator-only Rails audits under
    # MASTER/tools/rails/operator. Keep both roots in one resolver so a move
    # between those surfaces cannot turn a real lint into a false "not found".
    %w[
      rhythm_lint
      fallback_drift_lint
      empty_state_lint
      adhoc_empty_lint
      chrome_i18n_lint
      dialect_token_drift_check
    ].each do |lint|
      script = tool_roots.map { |root| File.join(root, "#{lint}.rb") }.find { |candidate| File.readable?(candidate) }
      if script
        step lint, "#{RbConfig.ruby} #{script}"
      else
        step lint, "echo '#{lint}.rb not found in canonical MASTER/tools roots' >&2; exit 1"
      end
    end
    importmap_audit = %(bundle exec #{RbConfig.ruby} -e 'require "./config/environment"; require "importmap/commands"; Importmap::Commands.start(%w[audit])')
    step("importmap_audit", importmap_audit) unless vps_host
    # Two changes, and they belong together.
    #
    # `engines` and `test`: brgen's five mountable verticals live at
    # engines/*/app, outside every root this listed, and no app's test/ was
    # linted either. Those are the directories the misindented methods were
    # found in — valid Ruby at the wrong nesting level, exactly where RuboCop
    # was not pointed.
    #
    # No `unless vps_host`: vm23 is where the deploy check actually runs, so
    # skipping it there left the only enforcement a local bin/ci or operator premerge
    # that nothing runs automatically. It is a source-text check needing no
    # browser and no database, so the reasons the system tests and the importmap
    # audit are skipped on the VPS do not apply to it.
    # Autocorrect first, then check. A correctable offence must never be why an
    # app does not ship: bsdports sat on a commit from 2026-08-22 until
    # 2026-09-10, 156 commits behind, because two Style/TrailingCommaInArrayLiteral
    # offences in one test file failed this step at 2m43s — after 102 tests and
    # the seeds had passed. The deploy exited before the sync, so nothing shipped
    # and nothing said why in a place anyone looked.
    #
    # `-a`, never `-A`. Safe autocorrect only touches offences RuboCop can fix
    # without changing behaviour; unsafe autocorrect rewrites semantics, which is
    # not something a deploy may decide on its own. Anything left after it — a
    # real offence, an uncorrectable one — still fails the step, so the guard is
    # intact and only the mechanical half stops blocking.
    #
    # On the VPS the correction lands in the synced live directory and not in
    # git, so the next sync restores the offence and the next deploy fixes it
    # again. That is fine for shipping and useless as a record, which is why each
    # corrected file is a `warn:` line, the one thing a passing step prints.
    #
    # The transcript goes to the app's own log/. A shared /tmp path is owned by
    # whichever app user wrote it first, so on vm23 the next app's redirect
    # failed with "Permission denied" and the shell never ran RuboCop at all.
    dirs = '$(for d in app lib config db/migrate test engines; do [ -d "$d" ] && printf "%s " "$d"; done)'
    autocorrect = "mkdir -p log; " \
                  "bundle exec rubocop --autocorrect --format quiet #{dirs} > log/rubocop-autocorrect.log 2>&1; " \
                  "git diff --name-only -- #{dirs} 2>/dev/null | " \
                  "while read -r f; do echo \"warn: rubocop autocorrected $f, not in git\"; done; true"
    # Ruby-reading steps rerun only when the app or __shared changed since a
    # recorded pass (Operator::CiStepCache); PUB5_CI_NO_CACHE=1 forces them.
    repo = File.expand_path("..", monorepo_rails)
    ruby_inputs = ["RAILS/#{app}", "RAILS/__shared"]
    cached = ->(name, run, inputs) { Operator::CiStepCache.command(repo, { app:, step: name, inputs:, run: }) }
    step "rubocop_autocorrect", cached.call("rubocop_autocorrect", autocorrect, ruby_inputs)
    rubocop = "bundle exec rubocop #{dirs}"
    step "rubocop", cached.call("rubocop", rubocop, ruby_inputs)
    # --config, because bundler-audit reads .bundler-audit.yml from the
    # directory it runs in and no app has one: the shared ignore list sat in
    # this directory with no reader, so an entry in it changed nothing and
    # looked like it had. __dir__ resolves in both tree shapes — RAILS/__shared
    # in the monorepo, /home/<app>/__shared on the box.
    audit = "bundle exec bundler-audit check --config #{File.join(__dir__, 'bundler-audit.yml')}"
    audit += " --update" if ENV["BUNDLER_AUDIT_UPDATE"] == "1"
    step "bundler_audit", audit
    brakeman = "bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
    step "brakeman", cached.call("brakeman", brakeman, ruby_inputs)
    step "test_db_prepare", "env RAILS_ENV=test bin/rails db:test:prepare"
    # bin/rails test globs test/**/*_test.rb from the app root, so the mountable
    # verticals under engines/*/test were invisible to it and to this step. They
    # went unrun from the extraction onward: 29 tests, four of which had rotted
    # into NameErrors on the pre-split marketplace_checkout_path helper while CI
    # stayed green. DEFAULT_TEST/DEFAULT_TEST_EXCLUDE are the runner's supported
    # overrides (rails/test_unit/runner.rb); both must be set together, since
    # widening the glob without widening the exclude would sweep in an engine's
    # test/system or test/dummy.
    #
    # Setting them here fixed the check and left `bin/rails test` narrow, so the
    # two commands disagreed about what the suite is and the local one was the
    # weaker. That bit a second time on 2026-08-10: a validation-i18n change
    # broke two takeaway engine tests, three sessions reported brgen green from
    # the narrow command — 349 runs against this step's 381 — and the VPS check
    # was the only thing that caught it, at the cost of a blocked deploy.
    #
    # brgen sets the same two values in config/application.rb now (9506d1db6),
    # so the local command matches this one, and RAILS/test/test_scope_parity_test.rb
    # fails if they drift apart. Change the globs here and that test will tell
    # you which app to update. This comment is a pointer, not a warning to keep
    # in mind — the keeping-in-mind is what failed twice.
    # brgen only: from amber or bsdports the same relative glob finds brgen's
    # sibling verticals too, and would run them under the wrong application.
    if app == "brgen" && Dir.glob("engines/**/test/**/*_test.rb").any?
      step "rails_test", "env FULL_COVERAGE=1 DEFAULT_TEST='#{Pub5TestScope::GLOB}' " \
                         "DEFAULT_TEST_EXCLUDE='#{Pub5TestScope::EXCLUDE}' bin/rails test"
    else
      step "rails_test", "bin/rails test"
    end
    # System tests spin up a real headless-Chrome session -- too heavy for the
    # 1-vCPU VPS check (see resource_guard.sh), but must run in local/dev CI.
    # This is also where axe-core accessibility checks live (see
    # test/application_system_test_case.rb's assert_accessible).
    # PUB5_COVERAGE_PART: its own SimpleCov result, merged with rails_test's
    # rather than replacing it (__shared/test/coverage.rb).
    # One worker: a Chrome and an app server per parallel worker starved this
    # 8 GB workstation, and audio-sync and Turbo-navigation tests failed at
    # random (2-17 per run in parallel, 0-1 serially, 2026-11-25).
    system_test = "env PARALLEL_WORKERS=1 PUB5_COVERAGE_PART=system FULL_COVERAGE=1 bin/rails test:system"
    # Browser tests rerun only when what a browser sees changed: views, assets,
    # scripts, routes, the engines and the system tests themselves, here or in
    # __shared. They were the slowest and flakiest step of every deploy's CI.
    ui = %w[app/views app/assets app/javascript config/routes.rb config/importmap.rb engines test/system]
    ui_inputs = ui.map { |path| "RAILS/#{app}/#{path}" } + %w[RAILS/__shared/app RAILS/__shared/frontend]
    step("system_test", cached.call("system_test", system_test, ui_inputs)) unless vps_host
    seed_env = vps_host ? "env RAILS_ENV=test SKIP_BERGEN_DEMO=1" : "env RAILS_ENV=test"
    # bin/rake, not bin/rails.
    #
    # Both run the same task, but bin/rails routes through railties' command
    # dispatch, which globs every command file and requires them inside a rescue.
    # On vm23 that lookup fails with "[WARNING] Could not load command
    # rails/commands/rake/rake_command. Error: uninitialized constant
    # Encoding::UTF_8" and then dies on "undefined method 'perform' for nil",
    # because find_by_namespace("rake") returned nothing. The seed step is the LAST
    # thing bin/ci runs, so this blocked every brgen deploy while the suite above it
    # read green -- exactly the trap the seed-failure note warns about.
    #
    # Isolated rather than guessed: rake 13.4.2 is in the bundle; on the box
    # `bundle exec ruby -e 'require "rake"; puts Encoding::UTF_8'` prints UTF-8;
    # locally `rails -T` lists all 156 tasks. Bundle fine, rake fine, constant fine
    # -- only the dispatch is broken, and only there. Going straight to rake does
    # not touch it.
    # Seeds prove they load, then the test database is emptied again: replant
    # left a seeded Bergen courier behind, and the next run's dispatch test
    # found it as the nearest free driver (2026-11-24).
    step "seeds", "#{seed_env} bin/rake db:seed:replant && #{seed_env} bin/rake db:truncate_all"
  end
end
