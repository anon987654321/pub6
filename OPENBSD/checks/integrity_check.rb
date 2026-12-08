#!/usr/bin/env ruby
# frozen_string_literal: true

# OPENBSD integrity chain — production, phantom FK, frontend, relayd, domain, crawl inventory.

require_relative "../lib/utf8"
require_relative "../lib/check_environment"
require_relative "../../MASTER/lib/master/production_host"
require_relative "../../MASTER/lib/master/process_runner"

INTEGRITY_ROOT = File.expand_path("../..", __dir__)

# Exit 3 is how a subprocess check says it measured nothing: crawl_probe with no
# app listening. This is the existing subprocess exit convention.
INTEGRITY_INCONCLUSIVE = 3
INTEGRITY_CHECK_TIMEOUT = 1800

# The check's own command, run from the repo root. Returns [output, verdict],
# the verdict true, false or :inconclusive.
RUN_CHECK = lambda do |cmd|
  out, status = Master::ProcessRunner.capture(cmd, cwd: INTEGRITY_ROOT, timeout: INTEGRITY_CHECK_TIMEOUT)
  [out, status == INTEGRITY_INCONCLUSIVE ? :inconclusive : status.zero?]
rescue SystemCallError => error
  ["#{error.class}: #{error.message}", false]
end

# Every check in order, sorted into failures, warnings and skips. skip_reason
# decides each skip from the needs the check declares, so vps_health off the box
# is skipped by the same rule as any other check and never executed.
# One check's outcome block: the failures branch is its own method so the
# per-check walk stays a flat sequence of guard clauses (LINEARITY).
def integrity_record_failure(check, out, report, io, label)
  report[:failures] << check.name

  io.puts "#{label} fail"
  io.puts out unless out.strip.empty?
  # A box-side check that cannot connect usually means a pull with no deploy.
  warn Deploy::CheckEnvironment.post_pull_warning if
    Array(check.needs).include?(:vps) && (out.include?("Could not connect") || out.include?("failed"))
end

def integrity_run(checks, root: INTEGRITY_ROOT, on_vps: Deploy::Environment.on_vps?, execute: RUN_CHECK, io: $stdout)
  report = { failures: [], warnings: [], skipped: [], inconclusive: [] }
  checks.each do |check|
    label = "integrity0: #{check.name}"

    script = File.join(root, check.path)
    unless File.file?(script)
      if check.optional
        report[:warnings] << "#{check.name}: missing #{check.path}"
      else
        integrity_record_failure(check, "required check missing: #{check.path}", report, io, label)
      end
      next
    end

    if (reason = Deploy::CheckEnvironment.skip_reason(check, on_vps:))
      report[:skipped] << "#{check.name}: #{reason}"
      report[:inconclusive] << check.name unless check.optional || Array(check.needs).include?(:vps) && !on_vps
      io.puts "#{label} skip - #{reason}"
      next
    end

    out, ok = execute.call([Deploy::RubyRunner.check_ruby, script, *Array(check.args)])
    # A check that measured nothing is neither a pass nor a failure. It is listed
    # as skipped with its own reason, and blocks only under
    # CHECK_STRICT_INCONCLUSIVE=1, the same policy the RAILS runner applies.
    if ok == :inconclusive && !%w[1 true yes on].include?(ENV["CHECK_STRICT_INCONCLUSIVE"].to_s.downcase)
      report[:inconclusive] << check.name unless check.optional
      report[:skipped] << "#{check.name}: measured nothing - #{out.lines.first.to_s.strip}"
      io.puts "#{label} inconclusive"
      io.puts out unless out.strip.empty?
    elsif ok == true
      io.puts "#{label} ok"
    elsif check.optional
      report[:warnings] << "#{check.name}: #{out.strip}"
      io.puts "#{label} warn"
    else
      integrity_record_failure(check, out, report, io, label)
    end
  end

  report
end

return unless $PROGRAM_NAME == __FILE__

abort "integrity0: REFUSED production host; run repository checks off-host" if Master::ProductionHost.detected? || Deploy::Environment.on_vps?

report = integrity_run(Deploy::CheckEnvironment::INTEGRITY_CHECKS)
report[:skipped].each { |line| warn "integrity: skip - #{line}" }
report[:warnings].each { |line| warn "integrity: warn - #{line}" }

if report[:failures].empty?
  unless report[:inconclusive].empty?
    warn "integrity: INCONCLUSIVE - #{report[:inconclusive].join(', ')}"
    exit INTEGRITY_INCONCLUSIVE
  end
  puts "integrity: clean"
  exit 0
end

warn "integrity: #{report[:failures].size} check(s) failed: #{report[:failures].join(', ')}"
exit 1
