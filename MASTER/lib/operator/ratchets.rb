# frozen_string_literal: true

require "rbconfig"
require_relative "../io/exec"
require_relative "ratchet_cache"

# Every ratchet in the repo, in one place, with its current value beside its
# recorded one.
#
# The truth was spread across ten instruments — rake selftest, rake selfcheck,
# lint:spine, four Operator::*Lint modules, checks/data/css_budget.yml,
# coverage_ratchet_test.rb and file_length_ratchet_test.rb — each with its own
# invocation and its own idea of where the number lives. On 2026-08-11 four of
# them were stale and were found by accident, one at a time, while doing unrelated
# work. A register nobody can read in one pass is a register nobody reads.
#
# Historical comparisons report movement in both directions. Normal repair
# blocks required regressions, not shape metrics or favorable movement.
# Use --strict for an exact historical baseline audit.
#
#   MASTER/bin/operator measure            # fast: pure-Ruby lints + declared ceilings
#   MASTER/bin/operator measure --deep     # + the scans that cost minutes
#   MASTER/bin/operator measure --json
#   MASTER/bin/operator measure --why <row>    the members behind one number
#   MASTER/bin/operator measure --since <ref>  every recorded ceiling's delta
#
# --why exists because a bare integer cannot be acted on. "OVER +826" names no
# file, so a session that has just moved a ceiling cannot tell whether the move
# is its own. Every row that can enumerate its population now carries it, and it
# carries the SAME list the count came from rather than a second reading of the
# same census — a member list computed a second way buys a disagreement, which
# is the defect this whole file exists to catch.
#
# --since reads the recorded ceilings out of git rather than re-running the
# census at another commit. Re-running needs a checkout of that commit, and a
# detached worktree cannot `require "master"` (measured 2026-08-15; the note on
# Row#ok? below is what that cost). The ceilings ARE the record: nearly every
# row in this register sits exactly at its ceiling, so the ceiling at <ref> is
# the value at <ref>, and `git show` answers it for the price of a subprocess.
#
# Fast means "reads files"; deep means "runs a scanner". The one exception is a
# batched `git check-ignore` per tree, four subprocesses that cost milliseconds
# and answer a question no amount of file reading can: which paths on disk this
# repository already considers disposable. Fast mode stays cheap enough to run
# before every commit.

require "json"
require "yaml"

