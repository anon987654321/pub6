# frozen_string_literal: true

require_relative "../master"

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "ruby_runner"
require "bundler"
require_relative "strict_mode"
require_relative "check_regression"
require_relative "check_heartbeat"
require_relative "../trace/dmesg"
require_relative "../boot/paths"
require_relative "../fix/resource_budget"
require_relative "../fix/work_lane"
require_relative "../fix/rails_app"
require_relative "../io/exec"
require_relative "../io/atomic_write"

module Operator
  # Every check in the repo, in one order, fixing as it goes.
  #
  # The pieces all existed and nothing ran them together: `bin/check --ladder` held the
  # scanner chain, `MASTER/checks/runner.rb --all` the app checks, `bin/check` the
  # suites, `bin/operator measure` the ratchets, `lib/operator/sprawl_census.rb` the shape of
  # the tree. Five invocations, no run covering the repo, so "is the tree
  # conformant" answered for whichever quarter the last session measured.
  #
  # Three properties the pieces lack apart — why this orchestrates, not aliases:
  #
  #   Attribution. Autofix has broken dilla, postpro and MASTER's own chat path,
  #   so each stage is bracketed by a snapshot of the working tree and reports
  #   the files IT changed, under its own name, rather than leaving one diff for
  #   the next session to bisect.
  #
  #   Foreign dirt. This checkout is shared, so whatever is already modified at
  #   the start is recorded, excluded from every stage's attribution, and printed
  #   at the top before anyone commits it by reflex.
  #
  #   Honest tiers. A stage that measured nothing is neither a pass nor a
  #   failure: it reports as skipped and the run exits 3, the third state
  #   MASTER/checks/runner.rb already spells for a precondition it never met.
  module CheckChain
    ROOT = File.expand_path("../../..", __dir__)
    MASTER = File.join(ROOT, "MASTER")
    RUBY = Operator::RubyRunner.check_ruby
    CHILD_TIMEOUT_S = 1_800
    DISK_POLL_INTERVAL_S = 30
    PRE_REPAIR_SECONDS = 120
    SUITE_TIMEOUTS = {
      "MASTER" => 1_800,
      "RAILS contracts" => 1_200,
      "hjerterom source CI" => 1_200,
      "mytoonz source CI" => 1_200,
      "brgen CI" => 1_200,
      "amber CI" => 1_200,
      "bsdports CI" => 1_200,
      "mrdamascy CI" => 1_200,
      "OPENBSD" => 600,
      "tools" => 900,
      "STUDIO media" => 900,
      "BIZ documents" => 900,
    }.freeze

    # Paths nothing writes by hand. `bin/check --ladder` has said in a comment for months
    # that scanner.rb skips `cache` but not `.cache`, so /fix descends into
    # MASTER/tools' generated lora/**/.cache/** copies — a warning with no reader.
    # This is the reader: a rewritten generated file is named, and fails the run.
    GENERATED = %r{/\.cache/|/node_modules/|/public/assets/|/app/assets/builds/|\.lock\z}

    # The panel argues until the late idea arrives and hands back a long list, and
    # an unbounded queue of unattended edits on a shared checkout is the failure
    # this file makes attributable. So the queue has a floor under it.
    PICK_BUDGET = Integer(ENV.fetch("PUB5_CHECK_COUNCIL_PICKS", "5"))

    class BaselineMutation < StandardError; end
    class InvalidVerificationScope < StandardError; end

    # ok / failed / skipped; skipped is the one that matters.
    Result = Struct.new(:stage, :state, :summary, :changed, :body, keyword_init: true)

    # `mutates` is a claim, and the attribution below tests it: a stage declared
    # non-mutating that changes a file fails the run.
    Stage = Struct.new(:name, :purpose, :mutates, :run, keyword_init: true)

    module_function

    # The entry point, and the two methods under it are the whole of what
    # bin/operator calls. Everything below is a stage or a helper one of these three
    # reaches, so the file reads in the order the ladder runs rather than the
    # order it was written.
    TREES = MasterPaths::TREES

    # /fix already owns observation, council critique and repair. Its verification
    # tail proves the repaired tree without recursively invoking /fix or debating
    # the same tree a second time.
    def verify_fix(target:, baseline: nil)
      selected = verification_stages(target)
      return [0, []] if selected.empty?

      status, changed = report(selected, scan_only: true, trees: trees_for_target(target), return_results: true)
      if status.zero? && changed.empty?
        remember_verified_snapshot(target)
        return [0, changed]
      end
      return [status, changed] unless status == 1 && baseline && changed.empty?

      unmeasured = Array(@last_results).select { |result| result.state == "skipped" }
      if unmeasured.any?
        stages = unmeasured.map { |result| "#{result.stage} (#{result.summary})" }.first(6).join(", ")
        more = unmeasured.size > 6 ? " and #{unmeasured.size - 6} more" : ""
        Master::Trace::Dmesg.status(
          "check0", "INCONCLUSIVE, regression comparison withheld; #{unmeasured.size} stage(s) unmeasured: #{stages}#{more}"
        )
        return [status, changed]
      end

      # Standing failures are not this run's to clear. A run passes when it adds
      # no failure the tree did not have; nothing is moved or relaxed.
      regressions = CheckRegression.new(baseline).regressions(@last_results)
      if regressions.empty?
        Master::Trace::Dmesg.status("check0", "no regression against the starting baseline, #{baseline.size} stage(s) failed before this run")
        remember_verified_snapshot(target)
        return [0, changed]
      end

      regressions.each { |line| Master::Trace::Dmesg.status("check0", "regression, #{line}") }
      [status, changed]
    end

    # These snapshots are only cached after a verified pass, then re-keyed after
    # the final commit so an identical tree can reuse its regression baseline.
    def clear_verified_fix_snapshots!
      @verified_fix_snapshots = {}
    end

    def remember_verified_snapshot(target)
      (@verified_fix_snapshots ||= {})[baseline_scope_key(target)] = CheckRegression.snapshot(@last_results)
    end

    def persist_verified_baselines!(targets)
      pending = @verified_fix_snapshots || {}
      Array(targets).each do |target|
        scope = baseline_scope_key(target)
        snapshot = pending.delete(scope)
        next unless snapshot

        begin
          key = baseline_key(scope == "all" ? "all" : scope)
          write_baseline(key, snapshot)
        rescue StandardError => e
          # This cache shortens later runs; it is never part of repair success.
          Master::Trace::Dmesg.status("check0", "verified baseline cache not persisted for #{scope}, #{e.class}")
        end
      end
      @verified_fix_snapshots = pending
      true
    end

    # What already fails before /fix touches anything: stage name => failing lines.
    # One scan-only ladder, remembered by commit and working-tree content so a second run
    # reuses it. A passing or failing ladder is stored alike: the baseline is what failed.
    # The isolated worktree's final proof must reuse the candidate snapshot
    # recorded by the successful inner /fix. It must not create a baseline here:
    # that would compare the candidate with itself and prove nothing.
    def verify_cached_fix(target:)
      key = baseline_key(target)
      baseline = read_baseline(key)
      unless baseline
        scope = baseline_scope_key(target)
        Master::Trace::Dmesg.status("check0", "INCONCLUSIVE, no verified candidate baseline for #{scope}")
        return [3, []]
      end

      verify_fix(target:, baseline:)
    rescue StandardError => e
      Master::Trace::Dmesg.status("check0", "INCONCLUSIVE, final regression proof failed, #{e.class}: #{e.message}")
      [3, []]
    end

    def baseline(target:)
      selected = verification_stages(target, stale_ok: true)
      return {} if selected.empty?

      trees = trees_for_target(target)
      key = baseline_key(target)
      cached = read_baseline(key)
      return reuse_baseline(key, cached) if cached

      status, changed = with_pre_repair_budget { measure_pre_repair_baseline(selected:, trees:) }
      unless key == baseline_key(target)
        raise BaselineMutation, "pre-repair proof inputs changed during measurement; retry against the current checkout"
      end
      persist_pre_repair_baseline(key:, selected:, status:, changed:)
    end

    # Share the startup allowance across both baseline readers in a /fix run.
    def with_pre_repair_budget
      previous = Thread.current[:master_pre_repair_budget]
      return yield if previous

      elapsed = defined?(Master::Fix::RunBudget) ? Master::Fix::RunBudget.elapsed_seconds : 0.0
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + [PRE_REPAIR_SECONDS - elapsed, 0].max
      Thread.current[:master_pre_repair_budget] = { deadline:, incomplete: false }
      yield
    ensure
      Thread.current[:master_pre_repair_budget] = previous
    end

    def pre_repair_remaining
      budget = Thread.current[:master_pre_repair_budget]
      budget && [budget[:deadline] - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0.0].max
    end

    def pre_repair_incomplete? = Thread.current[:master_pre_repair_budget]&.fetch(:incomplete, false)

    def note_pre_repair_gap
      budget = Thread.current[:master_pre_repair_budget]
      budget[:incomplete] = true if budget
    end

    def reuse_baseline(key, cached)
      Master::Trace::Dmesg.status("baseline0", "read-only pre-repair proof reused for #{key[0, 12]}, no ladder rerun")
      cached
    end

    def measure_pre_repair_baseline(selected:, trees:)
      checkout_before = checkout_snapshot
      Master::Trace::Dmesg.status(
        "baseline0",
        "read-only pre-repair proof starting, trees=#{trees.join(", ")}, stages=#{selected.map(&:name).join(", ")}; repair follows",
      )
      status, changed = report(selected, scan_only: true, trees:, return_results: true)
      moved = checkout_changes(checkout_before)
      changed, moved = [changed, moved].map { |paths| inside_trees(paths, trees) }
      raise_baseline_mutation(changed, moved) if changed.any? || moved.any?

      [status, changed]
    end

    def raise_baseline_mutation(changed, moved)
      paths = (changed + moved).uniq
      details = paths.first(12).join(", ")
      more = paths.size > 12 ? " and #{paths.size - 12} more" : ""
      message = if changed.any?
                  "read-only pre-repair proof changed #{changed.size} attributed path(s): #{details}#{more}"
                else
                  "read-only pre-repair proof changed checkout state; visible path(s): #{details}#{more}"
                end
      Master::Trace::Dmesg.status("baseline0", "BLOCKED - #{message}")
      raise BaselineMutation, message
    end

    def persist_pre_repair_baseline(key:, selected:, status:, changed:)
      snapshot = CheckRegression.snapshot(@last_results)
      incomplete = ![0, 1].include?(status) || Array(@last_results).any? { |result| result.state == "skipped" }
      write_baseline(key, snapshot) unless incomplete
      outcome = case status
                when 0 then "clean baseline"
                when 1 then "existing failures recorded"
                else "INCONCLUSIVE, status=#{status}"
                end
      outcome = "#{outcome}; incomplete baseline not cached" if incomplete
      Master::Trace::Dmesg.status(
        "baseline0",
        "pre-repair proof captured, #{outcome}, stages=#{selected.size}, attributed_changes=#{changed.size}",
      )
      snapshot
    end

    BASELINE_FILE = File.join(MASTER, ".master", "check_baseline.json")

    def baseline_key(target, root: ROOT, trees: trees_for_target(target), selection: verification_only)
      tree_names = Array(trees).map(&:to_s).reject(&:empty?)
      # Ratchets and sprawl are repo-wide even when the repair is scoped.
      # A narrower proof may ignore unrelated trees, but never those its
      # measurements actually read. MASTER owns the shared proof code.
      # The source runner also reads OPENBSD and live deployment evidence.
      # Rehearsal executes cross-tree deploy contracts.
      only = Array(selection).map(&:to_s).uniq.sort
      inputs = if only.empty? || (only & %w[ratchets sprawl source rehearse openbsd]).any?
                 ["."]
               else
                 (tree_names + ["MASTER"]).uniq
               end
      head = inputs.map { |tree| committed_version(root, tree) }.join(",")
      if tree_names.include?("RAILS") && (only.empty? || only.include?("source"))
        revision, revision_status = Master::Io::Exec.capture2("git", "rev-parse", "HEAD", chdir: root)
        raise "check baseline fingerprint: git rev-parse HEAD failed" unless revision_status.success?

        head = "#{head},#{revision.strip}"
      end
      diff, diff_status = Master::Io::Exec.capture2("git", "diff", "HEAD", "--binary", "--", *inputs, chdir: root)
      raise "check baseline fingerprint: git diff failed" unless diff_status.success?

      untracked, untracked_status = Master::Io::Exec.capture2(
        "git", "ls-files", "--others", "--exclude-standard", "-z", "--", *inputs, chdir: root
      )
      raise "check baseline fingerprint: git ls-files failed" unless untracked_status.success?

      paths = untracked.split("\0").reject(&:empty?).select do |relative|
        inputs.include?(".") || inputs.any? { |tree| relative == tree || relative.start_with?("#{tree}/") }
      end
      untracked_fingerprint = paths.sort.map { |relative| fingerprint_untracked(root, relative) }.join("\0")
      scope = baseline_scope_key_for(tree_names)
      # The lane is part of the key: a code-lane baseline measured no browser check.
      Digest::SHA256.hexdigest([head.strip, scope, diff, untracked_fingerprint, only.join(","),
                                Master::Fix::WorkLane.current, ENV["MASTER_STRICT_RATCHETS"], RUBY_DESCRIPTION, RUBY_PLATFORM].join("\0"))
    end

    # The bytes of every changed or untracked path in the whole repository, root-level files
    # included. It brackets a read-only measurement only. HEAD is left out: other sessions commit
    # to this checkout every few minutes, and a thirty-minute baseline that counted HEAD was
    # blocked by every commit, though a commit leaves the working tree as it found it.
    def checkout_snapshot(root: ROOT)
      out, status = Master::Io::Exec.capture2e("git", "status", "--porcelain=v1", "-z", "--untracked-files=all",
                                               chdir: root)
      raise "checkout snapshot: git status failed: #{out.to_s.strip}" unless status.success?

      parse_dirty_paths(out).sort.to_h { |relative| [relative, fingerprint_untracked(root, relative)] }
    end

    # Paths dirty now whose bytes the snapshot did not hold. A path committed since reads clean
    # and drops out.
    def checkout_changes(before, root: ROOT)
      checkout_snapshot(root:).reject { |relative, print| before[relative] == print }.keys
    end

    def committed_version(root, tree)
      ref = tree == "." ? "HEAD^{tree}" : "HEAD:#{tree}"
      out, status = Master::Io::Exec.capture2("git", "rev-parse", ref, chdir: root)
      raise "check baseline fingerprint: git rev-parse failed for #{ref}" unless status.success?

      out.strip
    end

    def baseline_scope_key(target)
      baseline_scope_key_for(trees_for_target(target))
    end

    def baseline_scope_key_for(trees)
      names = Array(trees).map(&:to_s).reject(&:empty?).map(&:upcase).uniq.sort
      names == TREES.sort ? "all" : names.join(",")
    end

    def fingerprint_untracked(root, relative)
      path = File.join(root, relative)
      return "#{relative}\0symlink\0#{File.readlink(path)}" if File.symlink?(path)
      return "#{relative}\0missing" unless File.file?(path)

      "#{relative}\0file\0#{File.stat(path).mode & 0o7777}\0#{Digest::SHA256.file(path).hexdigest}"
    end

    MAX_BASELINE_RECORDS = 16

    def read_baseline(key)
      baseline_entries[key]
    end

    def baseline_entries
      stored = JSON.parse(File.read(BASELINE_FILE))
      entries = stored["entries"] if stored.is_a?(Hash)
      if entries.is_a?(Hash)
        return entries.select { |record_key, value| record_key.is_a?(String) && value.is_a?(Hash) }
      end

      # Read the single-record format written by earlier MASTER versions.
      return { stored["key"] => stored["snapshot"] } if
        stored.is_a?(Hash) && stored["key"].is_a?(String) && stored["snapshot"].is_a?(Hash)

      {}
    rescue Errno::ENOENT, JSON::ParserError, TypeError
      {}
    end

    def write_baseline(key, snapshot)
      entries = baseline_entries
      entries.delete(key)
      entries[key] = snapshot
      entries = entries.to_a.last(MAX_BASELINE_RECORDS).to_h
      Master::Io::AtomicWrite.write_atomic(
        BASELINE_FILE, JSON.generate("version" => 2, "entries" => entries), mode: 0o600
      )
    end

    PASS_PROVEN_TREES = %w[MASTER OPENBSD RAILS].freeze

    def verification_stages(target, stale_ok: false)
      trees = trees_for_target(target)
      selected = stages(scan_only: true, trees:, stale_ok:, strict_inconclusive: true).reject { |stage| stage.name == "council" }
      # The /fix pass owns lexical observation, repair and re-observation itself.
      # Calling the lexical ladder here starts another /fix preview, which then
      # builds a second full scanner before the first pass can repair anything.
      # Keep one lexical owner: FixLoop. The remaining verification stages prove
      # the surfaces FixLoop does not measure directly.
      if (trees - PASS_PROVEN_TREES).empty?
        selected = selected.reject { |stage| %w[lexical suites].include?(stage.name) }
      end
      # The visual lane's own sweep, taken before its repairs and again after them, is its proof;
      # the source stage would render the same routes twice more around it.
      selected = selected.reject { |stage| stage.name == "source" } if Master::Fix::WorkLane.visual?
      # Verification is measurement only. Every selected stage is scan-only;
      # a verification tail must never become a second repair pass under
      # another name. Council stays excluded because provider availability is
      # not a source-tree proof and can be separately reported by /fix --dry-run --critique.
      only = verification_only
      if only.empty?
        # The register measures the same structural anchors, corpus floor,
        # shape counts and duplicate sets. Do not run both instruments twice
        # on the default repair ladder. Explicit stage selection stays exact.
        return selected.reject { |stage| stage.name == "sprawl" } if selected.any? { |stage| stage.name == "ratchets" }

        return selected
      end

      all_proof_stages = stages(scan_only: true, trees: TREES).map(&:name).reject { |name| name == "council" }
      unknown = only - all_proof_stages
      raise InvalidVerificationScope, "unknown/non-proof stage(s): #{unknown.join(", ")}" if unknown.any?

      missing = only - selected.map(&:name)
      if missing.any?
        raise InvalidVerificationScope,
              "stage(s) #{missing.join(", ")} do not apply to target #{target.inspect}; no proof was run"
      end

      selected.select { |stage| only.include?(stage.name) }
    end

    # MASTER_FIX_CHECK_STAGES=lexical,openbsd limits the verification ladder to those stages.
    # The Rails "source" stage boots the apps and runs the rendered checks, about twenty-five
    # minutes before the first repair; a source-only run names the stages it wants instead.
    # The same list picks the baseline's stages and the closing verification's, so the
    # regression check always compares like with like.
    def verification_only
      ENV.fetch("MASTER_FIX_CHECK_STAGES", "").split(/[,\s]+/).reject(&:empty?)
    end

    # No list means every stage; a list means only the named ones.
    def verification_stage?(name)
      only = verification_only
      only.empty? || only.include?(name.to_s)
    end

    # Paths in another of the four trees are another writer's: named and dropped. The measured trees
    # and anything at the repository root still count, since no other tree's owner writes there.
    def inside_trees(paths, trees)
      others = TREES - trees
      outside, inside = Array(paths).partition { |path| others.any? { |tree| path.start_with?("#{tree}/") } }
      unless outside.empty?
        Master::Trace::Dmesg.status("baseline0", "another writer changed #{outside.size} path(s) outside #{trees.join(", ")} " \
                                                 "during the baseline: #{outside.first(5).join(", ")}")
      end
      inside
    end

    def trees_for_target(target)
      text = target.to_s.strip
      tree_names = text.split(/[,\s]+/).reject(&:empty?).map(&:upcase).uniq.sort
      return TREES if tree_names == TREES.sort

      relative = text.delete_prefix("../")
      abs = case relative.upcase
            # The CLI runs from MASTER: an omitted target or "." means this
            # tree, not the repository root. Whole-repo work stays explicit.
            when "", ".", "MASTER" then MASTER
            when "ALL", "EVERYTHING" then ROOT
            when "RAILS" then File.join(ROOT, "RAILS")
            when "OPENBSD" then File.join(ROOT, "OPENBSD")
            when "STUDIO" then File.join(ROOT, "STUDIO")
            when "BIZ" then File.join(ROOT, "BIZ")
            else File.expand_path(relative, ROOT)
            end
      return TREES if abs == ROOT
      return ["RAILS"] if abs == File.join(ROOT, "RAILS") || abs.start_with?("#{File.join(ROOT, "RAILS")}/")
      return ["OPENBSD"] if abs == File.join(ROOT, "OPENBSD") || abs.start_with?("#{File.join(ROOT, "OPENBSD")}/")
      return ["STUDIO"] if abs == File.join(ROOT, "STUDIO") || abs.start_with?("#{File.join(ROOT, "STUDIO")}/")
      return ["BIZ"] if abs == File.join(ROOT, "BIZ") || abs.start_with?("#{File.join(ROOT, "BIZ")}/")
      return ["MASTER"] if abs == MASTER || abs.start_with?("#{MASTER}/")

      # Check targets like `lib/io` are MASTER-relative shorthand when the
      # operator is invoked from the repository root. Keep the governed-tree
      # boundary strict while resolving that intentional CLI form first.
      master_relative = File.expand_path(target.to_s, MASTER)
      return ["MASTER"] if File.file?(master_relative) || File.directory?(master_relative)

      Master::Trace::Dmesg.status("check0", "target outside pub5 trees, #{target}")
      raise ArgumentError, "target outside pub5 trees: #{target}"
    end

    def run(scan_only:, only: nil, list: false, trees: nil)
      trees = normalise_trees(trees)
      all = stages(scan_only:, trees:)
      selected = only&.any? ? all.select { |stage| only.include?(stage.name) } : all
      if selected.empty?
        Master::Trace::Dmesg.status("check0", "no stage named #{only.join(", ")}, have #{all.map(&:name).join(", ")}")
        return 1
      end
      return explain(selected, scan_only:, trees:) if list

      report(selected, scan_only:, trees:)
    end

    # An unknown tree name is refused. The whole point of --tree is to run less,
    # so a typo that quietly narrowed the ladder to nothing would report a clean
    # repo on the strength of having measured none of it.
    def normalise_trees(trees)
      named = Array(trees).flat_map { |value| value.to_s.split(",") }.map(&:upcase).reject(&:empty?)
      return TREES if named.empty?

      unknown = named - TREES
      if unknown.any?
        Master::Trace::Dmesg.status("check0", "no tree named #{unknown.join(", ")}, have #{TREES.join(", ")}")
        raise ArgumentError, "no tree named #{unknown.join(", ")}"
      end
      named
    end

    def explain(selected, scan_only:, trees:)
      Master::Trace::Dmesg.attach(
        "check0", "master0",
        "#{scan_only ? "scan-only" : "full fix"}, #{selected.size} stages, #{trees.join(", ")}"
      )
      selected.each do |stage|
        unit = stage_unit(stage)
        detail = stage.mutates ? "#{stage.purpose}, writes" : stage.purpose
        Master::Trace::Dmesg.attach(unit, "check0", detail)
      end
      0
    end

    def report(selected, scan_only:, trees:, return_results: false)
      foreign = dirty
      mode = scan_only ? "scan-only, writes nothing" : "full fix, writes"
      Master::Trace::Dmesg.attach(
        "check0", "master0",
        "#{mode}, #{selected.size} stages, #{trees.join(", ")}"
      )
      announce_foreign(foreign)

      seen = foreign.dup
      results = selected.map do |stage|
        result = run_stage(stage, seen)
        seen |= result.changed
        result
      end
      status = summarise(results, foreign)
      @last_results = results
      return [status, results.flat_map(&:changed)] if return_results

      status
    end

    # Deterministic fixers precede proof of the resulting tree. Shape metrics
    # are observational; the sprawl stage checks anchors without changing the
    # baseline. The council runs last
    # because it is the only stage that costs money and the only one that
    # currently cannot answer — a tier with no answer must not stand between the
    # rest of the ladder and its verdict.
    # Narrowing by tree drops stages rather than shrinking them, because that is
    # what each stage is: the RAILS check runner has nothing to say about MASTER/tools,
    # and brgen's suite is not a MASTER session's business. Two stages stay
    # whole under every --tree — the ratchets and the sprawl census are
    # repo-wide measurements by definition, and both are cheap.
    def stages(scan_only:, trees: TREES, stale_ok: false, strict_inconclusive: false)
      scope = trees == TREES ? "all five governed trees" : trees.join(", ")
      [
        lexical_stage(scan_only:, trees:, scope:),
        rails_stage(scan_only:, trees:, strict_inconclusive:, pre_repair: stale_ok),
        openbsd_stage(trees:),
        rehearse_stage(trees:),
        suites_stage(trees:),
        ratchets_stage(trees:, stale_ok:),
        sprawl_stage(scan_only:),
        council_stage(scan_only:, trees:),
      ].compact
    end

    def lexical_stage(scan_only:, trees:, scope:)
      action = scan_only ? "measuring without writes" : "autofixing"
      Stage.new(
        name: "lexical",
        purpose: "law/ and the scan registry over #{scope}, #{action}",
        mutates: !scan_only,
        run: ->(progress) { check("--lexical-only", scan_only:, trees:, env: progress) },
      )
    end

    def rails_stage(scan_only:, trees:, strict_inconclusive: false, pre_repair: false)
      return unless trees.include?("RAILS")

      Stage.new(
        name: "source",
        purpose: "every RAILS check, source/rendered repair, then full Rails verification",
        mutates: !scan_only,
        run: -> { rails_verification(scan_only:, strict_inconclusive:, pre_repair:) },
      )
    end

    def openbsd_stage(trees:)
      return unless trees.include?("OPENBSD")

      Stage.new(
        name: "openbsd",
        purpose: "every OpenBSD config, shell and deploy check",
        mutates: false,
        run: -> { openbsd_checks },
      )
    end

    # The deploy checks that need no Rails boot, in seconds, so a moved path or a
    # stale mirror list fails here and not forty minutes into a run on vm23.
    def rehearse_stage(trees:)
      return unless trees.include?("OPENBSD") || trees.include?("RAILS")

      Stage.new(
        name: "rehearse",
        purpose: "the deploy rehearsal: CI lints and the static deploy contracts (OPENBSD/bin/rehearse)",
        mutates: false,
        run: -> { capture(RUBY, File.join(ROOT, "OPENBSD", "bin", "rehearse"), chdir: ROOT) },
      )
    end

    def suites_stage(trees:)
      Stage.new(
        name: "suites",
        purpose: suite_purpose(trees),
        mutates: false,
        run: -> { suites(trees) },
      )
    end

    def suite_purpose(trees)
      scope = trees == TREES ? "all five governed trees" : trees.join(", ")
      "complete test suites over #{scope}"
    end

    # A narrower check measures only its trees' ceilings: a MASTER proof spent fifteen
    # minutes scanning every RAILS view for design_baseline, which no MASTER edit moves.
    # Pre-repair uses exact receipts only; missing groups are inconclusive.
    # Closing proof runs without the cache-only restriction.
    def ratchets_stage(trees:, stale_ok: false)
      scope = trees == TREES ? [] : ["--trees=#{trees.join(",")}"]
      scope << "--cached-only" if stale_ok

      Stage.new(
        name: "ratchets",
        purpose: "every recorded ceiling, current beside it#{stale_ok ? ", pre-repair exact receipts only" : ""}",
        mutates: false,
        run: -> { measure_ratchets(scope, pre_repair: stale_ok) },
      )
    end

    def measure_ratchets(scope, pre_repair:)
      timeout = pre_repair ? [child_timeout_s, 90].min : child_timeout_s
      ok, body, code = capture(RUBY, File.join(MASTER, "bin", "operator"), "measure", "--deep", *scope,
                              timeout_s: timeout)
      return [ok, body, code] unless pre_repair && code == 124

      [false, body + ["pre-repair ratchets inconclusive after #{timeout}s; final proof still required"], 3]
    end

    def sprawl_stage(scan_only:)
      Stage.new(
        name: "sprawl",
        purpose: "structural anchors and advisory shape measurements",
        mutates: false,
        run: -> { sprawl(scan_only:) },
      )
    end

    def council_stage(scan_only:, trees:)
      Stage.new(
        name: "council",
        purpose: "/fix --dry-run --critique, then the panel's picks back through the runtime",
        mutates: council_fix?(scan_only:),
        run: -> { council(scan_only:, trees:) },
      )
    end

    # /fix --dry-run --critique IS the council: dispatch_critique hands the path to
    # Review::Council::Critique, which runs the persona panel, the adversarial
    # round and the cherry-pick. A second one here is a second debate.
    def council(scan_only:, trees: TREES)
      ok, body, exitstatus = check("--semantic-only", scan_only:, trees:)
      # Exit 3 is the panel saying it reached nobody — today, four personas
      # against a provider out of credit. Straight through, so the summary
      # reports the tier as skipped and the run refuses to call itself clean.
      return [ok, body, exitstatus] unless ok

      picks = cherry_picks
      return [true, body + ["council: no cherry-picks to act on"], 0] if picks.empty?
      return act_on(picks, body) if council_fix?(scan_only:)

      noted = picks.map { |pick| "council: pick - #{pick}" }
      [true, body + noted + ["council: #{picks.size} pick(s) recorded, none acted on here"], 0]
    end

    # A pick is a sentence, not a diff, so it goes to the instruction surface.
    # `bin/master "<pick>"` is the runtime with the whole repo in reach; /fix
    # takes a path, applies deterministic transforms, and cannot read an argument.
    def act_on(picks, body)
      acted = picks.first(PICK_BUDGET).map do |pick|
        ok, out, = capture(RUBY, File.join(MASTER, "bin", "master"), pick)
        ["#{ok ? "implemented" : "REFUSED"}: #{pick}", out.last(3)]
      end
      failed = acted.count { |line, _| line.start_with?("REFUSED") }
      lines = body + acted.flat_map { |line, out| ["council: #{line}", *out.map { |o| "council|   #{o}" }] }
      lines << "council: #{acted.size} of #{picks.size} pick(s) acted on, #{failed} refused"
      [failed.zero?, lines, failed.zero? ? 0 : 1]
    end

    # The check ladder's semantic stage invokes the general council reading.
    # Harvests for UI, sound and other review modes are separate inputs and must
    # never become executable picks for this stage.
    def cherry_picks = picks_in(File.join(MASTER, ".master", "critiques"), mode: :general)

    def picks_in(dir, mode: :general)
      slug = mode.to_s.gsub(/[^a-z0-9]+/i, "_").downcase
      latest = File.join(dir, "#{slug}_latest.md")
      return [] unless File.file?(latest)

      section = File.read(latest).split("## cherry-picked", 2)[1].to_s
      return [] if section.empty?

      section.lines.filter_map { |line| line.strip[/\A-\s+(.+)\z/, 1] }.reject(&:empty?)
    rescue StandardError => e
      raise "council: harvest under #{dir} unreadable: #{e.class}: #{e.message}"
    end

    # Never in scan-only: that mode's promise is a shared checkout untouched.
    # PUB5_CHECK_COUNCIL_FIX=0 turns it off in full-fix too, for a run where the
    # panel argues and nothing moves.
    def council_fix?(scan_only:)
      !scan_only && ENV.fetch("PUB5_CHECK_COUNCIL_FIX", "1") != "0"
    end

    def strict_env
      Operator::StrictMode.flags
    end

    def check(tier, scan_only:, trees: TREES, env: {})
      scope = trees == TREES ? [] : ["--tree=#{trees.join(',')}"]
      capture(RUBY, File.join(MASTER, "bin", "check"), tier, *scope, *(scan_only ? ["--scan-only"] : []), env:)
    end

    # CHECK_AUTOFIX defaults to on; naming it keeps scan-only honest either way.
    # Under the Ruby the repo pins, as the app suites below run. runner.rb refuses
    # any other, so launched with this process's Ruby every check was skipped and
    # the stage reported one refusal as its whole result.
    # `surfaces` (app names) narrows the rendered sweep through runner.rb's CHECK_SURFACES.
    def rails_checks(scan_only:, strict_inconclusive: false, surfaces: nil, pre_repair: false)
      fixed = rails_checks_env(scan_only:, strict_inconclusive:, surfaces:)
      key = scan_only && rails_checks_key(fixed)
      kept = key && @rails_checks_kept&.fetch(key, nil)
      if kept
        Master::Trace::Dmesg.status("check0", "rails checks reused, proof inputs unchanged since they ran")
        return kept
      end

      reading = CheckHeartbeat.around("rails checks") do |progress|
        capture(RUBY, File.join(MASTER, "checks", "runner.rb"), "--all",
                chdir: File.join(ROOT, "RAILS"), env: fixed.merge(progress),
                timeout_s: (pre_repair ? [child_timeout_s, 90].min : nil))
      end
      if key && [0, 1].include?(reading.last) && !pre_repair_incomplete? && key == rails_checks_key(fixed)
        keep_rails_checks(key, reading)
      end
      reading
    end

    # A proof cannot pass a check that measured nothing. The normal contribution
    # mode remains permissive; /fix opts into strict inconclusive handling here
    # because this child environment is constructed explicitly.
    def rails_checks_env(scan_only:, strict_inconclusive:, surfaces:)
      env = strict_env.merge("CHECK_AUTOFIX" => scan_only ? "0" : "1", **Master::Fix::WorkLane.check_env)
      env["CHECK_SURFACES"] = Array(surfaces).join(",") if Array(surfaces).any?
      env["CHECK_STRICT_INCONCLUSIVE"] = "1" if strict_inconclusive
      env
    end

    def keep_rails_checks(key, reading)
      @rails_checks_kept = key ? { key => reading } : nil
      nil
    end

    # The pre-repair baseline's source stage and the first pass's proof baseline both ran
    # runner.rb --all read-only on the same bytes (2026-11-26: two 20-minute sweeps back to
    # back). A scan-only reading stands while RAILS's content and the child env are unchanged;
    # the last one is kept, in this process only. MASTER_PROOF_STORE=0 measures every time.
    def rails_checks_key(env)
      return if ENV["MASTER_PROOF_STORE"] == "0"

      # An alternate registry may live outside the checkout. Do not reuse
      # the default runner's evidence for it.
      return if env.key?("CHECKS_FILE") || ENV.key?("CHECKS_FILE")

      [baseline_key("RAILS", trees: ["RAILS"], selection: ["source"]), env.sort]
    rescue StandardError => e
      Master::Trace::Dmesg.status("check0", "rails checks reuse off, RAILS fingerprint unreadable: #{e.class}")
      nil
    end

    # The repair-aware runner owns deterministic source/rendered corrections;
    # premerge is the read-only proof that every Rails test, coverage dimension
    # and PWA/runtime check survives the repaired tree.
    def rails_verification(scan_only:, strict_inconclusive: false, pre_repair: false)
      ok, body, status = rails_checks(scan_only:, strict_inconclusive:, pre_repair:)
      return [ok, body, status] unless ok

      premerge = File.join(MASTER, "tools", "rails", "premerge.rb")
      return [false, body + ["rails premerge missing: #{premerge}"], 1] unless File.file?(premerge)

      verified, verification_body, verification_status = CheckHeartbeat.around("rails premerge") do |_progress|
        capture(RUBY, premerge, chdir: File.join(ROOT, "RAILS"), env: strict_env.merge("MASTER_FIX_VERIFY" => "1"),
                timeout_s: (pre_repair ? [child_timeout_s, 90].min : nil))
      end
      [verified, body + ["rails premerge: #{verified ? "ok" : "FAIL"}"] + verification_body, verification_status]
    end

    def openbsd_checks
      capture(RUBY, File.join(ROOT, "OPENBSD", "mirror", "bin", "check-openbsd"),
              chdir: ROOT, env: strict_env)
    end

    # Whole suites, not the ones the diff touches: a green over hand-picked tests
    # is unmeasured. This is `bin/operator test`'s mapping with every path in it.
    # The fifth element is the tree the suite proves, so --tree can drop the ones
    # that prove another. It is not derivable from the working directory: MASTER/tools'
    # suite runs from MASTER, because the rake task lives there.
    def suite_jobs(trees = TREES)
      [
        ["MASTER", [RUBY, File.join(MASTER, "bin", "check"), "--profile=ci"], MASTER, {}, "MASTER"],
        ["RAILS contracts", [RUBY, "test/run_all.rb"], File.join(ROOT, "RAILS"), {}, "RAILS"],
        *%w[brgen amber bsdports mrdamascy].map do |app|
          ["#{app} CI", [RUBY, "bin/ci"], File.join(ROOT, "RAILS", app), {}, "RAILS"]
        end,
        # Restored source-only apps are tested, but remain outside apps.yml and
        # the production deploy matrix until separately approved.
        *%w[hjerterom mytoonz].map do |app|
          ["#{app} source CI", [RUBY, "bin/ci"], File.join(ROOT, "RAILS", app), {}, "RAILS"]
        end,
        ["OPENBSD", [RUBY, "test/run_all.rb"], File.join(ROOT, "OPENBSD"), {}, "OPENBSD"],
        ["tools", [RUBY, "-S", "rake"], File.join(MASTER, "tools"), {}, "MASTER", true],
        ["STUDIO media", [RUBY, "-S", "rake", "-f", "replicate/Rakefile", "test"], File.join(ROOT, "STUDIO"), {}, "STUDIO", true],
        ["BIZ documents", ["node", File.join(ROOT, "BIZ", "tools", "bp_check.mjs")],
         File.join(ROOT, "BIZ"), { "BIZ_OUT_DIR" => File.join(ROOT, "BIZ") }, "BIZ"],
      ].select { |job| trees.include?(job[4]) }
    end

    def suites(trees = TREES)
      jobs = suite_jobs(trees)
      if jobs.empty?
        return [false, ["suites: no suite jobs registered for #{trees.join(", ")}"], 1]
      end

      results = jobs.map do |name, cmd, dir, env, _tree, unbundled|
        timeout_s = suite_timeout_s(name)
        Master::Trace::Dmesg.status("suite0", "#{name} starting, timeout #{timeout_s}s")
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        ok, out, exit_status = capture(
          *cmd, chdir: dir, env:, unbundled:, timeout_s:, label: name, heartbeat_unit: "suite0"
        )
        elapsed = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round
        state = if ok
                  :pass
                elsif exit_status == 3
                  :inconclusive
                elsif exit_status == 124
                  :timeout
                else
                  :fail
                end
        Master::Trace::Dmesg.status("suite0", "#{name} #{state}, elapsed #{elapsed}s")
        [name, state, out, exit_status]
      end

      failed = results.select { |_, state, _, _| state == :fail }
      timed_out = results.select { |_, state, _, _| state == :timeout }
      inconclusive = results.select { |_, state, _, _| state == :inconclusive }
      passed = results.count { |_, state, _, _| state == :pass }
      body = results.map { |name, state, _, _| "#{name}: #{state.to_s.upcase}" }
      unproven = results.reject { |_, state, _, _| state == :pass }
      body += unproven.flat_map do |name, _, output, _|
        Array(output).last(12).map { |line| "#{name}| #{line}" }
      end
      body << "suites: #{passed}/#{results.size} passed, #{failed.size} failed, " \
              "#{timed_out.size} timed out, #{inconclusive.size} inconclusive"

      status = if failed.any?
                 1
               elsif timed_out.any?
                 124
               elsif inconclusive.any?
                 3
               else
                 0
               end
      [status.zero?, body, status]
    end

    # A census describes structure. It never rewrites the baseline during an
    # ordinary repair. An explicit strict audit retains historical thresholds.
    def sprawl(scan_only:)
      census = [RUBY, File.join(MASTER, "lib", "operator", "sprawl_census.rb")]
      census_ok, census_body, census_code = capture(*census)
      dup_ok, dup_body, dup_code = capture(RUBY, File.join(MASTER, "tools", "audit", "dup_census.rb"))
      ok = census_ok && dup_ok
      codes = [census_code, dup_code]
      code = ok ? 0 : (codes.find { |value| [3, 124].include?(value) } || 1)
      verdict = "sprawl: #{ok ? "measured (shape advisory unless strict)" : "measurement or required check failed"}"
      [ok, census_body + dup_body + [verdict], code]
    end

    # Every stage child is a Ruby that activates its own bundle, often a
    # different Ruby: a parent on MASTER's private store handed rbenv's ruby
    # Homebrew's bundler/setup in RUBYOPT and asked for bundler 4.0.11, which it
    # does not have, and the child exited 1 before its first line. Nor does a
    # check stage need the parent's lock: a descriptor number without the
    # descriptor is a poisoned inheritance path, so the caller cannot pass it.
    def stage_child_env(env)
      foreign = Master::Fix::RailsApp::FOREIGN_BUNDLE.to_h { |key| [key, nil] }

      foreign.merge("MASTER_INTERNAL_CHILD" => "1", "MASTER_CONTROL_PLANE" => "0")
             .merge(env)
             .merge("MASTER_PROCESS_LOCK_FD" => nil)
    end

    # [ok, body, exitstatus] — the status, because 3 is a third state a boolean
    # cannot carry.
    #
    # Every stage is a child process, and that nesting stays. The process is what
    # gives a stage its own exit status, bin/check --ladder's stage timeouts and a window
    # for attributing changed files; running stages in-process saves boot time
    # and loses all three.
    def capture(*cmd, chdir: MASTER, env: {}, unbundled: false, timeout_s: nil,
                disk_poll_s: DISK_POLL_INTERVAL_S, label: nil, heartbeat_unit: "check0")
      timeout_s = child_timeout_s if timeout_s.nil?
      if (remaining = pre_repair_remaining)
        if remaining <= 0
          note_pre_repair_gap
          return [false, ["pre-repair allowance exhausted; final proof required"], 3]
        end
        timeout_s = [timeout_s, remaining].min
      end
      paths = [ROOT, chdir, Dir.tmpdir]
      display = label.to_s.empty? ? nil : "#{label}: "
      Master::Trace::Dmesg.status(heartbeat_unit, "#{label} running") if label
      failure = capture_disk_preflight(paths:, display:, label:, heartbeat_unit:)
      return failure if failure

      ok, output, exitstatus = capture_command(
        cmd, chdir:, env:, unbundled:, timeout_s:, paths:, disk_poll_s:,
        display:, label:, heartbeat_unit:
      )
      note_pre_repair_gap if [3, 124].include?(exitstatus)
      [ok, output.lines.map(&:rstrip).reject(&:empty?), exitstatus]
    rescue StandardError => error
      [false, ["#{error.class}: #{error.message}"], 1]
    end

    def capture_disk_preflight(paths:, display:, label:, heartbeat_unit:)
      initial = disk_state(paths)
      return unless initial[:critical]

      reason = "#{display}#{disk_stop_reason(initial, prefix: "disk preflight")}"
      Master::Trace::Dmesg.status(heartbeat_unit, reason)
      [false, [reason], 1]
    end

    def capture_command(cmd, chdir:, env:, unbundled:, timeout_s:, paths:, disk_poll_s:,
                        display:, label:, heartbeat_unit:)
      runner = lambda do
        capture_child_process(
          cmd, chdir:, env:, timeout_s:, paths:, disk_poll_s:, display:, label:, heartbeat_unit:
        )
      end
      unbundled && defined?(Bundler) ? Bundler.with_unbundled_env { runner.call } : runner.call
    end

    def capture_child_process(cmd, chdir:, env:, timeout_s:, paths:, disk_poll_s:,
                              display:, label:, heartbeat_unit:)
      output = +""
      stop_lock = Mutex.new
      stopped = { reason: nil }
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      child_env = Master::Io::ProcessSpawn.environment(ENV.to_h.merge(stage_child_env(env)))
      Open3.popen2e(child_env, *cmd, chdir:, pgroup: true) do |stdin, stream, wait|
        stdin.close
        capture_child_session(
          output:, stream:, wait:, started:, timeout_s:, paths:, disk_poll_s:, display:,
          label:, heartbeat_unit:, stop_lock:, stopped:
        )
      end
    end

    def capture_child_session(output:, stream:, wait:, started:, timeout_s:, paths:, disk_poll_s:,
                              display:, label:, heartbeat_unit:, stop_lock:, stopped:)
      budget = Master::Fix::RunBudget.current if defined?(Master::Fix::RunBudget)
      budget&.child_started!(wait.pid)
      watchdog = start_capture_watchdog(
        wait.pid, started:, timeout_s:, paths:, disk_poll_s:, display:, label:,
        heartbeat_unit:, stop_lock:, stopped:
      )
      stream.each_line { |line| forward_capture_line(output, line) }
      status = wait.value
      watchdog.kill if watchdog&.alive?
      watchdog&.join
      stopped_for = stop_lock.synchronize { stopped[:reason] }
      capture_child_outcome(status, output, stopped_for)
    ensure
      watchdog&.kill
      watchdog&.join
      budget&.child_finished!(wait.pid)
    end

    def start_capture_watchdog(pid, started:, timeout_s:, paths:, disk_poll_s:, display:,
                               label:, heartbeat_unit:, stop_lock:, stopped:)
      Thread.new do
        capture_child_watchdog(
          pid, started:, timeout_s:, paths:, disk_poll_s:, display:, label:,
          heartbeat_unit:, stop_lock:, stopped:
        )
      end
    end

    def capture_child_watchdog(pid, started:, timeout_s:, paths:, disk_poll_s:, display:,
                               label:, heartbeat_unit:, stop_lock:, stopped:)
      last_heartbeat = 0.0
      loop do
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        interval = disk_poll_s.to_f
        interval = [interval, timeout_s.to_f - elapsed].min if timeout_s
        sleep [interval, 0.01].max
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        if label && elapsed >= last_heartbeat + 28
          Master::Trace::Dmesg.status(heartbeat_unit, "#{label} running, elapsed #{elapsed.round}s")
          last_heartbeat = elapsed
        end
        reason = capture_watchdog_stop_reason(elapsed, timeout_s:, paths:, display:)
        next unless reason

        stop_lock.synchronize { stopped[:reason] ||= reason }
        terminate_child_group(pid)
        break
      end
    end

    def capture_watchdog_stop_reason(elapsed, timeout_s:, paths:, display:)
      return "#{display}check child timeout after #{timeout_s.to_f.round(1)}s" if timeout_s && elapsed >= timeout_s.to_f

      current = disk_state(paths)
      current[:critical] ? "#{display}#{disk_stop_reason(current, prefix: "disk guard")}" : nil
    end

    def forward_capture_line(output, line)
      output << line
      Master::Trace::Dmesg.terminal_write do |io|
        io.write(line)
        io.flush
      end
    end

    def capture_child_outcome(status, output, stopped_for)
      if stopped_for
        output << "#{stopped_for}\n"
        [false, output, stopped_for.include?("check child timeout") ? 124 : 1]
      else
        [status.success?, output, status.exitstatus]
      end
    end

    def child_timeout_s
      value = Integer(ENV.fetch("PUB5_CHECK_CHILD_TIMEOUT_S", CHILD_TIMEOUT_S.to_s), exception: false)
      value&.positive? ? value : CHILD_TIMEOUT_S
    end

    def suite_timeout_s(name)
      env_name = "PUB5_CHECK_TIMEOUT_#{name.upcase.gsub(/[^A-Z0-9]+/, "_")}"
      fallback = SUITE_TIMEOUTS.fetch(name, child_timeout_s)
      value = Integer(ENV.fetch(env_name, fallback.to_s), exception: false)
      value&.positive? ? value : fallback
    end

    # Use the same resource budget and critical floor as /fix. Check every volume
    # that can hold source, temporary artifacts or evidence; an unknown reading
    # blocks a new child instead of allowing it to exhaust the filesystem.
    def disk_state(paths)
      budget = Master::Fix::ResourceBudget.new(root: ROOT)
      readings = Array(paths).uniq.map { |path| budget.disk_free_gb_for(path) }
      return { free_gb: nil, critical: true } if readings.empty? || readings.any?(&:nil?)

      free_gb = readings.min
      { free_gb:, critical: budget.disk_critical?({ values: { disk_free_gb: free_gb } }) }
    rescue StandardError => e
      Master::Trace::Dmesg.status("check0", "disk state unreadable: #{e.class}: #{e.message}"[0, 200])
      { free_gb: nil, critical: true }
    end

    def disk_stop_reason(state, prefix:)
      free_gb = state[:free_gb]
      return "#{prefix}: free space could not be measured; refusing to run a child" if free_gb.nil?

      "#{prefix}: #{free_gb} GB free, below the configured critical disk floor"
    end

    def terminate_child_group(pid)
      Process.kill("TERM", -pid)
      sleep 2
      Process.kill("KILL", -pid)
    rescue Errno::ESRCH
      nil
    end

    # Untracked files count: a stage that drops a new file in is a stage that
    # changed the tree, and much of the damage this chain attributes arrives so.
    def dirty
      out, status = Master::Io::Exec.capture2e("git", "status", "--porcelain=v1", "-z", chdir: ROOT)
      raise "check: git status failed: #{out.to_s.strip}" unless status.success?

      parse_dirty_paths(out)
    end

    def parse_dirty_paths(output)
      entries = output.to_s.split("\0")
      paths = []
      index = 0

      while index < entries.size
        entry = entries[index]
        break if entry.empty?

        status = entry[0, 2].to_s
        path = entry[3..].to_s
        paths << path unless path.empty?

        if status.match?(/[RC]/)
          index += 1
          renamed_path = entries[index].to_s
          paths << renamed_path unless renamed_path.empty?
        end
        index += 1
      end

      paths
    end

    # The instrument's own summary line, not the last line printed — the rule
    # tools/sweep.rb learned when design_baseline printed its verdict above its
    # detail and "last line" read a detail row as the verdict.
    def verdict(body)
      lines = Array(body).map(&:to_s)
      aggregate = lines.reverse.find { |line| line.match?(%r{\Achecks\d+ at rails: \d+ pass, \d+ fail\b}i) }
      return aggregate.strip if aggregate

      failed = lines.reverse.find do |line|
        line.match?(%r{\A[a-z][a-z_0-9]*:\s.*\b(?:failed|inconclusive|blocked|error)\b}i)
      end
      summary = lines.reverse.find { |line| line.match?(%r{\A[a-z][a-z_0-9]*:\s}) }
      (failed || summary || lines.last).to_s.strip
    end

    # The seam to the council's own diagnosis, not invented here.
    # Deliberation#failure_reason slugs each persona's failure and quorum_error
    # tallies them ("quorum not reached (2/26) — 24x insufficient_credits");
    # bin/check --ladder matches that on INCONCLUSIVE and --semantic-only returns 3 rather
    # than aborting. The reason arrives in the stage's verdict line, so this only
    # reads the status, and a richer predicate later changes this method alone.
    def classify(ok, exitstatus)
      return "ok" if ok
      return "skipped" if exitstatus == 3

      "failed"
    end

    def run_stage(stage, seen)
      if (budget = Thread.current[:master_pre_repair_budget])
        budget[:incomplete] = false
        if pre_repair_remaining <= 0
          note_pre_repair_gap
          reason = "pre-repair allowance exhausted; final proof required"
          return Result.new(stage: stage.name, state: "skipped", summary: reason, changed: [], body: [reason])
        end
      end
      unit = stage_unit(stage)
      Master::Trace::Dmesg.attach(
        unit, "check0",
        stage.mutates ? "#{stage.purpose}, writes" : stage.purpose
      )
      # A stage captures its output and can run for minutes; the heartbeat says which
      # stage is still running and for how long, in the stage's own unit.
      ok, body, exitstatus = CheckHeartbeat.around(stage.name, unit:) do |progress|
        stage.run.arity.zero? ? stage.run.call : stage.run.call(progress)
      end
      changed = dirty - seen
      state = classify(ok, exitstatus)
      state = "skipped" if pre_repair_incomplete? || (pre_repair_remaining && exitstatus == 124)
      state = "failed" if changed.any? && !stage.mutates
      summary = verdict(body)
      Master::Trace::Dmesg.status(unit, "#{state}, #{summary}")
      detail = body.last(state == "ok" ? 0 : 12)
      Master::Trace::Dmesg::Report.print(unit, detail.join("\n"), parent: "check0") unless detail.empty?
      announce_changed(unit, stage, changed)
      Result.new(stage: stage.name, state:, summary:, changed:, body:)
    end

    def stage_unit(stage)
      {
        "lexical" => "law0",
        "source" => "source0",
        "openbsd" => "openbsd0",
        "suites" => "suite0",
        "ratchets" => "ratchet0",
        "sprawl" => "sprawl0",
        "council" => "council0",
      }.fetch(stage.name) { "#{stage.name}0" }
    end

    def announce_foreign(foreign)
      if foreign.empty?
        Master::Trace::Dmesg.status("check0", "tree clean at start, all changes below are this run")
        return
      end

      Master::Trace::Dmesg.attach("foreign0", "check0", "#{foreign.size} pre-existing change(s), left untouched")
      foreign.first(20).each { |path| Master::Trace::Dmesg.status("foreign0", path) }
      more = foreign.size - 20
      Master::Trace::Dmesg.status("foreign0", "#{more} more") if more.positive?
    end

    def announce_changed(unit, stage, changed)
      return if changed.empty?

      label = stage.mutates ? "changed by #{stage.name}" : "changed by non-mutating stage"
      Master::Trace::Dmesg.status(unit, "#{changed.size} file(s), #{label}")
      changed.first(30).each do |path|
        detail = path.match?(GENERATED) ? "#{path}, generated, revert" : path
        Master::Trace::Dmesg.status(unit, detail)
      end
      more = changed.size - 30
      Master::Trace::Dmesg.status(unit, "#{more} more") if more.positive?
    end

    def summarise(results, foreign)
      changed = results.flat_map(&:changed)
      generated = changed.grep(GENERATED)
      clean = results.count { |result| result.state == "ok" }
      skipped = results.count { |result| result.state == "skipped" }
      failed = results.count { |result| result.state == "failed" }

      Master::Trace::Dmesg.status(
        "check0",
        "#{clean} clean, #{failed} failed, #{skipped} skipped, #{changed.size} changed, #{foreign.size} foreign",
      )
      results.select { |r| r.state == "skipped" }.each do |r|
        Master::Trace::Dmesg.status("check0", "#{r.stage}, skipped, #{r.summary}")
      end
      results.select { |r| r.state == "failed" }.each do |r|
        Master::Trace::Dmesg.status("check0", "#{r.stage}, failed, #{r.summary}")
      end
      generated.each do |path|
        Master::Trace::Dmesg.status("check0", "generated file rewritten, revert, #{path}")
      end

      return 1 if results.any? { |r| r.state == "failed" } || generated.any?
      return 3 if results.any? { |r| r.state == "skipped" }

      Master::Trace::Dmesg.status("check0", "clean")
      0
    end
  end
end
