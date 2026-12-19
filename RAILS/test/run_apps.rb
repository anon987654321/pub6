#!/usr/bin/env ruby
# frozen_string_literal: true

# Runs each Rails app's whole suite, parses the red test files out of the
# output, and diffs them against the per-app red ledger — the same mechanism
# RAILS/test/run_all.rb enforces for the contract files, applied at session
# granularity (LLM-ergonomics ledger, item 2).
#
# The contract suite is cheap enough to run on every push, and its ledger
# makes a standing red visible. The app suites are deliberately too slow for
# a push gate, which is how inherited reds survived landings that never ran a
# full suite: nothing failed anywhere, and finding them meant rebuilding the
# base revision in a throwaway worktree. This runner turns that archaeology
# into a diff.
#
#   ruby RAILS/test/run_apps.rb                 # all four suites
#   ruby RAILS/test/run_apps.rb brgen amber     # the named apps only
#   ruby RAILS/test/run_apps.rb --json out.json # machine results alongside
#
# The ledger, RAILS/test/known_app_failures.yml, registers every red file a
# suite may legitimately leave red, with a reason and the revision that
# accepted it. A red file without a ledger row is unregistered and fails the
# run; a ledger row whose file went green is stale and fails the run. Both
# are the same refusal the contract ledger makes.
#
# Per app the runner does what RAILS/test/off_host_lane.md prescribes: a
# schema-loaded disposable test DB, a stylesheet build, then bin/rails test.
# It expects the lane environment (MASTER/tools/lane/bootstrap.sh, or any
# host where `bundle check` passes per app); it sets its own TEST_DB_ID.
#
# Exit status is the number of problems (unregistered reds + stale ledger
# rows + suites without a parsable receipt), capped at 255.

require "fileutils"
require "json"
require "optparse"
require "yaml"
require_relative "../__shared/lib/shared/subprocess"