module Operator
  module Ratchets
    ROOT = File.expand_path("../../..", __dir__)
    RAILS = File.join(ROOT, "RAILS")
    RUBY = RbConfig.ruby
    MASTER = File.join(ROOT, "MASTER")

    # name, current, ceiling, and how to read it again. `direction` is what the
    # number is allowed to do: :down for a ratchet, :fixed for an invariant.
    #
    # `members` is the population the number counts, carried out of the same call
    # that produced the count. Not recomputed on demand: a member list read a
    # second way is a second implementation of the measurement, and this file
    # exists because two of those disagreed (see file_length_rows below). A row
    # that genuinely cannot enumerate itself leaves it nil and --why says so.
    Row = Struct.new(:name, :current, :ceiling, :direction, :source, :note, :members, keyword_init: true) do
      def readable? = !current.nil? && !ceiling.nil?

      # Selfcheck reports an observation, not a second recorded ratchet.
      def observed? = name == "selfcheck" && current.is_a?(Integer) && current >= 0 && ceiling.nil? && note == "no recorded ceiling"

      def over? = readable? && current > ceiling
      def slack? = readable? && current < ceiling

      def state
        return "observed" if observed?
        return "unreadable" unless readable?
        return "OVER +#{current - ceiling}" if over?
        return "SLACK -#{ceiling - current}" if slack?

        "at"
      end

      # An unreadable ratchet is not a passing ratchet.
      #
      # `state` has always had a word for `current.nil?` — "unreadable" — while
      # `ok?` said `!over? && !slack?`, and both of those are false when there is
      # no number, so a row that could not be measured reported as fine. That is
      # the shape of every defect this file exists to catch: the instrument goes
      # blind and the check goes green. Seen 2026-08-15 running the ratchets from
      # a detached worktree, where `require "master"` does not resolve and the
      # spine row vanished from the output entirely rather than failing.
      def ok? = readable? && !over? && !slack?

      # Counts of files, names, lines and cosmetic structure are proxies, not
      # proof of a broken behavior. Keep them measurable and independently
      # auditable without blocking an otherwise valid repair.
      def advisory?
        name.to_s.match?(/\A(?:spine|growth|entrypoints|sprawl)(?:\.|\z)/) ||
          %w[command_surface name_candidates namespace dup_census file_length law_audit.saturated].include?(name)
      end

      def blocking?(strict: false)
        return true if note.to_s.match?(/\A(?:unreadable|INCONCLUSIVE|NOT_RUN)\b|stale receipt:/i)
        return false if advisory? && !strict
        return false unless readable?
        return !ok? if strict || direction == :fixed

        direction == :up ? slack? : over?
      end
    end

    module_function

    # trees, when given, leaves out the RAILS-only rows unless RAILS is named: the
    # lint ceilings, the CSS checks and design_baseline, which scans every view.
    def all(deep: false, trees: nil, stale_ok: false, cache_only: false)
      @law_audit = nil
      rails = trees.nil? || trees.include?("RAILS")
      rows = fast_rows(rails:, stale_ok:, cache_only:)

      # The placeholders only when the real numbers are not being fetched, or
      # every css_budget rule would appear twice under --deep.
      rows += deep && rails ? cached("css_constitution", %w[MASTER RAILS], stale_ok:, cache_only:) { css_constitution_rows } : css_budget_rows
      rows += deep_rows(rails:, stale_ok:, cache_only:) if deep
      rows.compact
    end

    def fast_rows(rails:, stale_ok: false, cache_only: false)
      spine_rows + master_yaml_rows(stale_ok:, cache_only:) + (rails ? rails_lint_rows : []) + pub5_growth_rows +
        entrypoint_rows + command_rows + name_rows + file_length_rows + coverage_rows
    end

    # Rules that reach no detector, and files that declare no namespace. Both
    # recompute the current value rather than reading the recorded one twice —
    # a row whose current IS its ceiling is a row that can never fail, which is
    # the shape of defect the rest of this file exists to catch.
    def master_yaml_rows(stale_ok: false, cache_only: false)
      [*cached("law_audit", AUDIT_TREES, stale_ok:, cache_only:) { law_reach_and_blind_rows + law_saturation_and_silent_rows }, *autofix_rows,
       *law_hygiene_rows_a, *law_hygiene_rows_b, *fixture_and_dep_rows,
       *cached("self_findings", SELF_FINDINGS_TREES, stale_ok:, cache_only:) { self_findings_rows }, *reach_rows, *namespace_rows,
       *sprawl_rows].compact
    end

    # The trees each cached group reads (RatchetCache). MASTER is always one: it holds the laws, the
    # scanners and the recorded ceilings every row compares against.
    AUDIT_TREES = %w[MASTER RAILS/__shared].freeze
    SELF_FINDINGS_TREES = %w[MASTER RAILS OPENBSD].freeze

    def cached(group, trees, stale_ok: false, cache_only: false, &)
      RatchetCache.fetch(group, trees:, stale_ok:, cache_only:, row_class: Row, &)
    end

    # One audit per measurement: law_audit.blind and law_audit.saturated each ran it whole, and a cold
    # audit costs about twenty minutes (1288 s and 980 s measured 2026-11-06 for the two groups).
    def law_audit_report
      require File.join(MASTER, "lib/operator/law_audit")
      @law_audit ||= Operator::LawAudit.audit
    end

    # Reach and fixture blindness are ratcheted; silent is observational because
    # zero findings can mean either a healthy corpus or an applicability gap.
    def law_reach_and_blind_rows
      [master_row("law_reach", "data/laws.yml", "rules no configuration can run") do
         require File.join(MASTER, "lib/operator/law_reach")
         unreachable = Operator::LawReach.unreachable
         [unreachable.size, Operator::LawReach.ceiling, unreachable]
       end,
       master_row("law_audit.blind", "data/laws.yml", "rules proved on input their subjects never get") do
         blind = law_audit_report[:fixture_blindness]
         [blind.size, Operator::LawAudit.ceilings.fetch("blind"), blind.map { |row| "#{row[:law]}: #{row[:detail]}" }]
       end]
    end

    def law_saturation_and_silent_rows
      # Silent rules are observation-only: zero findings can mean a healthy
      # corpus or an applicability gap, so they belong in LawAudit output rather
      # than a monotonic ceiling.
      [master_row("law_audit.saturated", "data/laws.yml", "rules flagging most of what they read") do
         saturated = law_audit_report[:saturation]
         [saturated.size, Operator::LawAudit.ceilings.fetch("saturated"),
          saturated.map { |row| format("%s: %d/%d files", row[:law], row[:hits], row[:applicable]) }]
       end]
    end

    def autofix_rows
      [master_row("autofix_reach.dangling", "data/autofix_reach.yml", "rules naming a transform nothing implements") do
         require File.join(MASTER, "lib/operator/autofix_reach")
         dangling = Operator::AutofixReach.dangling
         [dangling.size, Operator::AutofixReach.ceilings.fetch("dangling"),
          dangling.map { |row| "#{row[:id]} -> #{row[:transform]}" }]
       end,
       master_row("autofix_reach.bare_true", "data/autofix_reach.yml", "rules claiming a fix without naming it") do
         require File.join(MASTER, "lib/operator/autofix_reach")
         bare = Operator::AutofixReach.bare_true
         [bare.size, Operator::AutofixReach.ceilings.fetch("bare_true"), bare]
       end]
    end

    def law_hygiene_rows_a
      [master_row("law_hygiene.id_case_collisions", "data/laws.yml", "ids differing only by case") do
         require File.join(MASTER, "tools/audit/law_hygiene")
         collisions = Operator::LawHygiene.id_case_collisions
         [collisions.size, Operator::LawHygiene.ceilings.fetch("id_case_collisions"), collisions.map(&:to_s)]
       end,
       master_row("law_hygiene.alias_shadows_live_law", "data/laws.yml", "aliases naming a rule that still exists") do
         require File.join(MASTER, "tools/audit/law_hygiene")
         shadows = Operator::LawHygiene.alias_shadows_live_law
         [shadows.size, Operator::LawHygiene.ceilings.fetch("alias_shadows_live_law"), shadows.map(&:to_s)]
       end]
    end

    def law_hygiene_rows_b
      [master_row("law_hygiene.missing_metadata", "data/laws.yml", "rules with neither tier nor severity") do
         require File.join(MASTER, "tools/audit/law_hygiene")
         missing = Operator::LawHygiene.missing_metadata
         [missing.size, Operator::LawHygiene.ceilings.fetch("missing_metadata"), missing.map(&:to_s)]
       end,
       master_row("law_hygiene.cross_population_duplicates", "data/laws.yml", "one id with two detectors") do
         require File.join(MASTER, "tools/audit/law_hygiene")
         duplicates = Operator::LawHygiene.cross_population_duplicates
         [duplicates.size, Operator::LawHygiene.ceilings.fetch("cross_population_duplicates"), duplicates.map(&:to_s)]
       end,
       master_row("law_hygiene.statement_conflicts", "data/laws.yml", "one id, two statements") do
         require File.join(MASTER, "tools/audit/law_hygiene")
         conflicts = Operator::LawHygiene.statement_conflicts
         [conflicts.size, Operator::LawHygiene.ceilings.fetch("statement_conflicts"), conflicts.map(&:to_s)]
       end]
    end

    # The fourth hygiene check and the dep graph both reported a number that
    # nothing failed on. rule_hygiene warned on its own ceiling and ratchets
    # never carried the row; LawRegistryAudit reported dep_graph_gaps and no
    # ceiling anywhere read it.
    def fixture_and_dep_rows
      [master_row("law_fixture_debt", "data/laws.yml", "check Laws with no worked example") do
         $LOAD_PATH.unshift(File.join(MASTER, "lib")) unless $LOAD_PATH.include?(File.join(MASTER, "lib"))
         require "master"
         require "review/scan/law_tree"
         # A detector class is proved by its named test; a `check` carries its own two fixtures or names one.
         unfixtured = Master::Review::Scan::LawTree.definitions.select { |law| law.check && law.bad.nil? && !law.proved_by }
         [unfixtured.size, Master.law("law_ratchets", root: MASTER).dig("fixture_debt", "without_fixtures"),
          unfixtured.map { |law| law.id.to_s }]
       end,
       master_row("law_deps.ungraphed", "data/laws.yml", "registry rules absent from law_deps") do
         $LOAD_PATH.unshift(File.join(MASTER, "lib")) unless $LOAD_PATH.include?(File.join(MASTER, "lib"))
         require "master"
         audit = Master::Review::Scan::LawRegistryAudit.new(root: MASTER)
         ungraphed = audit.ungraphed_law_ids
         [ungraphed.size, Master.law("law_ratchets", root: MASTER).dig("deps", "ungraphed"), ungraphed.map(&:to_s)]
       end]
    end

    # The row above read "what our own rules find in our own trees" and
    # counted the law alone, so this second population counts the 145 rules
    # the scanner builds: law_audit runs them over a sixth of the tree and
    # measures blindness, and bin/operator check runs them over all four top-level trees
    # and records nothing.
    def self_findings_rows
      [master_row("self_findings.law", "data/self_findings.yml", "what the 122 laws find in our own trees") do
         require File.join(MASTER, "lib/operator/self_findings")
         found = Operator::SelfFindings.members
         [found.size, Operator::SelfFindings.ceiling, found]
       end,
       master_row("self_findings.registry", "data/self_findings.yml",
                  "what the scanner's own rules find, at error severity") do
         require File.join(MASTER, "lib/operator/self_findings")
         found = Operator::SelfFindings.registry_members
         [found.size, Operator::SelfFindings.registry_ceiling, found]
       end]
    end

    def reach_rows
      [master_row("dup_census", "data/dup_census.yml", "tracked files existing twice") do
         require File.join(MASTER, "tools/audit/dup_census")
         sets = Operator::DupCensus.sets
         [sets.size, Operator::DupCensus.ceiling, Operator::DupCensus.members(sets)]
       end,
       master_row("data_reach", "data/data_reach.yml", "data keys no code names") do
         require File.join(MASTER, "tools/audit/data_reach")
         unnamed = Operator::DataReach.unnamed
         [unnamed.size, Operator::DataReach.ceiling, unnamed]
       end]
    end

    def namespace_rows
      [master_row("namespace", "data/spine.yml", "files declaring no module or class") do
         require File.join(MASTER, "lib/operator/namespace_ratchet")
         flat = Operator::NamespaceRatchet.ceilings.keys.flat_map { |dir| Operator::NamespaceRatchet.flat_files(dir) }
         [flat.size, Operator::NamespaceRatchet.ceilings.values.sum, flat]
       end]
    end

    def sprawl_rows
      require File.join(MASTER, "lib/operator/sprawl_census")
      census = Operator::SprawlCensus
      census.check_corpus!
      missing = census.base_tree_findings
      raise "missing base tree anchors: #{missing.join(", ")}" if missing.any?

      members = {
        "lone_dirs" => census.lone_dirs,
        "stutter" => census.stutter,
        "vague_names" => census.vague_names,
        "tracked_files" => census.tracked_files,
        "tracked_directories" => census.tracked_directories,
      }
      ceilings = census.ceilings

      members.map do |kind, rows|
        master_row("sprawl.#{kind}", "data/sprawl_census.yml", "tracked files and directories across all four governed trees") do
          [rows.size, ceilings.fetch(kind), rows]
        end
      end
    rescue StandardError => e
      [unreadable_row("sprawl", "MASTER/data/sprawl_census.yml", "#{e.class}: #{e.message}")]
    end

    # A block may return [current, ceiling] or [current, ceiling, members]; the
    # third slot is the population the count came from, so --why reads the same
    # list rather than asking the census again.
    def master_row(name, relative, note)
      return unreadable_row(name, "MASTER/#{relative}", "measurement source missing") unless File.file?(File.join(MASTER, relative))

      current, ceiling, members = yield
      Row.new(name:, current:, ceiling:, direction: :down,
              source: "MASTER/#{relative}", note:, members:)
    rescue StandardError => e
      unreadable_row(name, "MASTER/#{relative}",
                     "#{e.class}: #{e.message.lines.first.to_s.strip[0, 120]} @ #{e.backtrace&.first.to_s.sub(MASTER, 'MASTER')}")
    end

    # MASTER: the spine ratchet, read from data/spine.yml.

    def spine_rows
      spine = YAML.safe_load_file(File.join(MASTER, "data/spine.yml")).fetch("spine")
      direct = core_files
      recursive = core_recursive_files
      [
        Row.new(name: "spine.lib_body_ceiling", current: lib_code_lines, ceiling: spine["lib_body_ceiling"],
                direction: :down, source: "MASTER/data/spine.yml",
                note: "a budget with a sponsor, not a promise"),
        Row.new(name: "spine.core_files",
                current: direct.size, members: direct,
                ceiling: spine["core_files"], direction: :fixed, source: "MASTER/data/spine.yml",
                note: "the direct invariant: a new top-level concept is a design change"),
        Row.new(name: "spine.core_recursive_files",
                current: recursive.size, members: recursive,
                ceiling: spine["core_recursive_files"], direction: :fixed, source: "MASTER/data/spine.yml",
                note: "the recursive invariant: nested core structure is not free"),
      ]
    rescue StandardError => e
      [unreadable_row("spine", "MASTER/data/spine.yml", e.class)]
    end

    def core_files
      Dir.glob(File.join(MASTER, "lib/{core.rb,core/*.rb}")).map { |path| relative_to_root(path) }.sort
    end

    def core_recursive_files
      Dir.glob(File.join(MASTER, "lib/core/**/*.rb")).map { |path| relative_to_root(path) }.sort
    end

    # Same definition as the Rakefile's lint:spine: non-blank, non-comment.
    # The same counter lint:spine uses, rather than a second copy of it. This
    # register exists because ten instruments each had their own idea of where
    # the number lived; carrying its own line count would have made eleven.
    def lib_code_lines
      $LOAD_PATH.unshift(File.join(MASTER, "lib")) unless $LOAD_PATH.include?(File.join(MASTER, "lib"))
      require "master"
      Master::Review::Scan::CodeMetrics.body_lines_in(File.join(MASTER, "lib"))
    end

    # pub5-wide sprawl guard: a source-file ceiling per tree, read from the same
    # spine.yml. A new file anywhere puts a tree OVER and fails; a deletion puts
    # it SLACK and also fails, so a win only lands when its ceiling is lowered to
    # lock it — the exact discipline that keeps sprawl from regrowing into slack.
    # Pure Ruby, so it stays in fast mode and runs before every commit.
    # The population is what git tracks, not what is on disk. This checkout is
    # shared and a working-tree walk charged one session for another's
    # uncommitted files — an untracked stems render raised growth.studio against
    # a session that had never opened MASTER/tools. Tracking is also the honest moment
    # for this row: a file joins the tree when it is committed. entrypoint_count
    # has asked git all along, and this is the same question.
    # TREE_EXCLUDE keeps what git tracks that is still not ours to count --
    # vendored JavaScript, compiled asset builds, dilla's project state and its
    # committed renders. It has to stay a regex because a name-shaped clause
    # cannot catch a sidecar sitting at a tree's root, and every clause added to
    # try shadowed something real: `log` hid lib/trace/log/, three tracked Ruby
    # files the census never saw.
    TREE_EXCLUDE = %r{/(\.git|node_modules|tmp|renders|[\w.-]*stems|samples|scratch|project|crate|venv|\.venv|site-packages|vendor|storage|\.cache|builds|coverage|\.master|knowledge|output)/|/public/assets/|\.wav\.quality\.json\z}
    TREE_SOURCE_EXT = %w[.rb .rake .erb .scss .css .js .mjs .yml .yaml .md .sh .ksh .exp .html .json].freeze

    # Tests are not sprawl. A row that cannot tell a new test from a new god class
    # charges coverage and sprawl against one allowance, so a path under a test/
    # or spec/ directory is left out of the count.
    TEST_PATH = %r{/test/}

    def pub5_growth_rows
      ceilings = YAML.safe_load_file(File.join(MASTER, "data/spine.yml")).fetch("pub5_source_ceilings")
      ceilings.map do |tree, ceiling|
        files = tree_source_files(tree).grep_v(TEST_PATH)
        Row.new(name: "growth.#{tree.downcase}", current: files.size,
                ceiling:, direction: :down, source: "MASTER/data/spine.yml",
                note: "tracked source files outside test/; a new file folds in or raises this",
                members: files)
      end
    rescue StandardError => e
      [unreadable_row("growth", "MASTER/data/spine.yml", e.class)]
    end

    # The count CLAUDE.md's "two surfaces, no third" asserts. It was prose, so it
    # rotted from 2 to 28 in silence; this is the reader that makes it fail.
    # Executables directly under a tree's own bin/, so a Rails app's generated
    # bin/rails and a MASTER/tools tool's private bin/ are not mistaken for surfaces.
    # Names that carry a category or repeat their namespace. The register is
    # where this belongs rather than the scanner: the detector can say a name is
    # wrong and even propose a free shorter one, and it cannot say the proposal
    # is better — so the number is measured on every run and moved by a person.
    def name_rows
      require File.join(MASTER, "tools/rename")
      rows = Operator::Rename.candidates
      [Row.new(name: "name_candidates", current: rows.size,
               ceiling: YAML.safe_load_file(File.join(MASTER, "data/spine.yml")).fetch("name_candidates"),
               direction: :down, source: "MASTER/data/spine.yml",
               note: "names saying which drawer, not what (ruby MASTER/tools/rename.rb)",
               members: rows.map { |row| "#{row.constant} -> #{row.proposal || '?'} (#{row.reason})" })]
    rescue StandardError => e
      [unreadable_row("name_candidates", "MASTER/data/spine.yml", e.class)]
    end

