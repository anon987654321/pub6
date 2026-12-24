#!/usr/bin/env ruby
# frozen_string_literal: true

# Runs RAILS/test/*_test.rb, one process per file.
#
# The suite was run exactly one way before this: `check-full` did
#
#   Dir["RAILS/test/**/*_test.rb"].sort.each { |f| require File.expand_path(f) }
#
# which loads every contract test into a single process. It works, but the two
# reasons it works are accidental:
#
#   Constants. Nearly every file declares ROOT, and several declare APPS, CHECKS,
#   LINT and SKIP at class scope. They happen not to collide because they happen
#   to be nested inside differently-named test classes. The first one that is
#   not gets `already initialized constant` on a good day and another file's
#   value on a bad one -- and the failure surfaces as an assertion about the
#   wrong tree, not as a load error.
#
#   Termination. One `exit` or one `abort` in any file ends the run, and
#   Minitest reports on whatever had already been collected. Several of
#   these files shell out to checks that call `exit` on their own failure paths.
#
# There is also nothing local: `check-full` is the release check, so the only way
# to run the contract suite was to run the deploy chain, which shells out to the
# integrity check and the Rails checks and takes minutes. That is why files in this
# directory have been found red on main -- not because nobody ran them, but
# because running them cost a deploy check.
#
#   ruby RAILS/test/run_all.rb                    # all of them
#   ruby RAILS/test/run_all.rb scale              # only files matching /scale/
#   ruby RAILS/test/run_all.rb --jobs 4           # four workers, one process per file each
#   ruby RAILS/test/run_all.rb --json out.json    # machine results alongside the text
#   ruby RAILS/test/run_all.rb --failed-from out.json   # rerun only what was red there
#
# The red ledger. RAILS/test/known_failures.yml registers every file the suite
# may legitimately leave red, with a reason and the environments it applies to.
# A red file without a ledger entry is a regression nobody accepted, and a
# ledger entry whose file went green is a lie the tree tells about itself:
# both fail the run, they are not footnotes. Forty-six standing reds taught
# the tree to ignore red; the ledger is what makes a standing red visible
# again. PUB5_LEDGER=off escapes for an exploratory run. PUB5_SUITE_ENV names
# the environment (default "default", a stripped sandbox "sandbox"): entries
# scoped with envs: apply only where listed, entries without envs everywhere.
#
# Exit status is the number of failing files plus ledger violations, capped at 255.

require "digest"
require "json"
require "rbconfig"
require "time"
require "tmpdir"
require "yaml"
require_relative "../__shared/lib/shared/subprocess"
require_relative "../../MASTER/tools/rails/ci"