module Operator
  class AppSuite
    TEST_DIR = __dir__
    RAILS_ROOT = File.expand_path("..", __dir__)
    LEDGER = File.join(TEST_DIR, "known_app_failures.yml")
    APPS = %w[brgen amber bsdports master].freeze
    TIMEOUT = Integer(ENV.fetch("APPS_TIMEOUT", "2700")) # brgen's full suite measured ~14 min
    RECEIPT = /\A(\d+) runs, \d+ assertions, (\d+) failures, (\d+) errors(?:, \d+ skips)?\z/

    Suite = Struct.new(:app, :status, :receipt, :red_files, :output)

    def initialize(apps:, json_path: nil, io: $stdout, timeout: TIMEOUT)
      @apps = apps
      @json_path = json_path
      @io = io
      @timeout = timeout
    end

    def run
      ledger = read_ledger
      suites = @apps.map { |app| run_suite(app, ledger.fetch(app, {})) }
      stale = stale_rows(suites, ledger)
      report(suites, stale)
      write_json(suites) if @json_path

      problems = suites.sum { |s| s.red_files.size }
      problems += stale.size
      problems += suites.count { |s| s.status != :ran }
      [problems, 255].min
    end

    private

    def read_ledger
      YAML.safe_load_file(LEDGER) || {}
    rescue Errno::ENOENT
      {}
    end

    def run_suite(app, app_ledger)
      @io.puts "== #{app}: full suite =="
      output, elapsed, process_status = run_command(app)
      # SimpleCov can print its report after the Minitest summary.
      receipt = output.lines.map(&:strip).reverse.find { |line| RECEIPT.match?(line) }
      files = parse_red_files(output, app)
      status = suite_status(receipt, process_status, files)
      red_files = files - app_ledger.keys
      @io.puts "== #{app}: #{receipt || 'no parsable receipt'} (#{elapsed.round}s, red files: #{red_files.size}) =="
      Suite.new(app, status, receipt, red_files, output)
    rescue StandardError => e
      @io.puts "== #{app}: suite failed to run (#{e.class}: #{e.message[0, 120]}) =="
      Suite.new(app, :error, nil, [], "#{e.class}: #{e.message}")
    end

    def suite_status(receipt, process_status, files)
      return :unparsable unless receipt

      runs, failures, errors = RECEIPT.match(receipt).captures.map(&:to_i)
      return :empty if runs.zero?
      return :ran if process_status.success? && failures.zero? && errors.zero?
      return :ran if process_status.exitstatus == 1 && failures + errors > 0 && !files.empty?

      :error
    end

    # The lane steps, one capture per step so a missing dartsass task cannot
    # take the whole suite with it.
    def run_command(app)
      dir = File.join(RAILS_ROOT, app)
      env = {
        "RAILS_ENV" => "test",
        "TEST_DB_ID" => "apps_#{$$}_#{app}",
        "PARALLEL_WORKERS" => "1",
        "BUNDLE_FROZEN" => "true",
      }
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      # A schema load needs a schema: RAILS/master is a face without a db
      # directory, and "bin/rails db:schema:load" there is a guaranteed red
      # that tells the reader nothing.
      capture(env, dir, "bin/rails", "db:schema:load") if File.exist?(File.join(dir, "db/schema.rb"))
      capture(env, dir, "bin/rails", "dartsass:build")
      stdout, stderr, status = rails_command(env, dir, "bin/rails", "test")
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      [stdout + stderr, elapsed, status]
    end

    def capture(env, dir, *command)
      stdout, stderr, status = rails_command(env, dir, *command)
      return if status.success?

      # The dart build is best-effort: an app without the task still tests.
      # The complaint can land on either stream, so both are searched.
      output = stdout + stderr
      return if command.last == "dartsass:build" && missing_dartsass_task?(output)

      raise "#{command.join(' ')} exited #{status.exitstatus}: #{output[0, 200]}"
    end

    def rails_command(env, dir, *args)
      Shared::Subprocess.capture3(RbConfig.ruby, *args, env: env, chdir: dir, timeout: @timeout)
    end

    def missing_dartsass_task?(output)
      output.match?(/(?:unrecognized command|unknown task|don't know how to build task|no such task)\s+['"`]?dartsass:build\b/i)
    end

    # Minitest prints each failure as `Class#test` either with a bracketed
    # location on the same line or with a backtrace line a few lines down.
    # Both carry the red file; the scan takes both shapes and keeps only
    # files that live in the app tree.
    def parse_red_files(output, app)
      paths = output.scan(/\[([^\]\s]+_test\.rb):\d+\]/).flatten +
              output.scan(/^\s+((?:\w:[\/\\])?[\w\/._-]+_test\.rb):\d+/).flatten
      app_root = File.join(RAILS_ROOT, app)
      paths.map { |path| File.expand_path(path, app_root) }
           .select { |path| path.start_with?("#{app_root}/") }
           .map { |path| path.delete_prefix("#{app_root}/") }
           .uniq.sort
    end

    def stale_rows(suites, ledger)
      ledger.filter_map do |app, rows|
        suite = suites.find { |s| s.app == app }
        next unless suite&.status == :ran

        red_now = parse_red_files(suite.output, app)
        rows.keys.reject { |file| red_now.include?(file) }.map { |file| [app, file] }
      end.flatten(1)
    end

    def report(suites, stale)
      suites.each do |suite|
        summary = suite.status == :ran ? suite.receipt : suite.status
        @io.puts "apps: #{suite.app}: #{summary}"
        suite.red_files.each do |file|
          @io.puts "apps:   UNREGISTERED RED #{suite.app}/#{file} — register it in RAILS/test/known_app_failures.yml with a reason, or fix it"
        end
      end
      stale.each do |(app, file)|
        @io.puts "apps:   STALE LEDGER ROW #{app}/#{file} went green — remove the row, the tree no longer tells that lie"
      end
      ran = suites.count { |s| s.status == :ran }
      @io.puts "apps: #{ran}/#{@apps.size} suite receipt(s), #{suites.sum { |s| s.red_files.size }} unregistered red(s), #{stale.size} stale row(s)"
    end

    def write_json(suites)
      FileUtils.mkdir_p(File.dirname(@json_path))
      File.write(@json_path, JSON.pretty_generate({
        suites: suites.map do |suite|
          # output is the captured suite text (a String), not an Array.
          { app: suite.app, status: suite.status.to_s, receipt: suite.receipt,
            red_files: suite.red_files, output_tail: suite.output[-2000..] || suite.output }
        end,
      }))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { json: nil }
  parser = OptionParser.new do |opts|
    opts.banner = "usage: ruby RAILS/test/run_apps.rb [app...] [--json PATH]"
    opts.on("--json PATH", "write machine results") { |value| options[:json] = value }
  end
  apps = parser.parse(ARGV)
  apps = Operator::AppSuite::APPS if apps.empty?
  unknown = apps - Operator::AppSuite::APPS
  abort "unknown app(s): #{unknown.join(', ')} (known: #{Operator::AppSuite::APPS.join(', ')})" unless unknown.empty?

  exit Operator::AppSuite.new(apps: apps, json_path: options[:json]).run
end