# Every name a person or a model can type, across the three surfaces that
# accept one: the CLI's closed table, the words the router accepts as meaning
# the pipeline, and bin/operator's subcommands.
#
# The file census counts files and the entrypoint census counts doors. This
# counts what is behind a door, which is where command sprawl hides: adding a
# verb costs no file and moves no ceiling. Measured 2026-09-11 at 36 names —
# and ten of them, through workflow triad sweep scan fix self critique council
# review, are one pipeline. Five slash names resolve to two stages.
def command_rows
  names = command_surface_names

  [Row.new(name: "command_surface", current: names.size,
           ceiling: YAML.safe_load_file(File.join(MASTER, "data/spine.yml")).fetch("command_surface"),
           direction: :down, source: "MASTER/data/spine.yml",
           note: "names a person or a model can type; an alias is a name",
           members: names)]
rescue StandardError => e
  [unreadable_row("command_surface", "MASTER/data/spine.yml", e.class)]
end

def command_surface_names
  # The registry and whatever files it is split into, by glob: naming one
  # split file made the whole row unreadable the day that file was folded.
  registry = [File.join(MASTER, "lib/cli/command_registry.rb"), *Dir[File.join(MASTER, "lib/cli/command_registry/*.rb")]]
  router = File.read(File.join(MASTER, "lib/cli/turn_router.rb"))
  operator = File.read(File.join(MASTER, "bin/operator"))

  verbs = registry.map { |path| File.read(path) }.join.scan(/^\s+"([a-z_?]+)" => command\(/).flatten
  inferred = router[/PIPELINE_COMMANDS = %w\[([^\]]+)\]/, 1].to_s.split
  slashes = router[/PIPELINE_SLASH = %w\[([^\]]+)\]/, 1].to_s.split
  subcommands = operator.scan(/^when "([a-z_?-]+)"/).flatten
  (verbs + inferred + slashes + subcommands).uniq.sort