module Operator
  class ContractSuite
    TEST_DIR = __dir__
    RAILS_ROOT = File.expand_path("..", __dir__)
    LEDGER = File.join(TEST_DIR, "known_failures.yml")

    # Per file. These read source and assert; a second is generous. The bound is
    # high because four of them shell out to the check runner, which is slow and
    # is a separate problem from this one.
    TIMEOUT = Integer(ENV.fetch("CONTRACT_TIMEOUT", "300"))
    REPLAY = Integer(ENV.fetch("CONTRACT_REPLAY", "0")).clamp(0, 5)

    Outcome = Struct.new(:file, :status, :runs, :assertions, :failures, :output)

    attr_reader :outcomes

    # paths: overrides discovery entirely (the --failed-from rerun). slice:
    # [index, of] runs every of-th file, for --jobs workers; a slice is an
    # internal shape and never checks the ledger, because only a run that saw
    # every file can call a red unregistered.
    def initialize(filter: nil, paths: nil, slice: nil, io: $stdout)
      @filter = filter
      @paths = paths
      @slice = slice
      @io = io
      @outcomes = []
    end

    def files
      # Recursive: test/checks/ is part of the contract suite. This glob selects
      # every contract file; a narrower glob would make a green result dishonest.
      # Written from the repository root so MASTER/tools/repo/runs.rb reads the glob
      # and counts every file it selects as run. The plugins carry source
      # contracts of their own, so their test trees join the suite here.
      all = @paths ||
            (Dir.glob(File.join(RAILS_ROOT, "..", "RAILS/test/**/*_test.rb")) +
             Dir.glob(File.join(RAILS_ROOT, "..", "RAILS/plugins/*/test/**/*_test.rb")))
                 .map { |path| File.expand_path(path) }.uniq.sort
      all = all.select { |path| path.include?(@filter) } if @filter
      all = all.each_with_index.select { |_, index| index % @slice[1] == @slice[0] }.map(&:first) if @slice
      all
    end

    def run
      list = files
      if list.empty?
        @io.puts("contracts: no test files#{describe_selection}")
        @outcomes = []
        return 1
      end

      @outcomes = list.map { |path| report(outcome_for(path)) }
      summarise(@outcomes) unless @slice
      @outcomes.count { |outcome| outcome.status != :pass }.clamp(0, 255)
    end

    # A passing file is replayed REPLAY times; the first replay that fails
    # turns the pass into a flake.
    def outcome_for(path)
      outcome = execute(path, seed: replay_seed(path, 0))
      return outcome unless outcome.status == :pass && REPLAY.positive?

      REPLAY.times do |index|
        replay = execute(path, seed: replay_seed(path, index + 1))
        next if replay.status == :pass

        return Outcome.new(
          rel(path),
          :flake,
          outcome.runs,
          outcome.assertions,
          outcome.failures + replay.failures,
          "initial run passed, replay #{index + 1} did not:\n#{replay.output}"
        )
      end
      outcome
    end

    # Previous reports select known contract files; they never authorize execution.
    def self.valid_report?(rows, violations)
      rows.is_a?(Array) && !rows.empty? && violations.is_a?(Array) &&
        violations.all? { |line| line.is_a?(String) } &&
        rows.all? do |row|
          row.is_a?(Hash) && row["file"].is_a?(String) &&
            %w[pass fail timeout flake worker_error].include?(row["status"]) &&
            %w[runs assertions failures].all? { |key| row[key].is_a?(Integer) && row[key] >= 0 } &&
            (row["status"] != "pass" || (row["runs"].positive? && row["assertions"].positive? && row["failures"].zero?))
        end
    end

    def self.failed_paths(path, discovered:, root:)
      report = JSON.parse(File.read(path))
      rows = report.fetch("outcomes")
      violations = report.fetch("ledger_violations")
      raise ArgumentError, "invalid previous contract report" unless valid_report?(rows, violations)
      names = rows.map { |row| row.fetch("file") }
      raise ArgumentError, "duplicate previous outcomes" unless names.uniq == names

      allowed = discovered.to_h do |file|
        [file.delete_prefix("#{root}/"), file]
      end
      paths = rows.reject { |row| row.fetch("status") == "pass" }.map do |row|
        name = row.fetch("file")
        file = allowed[name]
        unless file && File.file?(file) && File.realpath(file) == file && file.start_with?("#{root}/")
          raise ArgumentError, "failed contract missing or outside discovery: #{name.inspect}"
        end
        file
      end
      if violations.any? { |line| !line.start_with?("UNREGISTERED RED ", "UNREGISTERED HERE ") } || (paths.empty? && !violations.empty?)
        raise ArgumentError, "previous ledger violations require a full contract run"
      end

      paths
    rescue JSON::ParserError, SystemCallError, KeyError, TypeError, NoMethodError => error
      raise ArgumentError, "unreadable previous contract report: #{error.class}"
    end

    # A fragment is evidence only for the exact slice the parent assigned.
    def self.worker_outcomes(path, expected:, status:)
      rows = JSON.parse(File.read(path)).fetch("outcomes")
      unless rows.is_a?(Array) && rows.all? do |row|
        row.is_a?(Hash) && row["file"].is_a?(String) &&
          %w[pass fail timeout flake].include?(row["status"]) &&
          %w[runs assertions failures].all? { |key| row[key].is_a?(Integer) && row[key] >= 0 } &&
          (row["status"] != "pass" || (row["runs"].positive? && row["assertions"].positive? && row["failures"].zero?))
      end
        raise ArgumentError, "invalid worker outcomes"
      end
      unless rows.map { |row| row.fetch("file") }.sort == expected.sort
        raise ArgumentError, "worker file set mismatch"
      end

      red = rows.count { |row| row.fetch("status") != "pass" }
      unless status && status.exitstatus == red.clamp(0, 255)
        raise ArgumentError, "worker exit status mismatch"
      end

      rows.map { |row| Outcome.new(row.fetch("file"), row.fetch("status").to_sym, row.fetch("runs"),
                                   row.fetch("assertions"), row.fetch("failures"), row.fetch("output", "").to_s) }
    rescue JSON::ParserError, SystemCallError, KeyError, TypeError, NoMethodError, ArgumentError => error
      expected.map { |file| Outcome.new(file, :worker_error, 0, 0, 0, "worker report rejected: #{error.class}: #{error.message}") }
    end

    private

    def rel(path) = path.sub("#{RAILS_ROOT}/", "")

    def describe_selection
      parts = []
      parts << " matching #{@filter.inspect}" if @filter
      parts << " in slice #{@slice[0]}/#{@slice[1]}" if @slice
      parts.join
    end

    # MT_NO_PLUGINS so a globally installed Minitest plugin cannot change what
    # this observes; -I so a file can require_relative its subject the way the
    # app tests do.
    def replay_seed(path, index)
      Digest::SHA256.hexdigest("#{rel(path)}:#{index}").then { |hex| hex[0, 8].to_i(16) }
    end

    def execute(path, seed: nil)
      env = { "MT_NO_PLUGINS" => "1" }
      command = [RbConfig.ruby, "-I#{TEST_DIR}", path]
      command.concat(["--seed", seed.to_s]) if seed
      out, status = begin
        Shared::Subprocess.capture2e(*command, timeout: TIMEOUT, env:, chdir: RAILS_ROOT)
      rescue Shared::Subprocess::TimeoutError => error
        [error.message, nil]
      end
      build(path, out, status)
    end

    def build(path, out, status)
      summary = out.to_s.lines.filter_map do |line|
        line.match(/\A(\d+) runs, (\d+) assertions, (\d+) failures, (\d+) errors(?:, (\d+) skips)?\s*\z/)
      end.last
      runs, assertions, failures, errors, skips = summary ? summary.captures.map(&:to_i) : [0, 0, 0, 0, 0]

      invalid_summary = if summary.nil?
                          "missing valid Minitest summary"
                        elsif runs.zero?
                          "Minitest reported zero runs"
                        elsif failures.positive? || errors.positive?
                          "Minitest reported #{failures} failures and #{errors} errors"
                        elsif skips >= runs
                          "Minitest reported no completed tests"
                        elsif assertions.zero?
                          "Minitest reported zero assertions"
                        end
      output = if invalid_summary
                 "contract runner rejected result: #{invalid_summary}\n#{out}"
               else
                 out.to_s
               end

      state = if status.nil? then :timeout
              elsif !status.success? || invalid_summary then :fail
              else :pass
              end
      Outcome.new(rel(path), state, runs, assertions, failures + errors, output)
    end
    MARK = { pass: "PASS", fail: "FAIL", timeout: "HUNG", flake: "FLAKE" }.freeze

    # A red whose own assertion names the runner's Ruby is not debt the tree can
    # pay. It is a toolchain the host provisions, so it reads as inconclusive
    # rather than as an unregistered red asking for a ledger entry.
    TOOLCHAIN_GAP = "contract runner Ruby is older than the lint target"

    def self.toolchain_gap?(outcome)
      outcome.status != :pass && outcome.output.include?(TOOLCHAIN_GAP)
    end

    # The lint target is the one declaration of the Ruby the runner needs, so
    # the inconclusive line reads it rather than restating a version.
    def self.toolchain_requirement
      config = YAML.safe_load_file(File.join(RAILS_ROOT, ".rubocop.yml"), aliases: false)
      "Ruby #{config.fetch("AllCops").fetch("TargetRubyVersion")} (runner #{RUBY_VERSION})"
    rescue SystemCallError, Psych::SyntaxError, KeyError, TypeError
      "the lint target (runner #{RUBY_VERSION})"
    end

    def report(outcome)
      @io.puts("contracts: #{MARK.fetch(outcome.status)} #{outcome.file.sub("test/", "")}: #{outcome.runs} runs, #{outcome.assertions} assertions")
      @io.puts(outcome.output) unless outcome.status == :pass
      outcome
    end

    def summarise(outcomes)
      red = outcomes.reject { |o| o.status == :pass }
      toolchain, debt = red.partition { |o| ContractSuite.toolchain_gap?(o) }
      totals = outcomes.sum(&:runs)
      line = "contracts: #{outcomes.size} file(s), #{totals} runs, #{debt.size} red"
      line += ", #{toolchain.size} inconclusive (toolchain required)" if toolchain.any?
      @io.puts(line)
      toolchain.each do |outcome|
        @io.puts("contracts: INCONCLUSIVE #{outcome.file.sub("test/", "")} — provision #{ContractSuite.toolchain_requirement}, then rerun")
      end
      @io.puts("contracts: #{debt.map { |o| o.file.sub("test/", "") }.join(', ')}") if debt.any?
    end
  end

  # The ledger check stands apart from the runner because it needs none of its
  # machinery: it reads the outcomes and the register and says what changed
  # hands. Two failure shapes and no others — an unregistered red, and a stale
  # entry — so a malformed ledger shows up as an entry that simply does not
  # match, which the next human fixes by rereading the file.
  module RedLedger
    LEDGER = ContractSuite::LEDGER

    module_function

    def environment = ENV.fetch("PUB5_SUITE_ENV", "default")

    def load
      return {} unless File.file?(LEDGER)

      YAML.safe_load_file(LEDGER, aliases: false).then { |raw| (raw || {}).select { |_, spec| spec.is_a?(Hash) } }
    end

    def applies?(spec, env)
      spec["envs"].nil? || Array(spec["envs"]).include?(env)
    end

    def violations(outcomes)
      return [] if ENV.fetch("PUB5_LEDGER", "") == "off"

      entries = load
      env = environment
      lines = []
      outcomes.reject { |o| o.status == :pass }.each do |outcome|
        next if ContractSuite.toolchain_gap?(outcome)

        spec = entries[outcome.file]
        next if spec && applies?(spec, env)

        lines << if spec
                   "UNREGISTERED HERE #{outcome.file} — the entry is scoped to #{Array(spec["envs"]).join(", ")}; this run is #{env}"
                 else
                   "UNREGISTERED RED #{outcome.file} — register it in RAILS/test/known_failures.yml with a reason, or fix it"
                 end
      end
      outcomes.select { |o| o.status == :pass }.each do |outcome|
        spec = entries[outcome.file]
        next unless spec && applies?(spec, env)

        lines << "STALE LEDGER ENTRY #{outcome.file} — green in #{env}; delete the entry or rescope its envs"
      end
      lines
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  Master::RailsCI.refuse_production!
  # Positional filter stays first-class (`run_all.rb scale`); flags mix freely.
  filter = nil
  json_path = nil
  failed_from = nil
  jobs = nil
  slice = nil
  argv = ARGV.dup
  while (arg = argv.shift)
    case arg
    when "--json" then json_path = argv.shift
    when "--failed-from" then failed_from = argv.shift
    when "--jobs" then jobs = Integer(argv.shift)
    when "--slice" then slice = [Integer(argv.shift), Integer(argv.shift)] # internal: --jobs workers
    else filter = arg
    end
  end

  write_json = lambda do |path, outcomes, violations|
    next unless path

    File.write(path, JSON.pretty_generate(
                       run_at: Time.now.utc.iso8601,
                       environment: Operator::RedLedger.environment,
                       outcomes: outcomes.map do |o|
                         row = { file: o.file, status: o.status.to_s, runs: o.runs, assertions: o.assertions, failures: o.failures }
                         row[:output] = o.output unless o.status == :pass
                         row
                       end,
                       ledger_violations: violations
                     ))
  end

  exit_code =
    if failed_from
      # Rerun only what a previous JSON marked red. The JSON carries repo-relative
      # paths exactly as the ledger and the summary print them, so the selection
      # is by exact path, not by substring hoping.
      red_paths = begin
        Operator::ContractSuite.failed_paths(failed_from, discovered: Operator::ContractSuite.new.files,
                                             root: Operator::ContractSuite::RAILS_ROOT)
      rescue ArgumentError => error
        warn "contracts: #{error.message}"
        write_json.call(json_path, [], [error.message])
        exit 1
      end
      if red_paths.empty?
        reason = "no failed files selected; no new verification performed"
        warn "contracts: #{reason}"
        write_json.call(json_path, [], [reason])
        exit 1
      end
      warn "contracts: rerunning #{red_paths.size} red file(s) from #{failed_from}"
      suite = Operator::ContractSuite.new(paths: red_paths)
      code = suite.run
      violations = Operator::RedLedger.violations(suite.outcomes)
      violations.each { |line| warn "contracts: #{line}" }
      write_json.call(json_path, suite.outcomes, violations)
      (code + violations.size).clamp(0, 255)
    elsif jobs && jobs > 1 && slice.nil?
      # Workers run slices of the file list and hand the parent a JSON
      # fragment. They spawn through Shared::Subprocess like every file run
      # does — the parent's bound is a backstop; each worker still applies the
      # per-file timeout to its own children. Worker output arrives per worker
      # rather than live, which is the price of bounded capture, and a worker
      # that exceeds it reports as failed rather than hanging the run.
      repo_root = File.expand_path("..", Operator::ContractSuite::RAILS_ROOT)
      list = Operator::ContractSuite.new(filter:).files
      if list.empty?
        warn "contracts: no test files"
        write_json.call(json_path, [], ["no test files"])
        exit 1
      end
      jobs = [jobs, list.size].min
      slice_size = (list.size.to_f / jobs).ceil
      outcomes = Dir.mktmpdir("contracts-") do |directory|
        jobs.times.flat_map do |index|
          fragment = File.join(directory, "#{index}.json")
          expected = list.each_with_index.filter_map do |path, offset|
            path.delete_prefix("#{Operator::ContractSuite::RAILS_ROOT}/") if offset % jobs == index
          end
          child = [RbConfig.ruby, File.expand_path(__FILE__)]
          child << filter if filter
          child += ["--json", fragment, "--slice", index.to_s, jobs.to_s]
          status = begin
            out, observed = Shared::Subprocess.capture2e(*child, timeout: (slice_size + 1) * Operator::ContractSuite::TIMEOUT, chdir: repo_root)
            $stdout.write(out)
            observed
          rescue Shared::Subprocess::TimeoutError, SystemCallError => error
            warn "contracts: worker #{index} failed: #{error.message}"
            nil
          end
          Operator::ContractSuite.worker_outcomes(fragment, expected: expected, status: status)
        end
      end
      outcomes.select { |o| o.status == :worker_error }.each { |o| warn "contracts: #{o.file}: #{o.output}" }
      violations = Operator::RedLedger.violations(outcomes)
      violations.each { |line| warn "contracts: #{line}" }
      write_json.call(json_path, outcomes, violations)
      red = outcomes.count { |o| o.status != :pass }
      toolchain = outcomes.count { |o| Operator::ContractSuite.toolchain_gap?(o) }
      puts("contracts: #{outcomes.size} file(s) across #{jobs} workers, #{red - toolchain} red, " \
           "#{toolchain} inconclusive (toolchain required), #{violations.size} ledger violation(s)")
      (red + violations.size).clamp(0, 255)
    else
      suite = Operator::ContractSuite.new(filter:, slice:)
      code = suite.run
      violations = slice ? [] : Operator::RedLedger.violations(suite.outcomes)
      violations.each { |line| warn "contracts: #{line}" }
      write_json.call(json_path, suite.outcomes, violations)
      (code + violations.size).clamp(0, 255)
    end
  exit(exit_code)
end
