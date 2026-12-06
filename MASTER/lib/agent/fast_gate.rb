# frozen_string_literal: true

# Check the same budgets and registries as the full gate without booting MASTER.

require "yaml"
require "open3"

# Agent::Base lives in agent_cli.rb; loaded first or this file cannot load alone.
require_relative "agent_cli"

module Master
  module Agent
    module FastGate
      extend Base

      class << self
        include Base

        def run(argv)
          fast = !argv.include?("--slow")
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          checks = []
          checks << yaml_health
          checks << catalogue_health
          checks << body_budget
          checks << bin_doors
          checks << cron_table
          checks << hooks_wired
          checks << changed_sources_parse if fast == false || changed_files.any?
          checks << index_freshness
          elapsed = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)

          failed = checks.count { |c| c[:status] == "FAIL" }
          not_run = checks.count { |c| c[:status] == "NOT_RUN" }
          advisory = checks.count { |c| c[:status] == "ADVISORY" }
          emit(
            command: "selfcheck --fast",
            verdict: failed.zero? ? "PASS" : "FAIL",
            revision: head_revision,
            elapsed_s: elapsed,
            summary: { checks: checks.size, failed:, not_run:, advisory: },
            checks:,
            note: "a green carries this revision; between full audits this gate is the thing that notices drift",
          )
          failed.zero? ? 0 : 1
        end

        def head_revision
          out, = Open3.capture2("git", "-C", repo_root, "rev-parse", "--short", "HEAD")
          out.strip
        rescue StandardError
          "unknown"
        end

        def check(name, status, detail)
          { name:, status:, detail: }
        end

        def yaml_health
          files = %w[laws.yml gaps.yml proposals.yml operator_seams.yml budgets.yml].map { |f| data_path(f) }
          files.each do |file|
            load_yaml(file)
          rescue SystemExit, StandardError => e
            return check("yaml_health", "FAIL", "#{File.basename(file)} does not parse: #{e.message}")
          end
          check("yaml_health", "PASS", "#{files.size} ledgers parse")
        end

        def catalogue_health
          bad = catalogue_entries.reject { |_id, row| row.is_a?(Hash) && !row["severity"].to_s.empty? }
          return check("catalogue_severity", "FAIL", "entries without severity: #{bad.keys.first(5)}") unless bad.empty?

          non_array = catalogue_entries.select do |_id, row|
            row.is_a?(Hash) && %w[languages surfaces definition_sources].any? do |f|
              row.key?(f) && !row[f].is_a?(Array)
            end
          end
          return check("catalogue_list_fields", "FAIL", "list-typed fields hold scalars: #{non_array.keys.first(5)}") unless non_array.empty?

          check("catalogue_severity", "PASS", "#{catalogue_entries.size} entries all carry severity and list-typed fields")
        end

        # Use the same instrument and policy as lint:spine without booting
        # MASTER. A size measurement is not evidence of broken behavior.
        def body_budget
          ceiling = load_yaml(data_path("spine.yml")).fetch("spine").fetch("lib_body_ceiling")
          require_relative "../review/scan/code_metrics"
          lines = Master::Review::Scan::CodeMetrics.body_lines_in(File.join(master_root, "lib"))
          over = lines - ceiling
          if over.positive?
            status = ENV["MASTER_STRICT_RATCHETS"] == "1" ? "FAIL" : "ADVISORY"
            check("lib_body_ceiling", status, "#{lines} body lines against a ceiling of #{ceiling} (#{over} over)")
          else
            check("lib_body_ceiling", "PASS", "#{lines} body lines against a ceiling of #{ceiling}")
          end
        end

        def bin_doors
          bins = Dir.children(File.join(master_root, "bin")).count
          # The ceiling the tree declared: read from the same place rake reads
          # it when it exists; otherwise this check says what it is measuring.
          declared = load_yaml(data_path("spine.yml")).fetch("spine").fetch("bin_entries_ceiling", nil)
          return check("bin_doors", "NOT_RUN", "no bin_entries_ceiling declared in spine.yml; #{bins} bin entries measured, unjudged") unless declared

          bins > declared ? check("bin_doors", "FAIL", "#{bins} bin doors against a ceiling of #{declared}") :
                            check("bin_doors", "PASS", "#{bins} bin doors against a ceiling of #{declared}")
        end

        # The RUNBOOK's own cron table against the tracked mirror crontab.
        # This exact table drifted from fourteen rows to eleven once.
        def cron_table
          runbook = File.join(repo_root, "OPENBSD", "RUNBOOK.md")
          crontab = File.join(repo_root, "OPENBSD", "mirror", "etc", "crontab.vm23")
          return check("cron_table", "NOT_RUN", "RUNBOOK.md or mirror crontab absent") unless File.file?(runbook) && File.file?(crontab)

          body = File.read(runbook)
          section = body[/## Self-healing cron.*?(?=\n## )/m]
          return check("cron_table", "NOT_RUN", "no 'Self-healing cron' section in RUNBOOK.md") unless section

          # A table row that declares itself tracked-and-never-installed is not
          # drift: the table is the register of that fact. Only rows that claim
          # to run are compared against the mirror crontab.
          claimed = []
          all_scripts = []
          section.scan(/^\|\s*`([^`]+)`\s*\|\s*([^|]+)\|([^|]*)\|/).each do |script, _schedule, note|
            name = script.split(/\s+/).first
            next if name.nil?

            all_scripts << name
            claimed << name if note.to_s !~ /never installed|not in root|not in the|daily\.local/i
          end

          live = File.readlines(crontab).grep(/^\S/).reject { |l| l.start_with?("#") }
          live_scripts = live.filter_map do |line|
            fields = line.split(/\s+/)
            command = fields.drop(5).drop_while { |tok| tok.match?(/\A[A-Z_]+=/) }.first
            command ? File.basename(command) : nil
          end
          missing = claimed - live_scripts
          unknown = live_scripts - all_scripts.uniq
          if missing.empty? && unknown.empty?
            tracked = all_scripts.size - claimed.size
            check("cron_table", "PASS",
                  "mirror crontab matches the RUNBOOK table: #{claimed.size} installed + #{tracked} tracked-not-installed = #{all_scripts.size} jobs")
          else
            check("cron_table", "FAIL",
                  "mirror crontab and RUNBOOK table disagree; missing from crontab: #{missing.first(3)}, " \
                  "unknown to the table: #{unknown.first(3)}")
          end
        end

        def hooks_wired
          out, = Open3.capture2("git", "-C", repo_root, "config", "--get", "core.hooksPath")
          path = out.strip
          path.empty? ? check("hooks_wired", "FAIL", "core.hooksPath unset: the landing gate never fires; run bin/master hooks install") :
                        check("hooks_wired", "PASS", "core.hooksPath = #{path}")
        end

        def changed_files
          @changed_files ||= begin
            out, = Open3.capture2("git", "-C", repo_root, "diff", "--name-only", "HEAD")
            out.split("\n").map(&:strip).reject(&:empty?)
          rescue StandardError
            []
          end
        end

        def changed_sources_parse
          rubies = changed_files.select { |f| f.end_with?(".rb") && f.start_with?("MASTER/") }
          shells = changed_files.select { |f| f.match?(/\.(sh|ksh|zsh)\z/) }
          return check("changed_sources_parse", "PASS", "no changed sources") if rubies.empty? && shells.empty?

          require "prism"
          bad = rubies.reject do |f|
            full = File.join(repo_root, f)
            !File.file?(full) || Prism.parse(File.read(full)).success?
          end
          return check("changed_sources_parse", "FAIL", "Ruby does not parse: #{bad.join(', ')}") unless bad.empty?

          shell_bad = shells.reject do |f|
            _out, status = Open3.capture2("sh", "-n", File.join(repo_root, f))
            status.success?
          end
          return check("changed_sources_parse", "FAIL", "shell syntax: #{shell_bad.join(', ')}") unless shell_bad.empty?

          check("changed_sources_parse", "PASS", "#{rubies.size} ruby and #{shells.size} shell changed files parse")
        end

        def index_freshness
          require_relative "law_index"
          expected = LawIndex.input_fingerprint
          saved = LawIndex.saved_index
          if LawIndex.projection_current?(saved, expected)
            return check("laws_index", "PASS", "source fingerprint #{expected[0, 12]} is current")
          end

          current = LawIndex.rebuild_index(expected)
          status = ENV["MASTER_STRICT_RATCHETS"] == "1" ? "FAIL" : "ADVISORY"
          check("laws_index", status, "#{current.fetch('law_count')} laws rebuilt from current sources; saved projection stale or missing; laws --reindex exports it")
        rescue SystemExit, LoadError, StandardError => e
          check("laws_index", "FAIL", "current dictionary unavailable: #{e.class}: #{e.message}")
        end
      end
    end
  end
end