end

    def entrypoint_rows
      ceilings = YAML.safe_load_file(File.join(MASTER, "data/spine.yml")).fetch("pub5_entrypoint_ceilings")
      ceilings.map do |tree, ceiling|
        doors = entrypoints(tree)
        Row.new(name: "entrypoints.#{tree.downcase}", current: doors&.size,
                ceiling:, direction: :down, source: "MASTER/data/spine.yml",
                note: "commands the tree offers; folding one in is how this falls",
                members: doors)
      end
    rescue StandardError => e
      [unreadable_row("entrypoints", "MASTER/data/spine.yml", e.class)]
    end

    # Tracked, not on-disk: an untracked script in a shared checkout is another
    # session's scratch and not a surface this repo offers anyone.
    #
    # bin/ and the tree's own root, because a door is a door wherever it is
    # parked. Reading bin/ alone read a directory rather than a tree: f754501d1
    # moved 27 operator scripts from OPENBSD's root into OPENBSD/mirror/bin and this
    # row went 16 -> 43 without a script being written, while 33 executables had
    # been sitting at that root unseen. It still misses RAILS/deploy.sh.
    #
    # Only those two levels. An app's generated bin/rails, a tool's own bin/ and
    # OPENBSD/mirror/usr/local/bin — a mirror of what is installed on vm23, not
    # something anyone runs from the checkout — are not surfaces of the tree.
    def entrypoints(tree)
      out, status = Master::Io::Exec.capture2e("git", "-C", ROOT, "ls-files", "-z", tree)
      return unless status.success?

      out.split("\0").select do |path|
        depth = path.count("/")
        door = depth == 1 || (depth == 2 && path.split("/")[1] == "bin")
        door && File.executable?(File.join(ROOT, path))
      end.sort
    end

    def tree_source_files(tree)
      tracked_source_files.select { |path| path.start_with?("#{tree}/") }
    end

    # One call for all four top-level trees, so this stays fast enough for a hook. Nothing
    # is rescued: a growth row measured without asking git what it tracks is the
    # blind instrument this file exists to catch, and pub5_growth_rows turns the
    # raise into an unreadable row, which fails.
    def tracked_source_files
      @tracked_source_files ||= begin
        out, status = Master::Io::Exec.capture2e("git", "-C", ROOT, "ls-files", "-z")
        raise "git ls-files failed: #{out}" unless status.success?

        # uniq: ls-files prints an unmerged path once per stage, so growth reads
        # high by the number of conflicts in the index rather than by the tree.
        out.split("\0").uniq.select do |path|
          "/#{path}" !~ TREE_EXCLUDE && TREE_SOURCE_EXT.include?(File.extname(path).downcase)
        end
      end
    end

    # The RAILS lints, each a Operator module with its own BASELINES.

    # Each is a module with BASELINES (per kind) or BASELINE (single) and a scan.
    RAILS_LINTS = {
      "chrome_i18n" => "../MASTER/tools/chrome_i18n_lint.rb",
      "breakpoint" => "../MASTER/tools/breakpoint_lint.rb",
      "empty_state" => "../MASTER/tools/empty_state_lint.rb",
      "css_coverage" => "../MASTER/tools/css_coverage_lint.rb",
      "asset_url" => "../MASTER/tools/asset_url_lint.rb",
      "visual_contract" => "../MASTER/tools/visual_contract_lint.rb",
      "model_contract" => "../MASTER/tools/rails/operator/model_contract_lint.rb",
      "destructive_action" => "../MASTER/tools/rails/operator/destructive_action_lint.rb",
    }.freeze

    def rails_lint_rows
      RAILS_LINTS.flat_map do |name, relative|
        path = File.join(RAILS, relative)
        next [unreadable_row(name, "RAILS/#{relative}", "lint file missing")] unless File.file?(path)

        rows_for_lint(name, path)
      end
    end

    def rows_for_lint(name, path)
      require path
      mod = lint_module(path)
      raise "Operator lint module missing for #{path}" unless mod

      # One scan, then grouped. The count and the member list come from the same
      # findings, so --why can never disagree with the number beside it — and the
      # scan is the expensive half, so asking twice would also cost twice.
      findings = mod.scan
      if mod.const_defined?(:BASELINES)
        by_kind = findings.group_by(&:kind)
        mod.const_get(:BASELINES).map do |kind, ceiling|
          hits = by_kind.fetch(kind, [])
          Row.new(name: "#{name}.#{kind}", current: hits.size, ceiling:,
                  direction: :down, source: relative_to_root(path), note: nil,
                  members: hits.map { |finding| describe_finding(finding) })
        end
      else
        Row.new(name:, current: findings.size, ceiling: mod.const_get(:BASELINE),
                direction: :down, source: relative_to_root(path), note: nil,
                members: findings.map { |finding| describe_finding(finding) })
      end
    rescue StandardError => e
      unreadable_row(name, relative_to_root(path), "#{e.class}: #{e.message}")
    end

    # Eight lints, eight different Finding structs — file/line here, sheet/ref
    # there. The kind is already the row name, so what is left of the struct is
    # what identifies the member; joining it beats eight per-lint formatters.
    def describe_finding(finding)
      return finding.to_s unless finding.respond_to?(:to_h)

      finding.to_h.reject { |key, _| key == :kind }.values.compact.join(" ")
    end

    # Operator::ChromeI18nLint from chrome_i18n_lint.rb, without guessing at names.
    def lint_module(path)
      constant = File.basename(path, ".rb").split("_").map(&:capitalize).join
      Operator.const_get(constant) if Operator.const_defined?(constant)
    end

    # Ceilings that live in checks/data rather than in a lint.

    # css_budget's numbers need the check to run (it compiles nothing, but it does
    # walk 94 stylesheets), so the ceiling is read here and the current value is
    # deep-only.
    def css_budget_rows
      path = File.join(MASTER, "checks/data/css_budget.yml")
      unless File.file?(path)
        return [Row.new(name: "css_budget", current: nil, ceiling: nil, direction: :down,
                        source: "MASTER/checks/data/css_budget.yml",
                        note: "unreadable: budget missing")]
      end

      YAML.safe_load_file(path).fetch("rules").map do |rule, ceiling|
        Row.new(name: "css_budget.#{rule}", current: nil, ceiling:, direction: :down,
                source: "MASTER/checks/data/css_budget.yml",
                note: "current value is --deep (runs css_constitution)")
      end
    rescue StandardError => e
      [unreadable_row("css_budget", "MASTER/checks/data/css_budget.yml", e.class)]
    end

    # Ceilings a test file owns.

    # POINTED AT, NOT RE-MEASURED — and the first version of this method is why.
    #
    # It scraped the `"path" => number` pairs out of the test and compared them
    # against File.readlines(...).size, and reported 19 entries off their ceiling.
    # Every one was a false positive: those ceilings are CODE lines (non-blank,
    # non-comment, block comments stripped per language) and raw lines are a
    # different number. A second implementation of a measurement disagreeing with
    # the first is the exact failure this whole file exists to prevent, so the rule
    # is now explicit: a ratchet whose own test already checks BOTH directions is
    # listed here as a pointer. Re-implementing it buys a disagreement, not a check.
    def file_length_rows
      path = File.join(RAILS, "test/file_length_ratchet_test.rb")
      return [unreadable_row("file_length", "RAILS/test/file_length_ratchet_test.rb", "ratchet test missing")] unless File.file?(path)

      [Row.new(name: "file_length", current: nil, ceiling: nil, direction: :down,
               source: "RAILS/test/file_length_ratchet_test.rb",
               note: "advisory code lines by language; explicit strict audit available")]
    end

    # coverage_ratchet keeps per-app floors; these are FLOORS, so the direction is
    # up and "slack" means the tree improved without the floor being raised.
    def coverage_rows
      path = File.join(RAILS, "test/coverage_ratchet_test.rb")
      return [unreadable_row("coverage_ratchet", "RAILS/test/coverage_ratchet_test.rb", "ratchet test missing")] unless File.file?(path)

      [Row.new(name: "coverage_ratchet", current: nil, ceiling: nil, direction: :up,
               source: "RAILS/test/coverage_ratchet_test.rb",
               note: "coverage floors; regressions block, improvements are advisory")]
    end

    def unreadable_row(name, source, note)
      Row.new(name:, current: nil, ceiling: nil, direction: :down, source:, note: "unreadable: #{note}")
    end

    # Deep rows: these shell out to a scanner and cost minutes.

    # css_budget's seven rules, from one check run.
    #
    # css_budget_rows above has said "current value is --deep (runs
    # css_constitution)" since it was written, and --deep did not run it: the
    # four rows in deep_rows below are selftest, selfcheck, principle_trace and
    # design_baseline. So the register's own note described a reader that did
    # not exist, and the seven rules it covers stayed `?` in every mode.
    #
    # That matters more than a blank column. On 2026-08-25 four RAILS ratchets
    # were red at once and `measure` could not see any of the CSS ones — the
    # tool whose whole purpose is "every ratchet, current beside recorded" was
    # blind exactly where the failures were, which is how they accumulated
    # without anyone noticing they had.
    #
    # One invocation for all seven, not seven: the check walks 94 stylesheets and
    # running it per rule would turn a slow command into an unusable one.
    def css_constitution_rows
      ceilings = css_budget_ceilings
      if ceilings.empty?
        return [Row.new(name: "css_budget", current: nil, ceiling: nil, direction: :down,
                        source: "MASTER/checks/data/css_budget.yml",
                        note: "unreadable: no CSS ceilings available")]
      end

      # Both checks, because the seven rules are split across them: rhythm,
      # important, magic_hex, type_scale and weight_ladder come from
      # css_constitution, and the two contrast rules from design_metrics. The
      # ceilings all live in one file, which is what made them look like one
      # check's business.
      output = %w[css_constitution design_metrics].map do |check|
        Master::Io::Exec.capture2e(RUBY, File.join(MASTER, "checks", "runner.rb"), check, chdir: ROOT, timeout: 1_800).first
      end.join("\n")

      ceilings.map { |rule, ceiling| css_budget_row(rule, ceiling, output) }
    end

    # The SUMMARY line, not the first line that happens to name the rule.
    #
    # css_constitution prints one line per finding before its total —
    # "rhythm: brgen/.../_canvas.scss:21 120px" — so matching any line
    # mentioning the rule picked a file path and read no number from it.
    # rhythm was the one rule with findings to print, so it was the one rule
    # this got wrong, which is the shape a looser regex always has.
    #
    # Three spellings, all of them the checks' own:
    #   "rule: 59, under its 66 ceiling (-7)"   passing with slack
    #   "rule: 91 exceeds ceiling 90 (+1)"      over
    #   "rule: at its 0 ceiling"                exactly on it
    def css_budget_row(rule, ceiling, output)
      name = Regexp.escape(rule)
      summary = output.lines.find do |candidate|
        candidate.match?(/#{name}: (?:\d+,? (?:under|exceeds)|at its \d+ ceiling)/)
      end
      current = if summary.nil?
                  nil
                elsif summary.match?(/#{name}: at its \d+ ceiling/)
                  summary[/#{name}: at its (\d+) ceiling/, 1].to_i
                else
                  summary[/#{name}: (\d+)/, 1]&.to_i
                end
      Row.new(name: "css_budget.#{rule}", current:, ceiling:, direction: :down,
              source: "RAILS: checks/runner.rb css_constitution",
              note: current.nil? ? "neither check printed a count for #{rule} (silent when it passes)" : nil)
    end

    # Empty when the file is missing, so --deep reports the unreadable row
    # instead of raising out of the whole register.
    def css_budget_ceilings
      path = File.join(MASTER, "checks/data/css_budget.yml")
      File.file?(path) ? YAML.safe_load_file(path).fetch("rules") : {}
    end

def deep_rows(rails: true, stale_ok: false, cache_only: false)
  # This ceiling belongs to the principle map, not this presentation layer.
  law_trace_ceiling = Master.law("law_map").fetch("law_trace_ceiling")

  [
        *cached("selftest", %w[MASTER], stale_ok:, cache_only:) do
          [shell_row("selftest", "MASTER", "bundle exec rake selftest", /^(?:selftest: )?self-test: (\d+) violations$/, 0)]
        end,
        *cached("selfcheck", %w[MASTER RAILS OPENBSD STUDIO BIZ], stale_ok:, cache_only:) do
          [shell_row("selfcheck", "MASTER", "bundle exec rake selfcheck",
                     /^selfcheck: (?:(\d+) violation\(s\) across \d+ rule\(s\)|clean)$/, nil)]
        end,
        # Deep because the rule registry is global and a suite run has test-defined
        # rules in it: measured in-process it reads high and fails a green tree.
        *cached("law_trace", %w[MASTER], stale_ok:, cache_only:) do
          [shell_row("law_trace", "MASTER", "bundle exec rake lint:law_trace",
                     /^lint:law_trace: (\d+)(?:\/\d+ (?:untraced|of \d+ registered laws untraced)| registered laws trace to no principle)/, law_trace_ceiling)]
        end,
        # Deep because it scans every RAILS view and stylesheet with the full
        # design rule set — the layout campaign's ratchet (2026-08-21).
        *(if rails
             cached("design_baseline", %w[MASTER RAILS], stale_ok:, cache_only:) do
               [shell_row("design_baseline", "MASTER", "bundle exec ruby tools/audit/design_baseline.rb",
                          /^design_baseline: (\d+) violation\(s\) \(ceiling (?:\d+|unrecorded)\)$/,
                          YAML.safe_load_file(File.join(MASTER, "data/law/design_baseline.yml")).fetch("total", nil))]
             end
           end),
      ].compact
    end
    def shell_row(name, dir, command, pattern, ceiling)
      # The commands in deep_rows are fixed literals with no quoting, so the
      # split is faithful; the arg-array form keeps the shell out entirely.
      source = "#{dir}: #{command}"
      output, status = Master::Io::Exec.capture2e(*command.split, chdir: File.join(ROOT, dir), timeout: 1_800,
                                                env: { "RATCHET" => nil })
      observation = name == "selfcheck" && ceiling.nil?
      return unreadable_row(name, source, "missing recorded ceiling") unless observation || ceiling.is_a?(Numeric)

      counts = output.lines.filter_map do |line|
        match = pattern.match(line.chomp)
        next unless match

        match[1] ? Integer(match[1], 10) : (0 if observation && line.chomp == "selfcheck: clean")
      end.uniq
      return unreadable_row(name, source, "missing or conflicting measurement count") unless counts.size == 1

      current = counts.first
      expected_exit = current > (observation ? 0 : ceiling) ? 1 : 0
      unless status.exitstatus == expected_exit
        return unreadable_row(name, source, "exit #{status.exitstatus || 'signal'} disagrees with measured count #{current}")
      end

      Row.new(name:, current:, ceiling:, direction: :down, source:,
              note: observation ? "no recorded ceiling" : nil)
    rescue StandardError => error
      unreadable_row(name, source, "#{error.class}: #{error.message.lines.first.to_s.strip}")
    end

    def relative_to_root(path)
      path.sub("#{ROOT}/", "")
    end

    # Rendering.

    def render(rows, strict: ENV["MASTER_STRICT_RATCHETS"] == "1")
      lines = rows.map do |row|
        current = row.current.nil? ? "?" : row.current.to_s
        ceiling = row.ceiling.nil? ? "-" : row.ceiling.to_s
        fields = ["ratchet0: #{row.name}", "current=#{current}", "ceiling=#{ceiling}", "state=#{row.state}"]
        fields << "direction=#{row.direction}"
        fields << "blocking=#{row.blocking?(strict:)}"
        fields << "source=#{row.source}" if row.state != "at" && !row.source.to_s.empty?
        fields << "note=#{row.note}" if row.note
        policy = row.observed? ? "observational" : (row.advisory? && !strict ? "advisory" : "required")
        fields << "policy=#{policy}"
        fields.join("; ")
      end
      blocking = rows.select { |row| row.blocking?(strict:) }
      deviations = rows.reject(&:ok?).select { |row| row.readable? || row.note.to_s.match?(/\A(?:unreadable|INCONCLUSIVE|NOT_RUN)\b/i) }
      advisory = deviations - blocking
      summary = "measure: #{blocking.size} blocking, #{advisory.size} advisory deviations; " \
                "#{rows.count(&:ok?)} at recorded value"
      summary += "; blocking: #{blocking.map(&:name).join(', ')}" if blocking.any?
      (lines + ["", summary]).join("\n")
    end

    # --why: the members behind one number.
    #
    # A prefix match, because the row names are long and the useful ones are
    # families — `--why sprawl` answers all four at once, `--why growth.rails`
    # answers one. Naming nothing lists the rows that can answer, which is the
    # question a reader has before they have a row name.
    def why(rows, query)
      return why_index(rows, query).join("\n") if query.to_s.empty?

      matched = rows.select { |row| row.name == query }
      matched = rows.select { |row| row.name.start_with?(query) } if matched.empty?
      return why_index(rows, query).join("\n") if matched.empty?

      matched.flat_map { |row| why_row(row) }.join("\n")
    end

    def why_index(rows, query)
      answerable = rows.select(&:members)
      head = query.to_s.empty? ? "measure --why <row>" : "measure --why: no row named #{query.inspect}"
      lines = [head, "", "#{answerable.size} of #{rows.size} rows can name their members:"]
      lines + answerable.map { |row| "ratchet0: #{row.name}" }
    end

    def why_row(row)
      head = [
        "ratchet0: #{row.name}",
        "current=#{row.current || '?'}",
        "ceiling=#{row.ceiling || '-'}",
        "state=#{row.state}",
        "source=#{row.source}",
      ].join("; ")
      return [head, "member0: unavailable; this row records a count and no population", ""] if row.members.nil?

      body = row.members.map { |member| "member0: #{member}" }
      # The instrument checking itself. A member list whose length is not the
      # number printed beside it means the count and the population came apart,
      # and a register that cannot notice that is the register this file replaced.
      unless row.members.size == row.current
        body << "member0: MISMATCH; listed=#{row.members.size}; count=#{row.current}"
      end
      [head] + body + [""]
    end

    # --since: what this session did to the recorded ceilings.
    #
    # The ceilings are files in git, so the delta is `git show <ref>:<path>`
    # against the working copy — no checkout, no second census, and it works from
    # a worktree. It answers about the RECORD rather than about the tree: a row
    # whose current value drifted without its ceiling moving shows as unchanged
    # here and OVER in the table above, which are two different facts and both
    # worth having.
    def since(ref, rows = all)
      sources = rows.filter_map { |row| row.source if row.source.to_s.end_with?(".yml") }.uniq.sort
      lines = ["measure --since #{ref}: recorded ceilings, then against now", ""]
      moved = sources.flat_map { |source| ceiling_deltas(ref, source) }
      lines << if moved.empty?
                 "ceiling0: no recorded ceiling moved in #{sources.size} file(s) since #{ref}"
               else
                 moved.join("\n")
               end
      lines.join("\n")
    end

    def ceiling_deltas(ref, source)
      before, status = Master::Io::Exec.capture2e("git", "-C", ROOT, "show", "#{ref}:#{source}")
      return ["ceiling0: #{source}; not_at=#{ref}; reason=#{before.lines.first&.chomp}"] unless status.success?

      was = numeric_leaves(YAML.safe_load(before, aliases: true))
      now = numeric_leaves(YAML.safe_load_file(File.join(ROOT, source), aliases: true))
      (was.keys | now.keys).sort.filter_map do |key|
        old = was[key]
        new = now[key]
        next if old == new

        delta = old && new ? format("%+d", new - old) : "added or removed"
        "ceiling0: #{source}; path=#{key}; before=#{old || '-'}; after=#{new || '-'}; delta=#{delta}"
      end
    rescue Psych::Exception => e
      ["ceiling0: #{source}; unparseable_at=#{ref}; error=#{e.class}"]
    end

    # Every integer in the document, keyed by its dotted path. Generic on
    # purpose: the ceilings live under a different key in every one of these
    # files, and a per-file reader would be twelve readers to maintain.
    def numeric_leaves(node, prefix = nil, into = {})
      case node
      when Hash
        node.each { |key, value| numeric_leaves(value, [prefix, key].compact.join("."), into) }
      when Integer
        into[prefix] = node
      end
      into
    end

    def json(rows, strict: ENV["MASTER_STRICT_RATCHETS"] == "1")
      JSON.pretty_generate(rows.map do |row|
        { name: row.name, current: row.current, ceiling: row.ceiling,
          direction: row.direction, state: row.state, source: row.source, note: row.note,
          members: row.members, advisory: row.advisory? && !strict, blocking: row.blocking?(strict:) }
      end)
    end

    # A required measurement that fails still blocks. Favorable movement is
    # not a regression; exact historical ratcheting is an explicit audit mode.
    def inconclusive?(rows)
      rows.any? { |row| row.note.to_s.match?(/\A(?:INCONCLUSIVE|NOT_RUN)\b|stale receipt:/i) }
    end

    def ok?(rows, strict: ENV["MASTER_STRICT_RATCHETS"] == "1")
      rows.none? { |row| row.blocking?(strict:) }
    end
  end
end
