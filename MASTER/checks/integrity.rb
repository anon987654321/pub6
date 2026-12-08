# frozen_string_literal: true

require "rbconfig"
require_relative "../lib/master/production_host"
require_relative "../lib/master/process_runner"

module Deploy
  # Off-host evidence only. A missing instrument or incomplete measurement
  # cannot authorize a release, even if other checks pass.
  module Integrity
    ROOT = File.expand_path("../..", __dir__)
    CHECKS = {
      "production" => ["MASTER/checks/lib/production.rb"],
      "phantom_fk" => ["MASTER/checks/lib/source/phantom_foreign_keys.rb"],
      "frontend" => ["MASTER/checks/lib/source/frontend_production.rb"],
      "ingress" => ["MASTER/checks/lib/source/ingress.rb"],
      "pf_policy" => ["MASTER/checks/lib/source/pf_policy_check.rb"],
      "domain_align" => ["MASTER/checks/lib/source/domain_alignment.rb"],
      "crawl_inventory" => ["MASTER/tools/rails/crawl_probe.rb"],
      "schema_migration" => ["MASTER/checks/lib/source/schema_migration.rb"],
      "asset_freshness" => ["MASTER/checks/lib/source/generated_asset.rb"],
      "human_walkthrough" => ["MASTER/checks/lib/live/human_walkthrough.rb"],
      "falcon" => ["RAILS/master/probe.rb", "--rehearse"]
    }.freeze
    # These instruments were removed with the legacy operator. Their absence
    # is an explicit acceptance gap, not an optional or successful check.
    RELEASE_GAPS = %w[deploy_identity mirror_install transfer rollback live_health].freeze

    module_function

    def run(checks = CHECKS, root: ROOT, io: $stdout, runner: Master::ProcessRunner, gaps: [])
      raise ArgumentError, "integrity: REFUSED production host" if Master::ProductionHost.detected?

      failed, incomplete = run_checks(checks, root, runner, io, gaps)
      io.puts "integrity: incomplete - #{incomplete.join(', ')}" unless incomplete.empty?
      return failed_verdict(failed, io) unless failed.empty?

      incomplete_verdict(incomplete, io)
    end

    def run_checks(checks, root, runner, io, gaps)
      failed = []
      incomplete = gaps.dup
      incomplete << "no checks" if checks.empty?
      checks.each do |name, command|
        output, status = execute(command, root, runner)
        case status
        when 0 then io.puts "integrity0: #{name} PASS"
        when 3
          incomplete << name
          io.puts "integrity0: #{name} INCONCLUSIVE"
        else
          failed << name
          io.puts "integrity0: #{name} FAIL (exit #{status})"
        end
        io.puts output unless output.empty?
      end
      [failed, incomplete]
    end

    def failed_verdict(failed, io)
      io.puts "integrity: FAIL - #{failed.join(', ')}"
      1
    end

    def incomplete_verdict(incomplete, io)
      unless incomplete.empty?
        if %w[1 true yes on].include?(ENV["CHECK_STRICT_INCONCLUSIVE"].to_s.downcase)
          io.puts "integrity: FAIL - incomplete coverage"
          return 1
        end
        io.puts "integrity: INCONCLUSIVE - #{incomplete.join(', ')}"
        return 3
      end
      io.puts "integrity: clean"
      0
    end

    def execute(command, root, runner)
      path, *args = command
      script = File.join(root, path)
      return ["required check missing: #{path}", 1] unless File.file?(script)

      runner.capture([RbConfig.ruby, script, *args], cwd: root, timeout: 1800)
    rescue SystemCallError => error
      ["#{error.class}: #{error.message}", 1]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "integrity: REFUSED production host" if Master::ProductionHost.detected?
  exit Deploy::Integrity.run(gaps: Deploy::Integrity::RELEASE_GAPS)
end
