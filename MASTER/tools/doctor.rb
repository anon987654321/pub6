#!/usr/bin/env ruby
# frozen_string_literal: true

# bin/operator doctor: checkout and host readiness, separate from the
# MASTER runtime doctor at bin/doctor and the interactive /doctor. It reports
# environment traps this repo has cost sessions hours, one line each.
# Read-only; it changes nothing.
#
#   ok    the thing is fine
#   warn  works, but is about to cost you
#   FAIL  something that stops work is wrong, with the fix on the same line
#
# --remote adds the one ssh probe to vm23 (read-only).

require_relative "../lib/io/exec"
require_relative "../lib/boot/paths"
require_relative "../lib/io/lane_quota"
require "json"
require "etc"

ROOT = File.expand_path("../..", __dir__)
MASTER = File.join(ROOT, "MASTER")
REMOTE = ARGV.include?("--remote")
@worst = :ok

def say(level, area, message)
  @worst = :FAIL if level == :FAIL
  @worst = :warn if level == :warn && @worst == :ok
  puts format("%-5s doctor0 at %-9s %s", level, area, message)
end

def run(*argv, timeout: 20)
  out, status = Master::Io::Exec.capture2e(*argv, timeout:)
  [out.to_s, status.success?]
rescue StandardError
  ["", false]
end

# --- disk: the failure that blocked every tool in one session --------------------
def disk
  out, ok = run("df", "-kP", ROOT)
  free_gb = ok ? out.lines.last.to_s.split[3].to_f / (1024 * 1024) : nil
  return say(:warn, "disk", "cannot read free space") unless free_gb

  text = format("%.1f GiB free", free_gb)
  if free_gb < 2
    say(:FAIL, "disk", "#{text}: ENOSPC below ~1 GiB; `git worktree remove <path>` frees a stray tree")
  elsif free_gb < 5 then say(:warn, "disk", "#{text}: a full-suite run or a render can fill this")
  else say(:ok, "disk", text)
  end
end

# --- rubies: which one runs MASTER, and the stray json that breaks its boot ---------
def rubies
  versions = Dir[File.join(Dir.home, ".rbenv", "versions", "*")].map { |d| File.basename(d) }.sort
  chosen, ok = run(File.join(MASTER, "bin", "ruby"), "-e", "print RUBY_VERSION")
  say(ok ? :ok : :warn, "ruby", "installed #{versions.join(', ')}; MASTER runs #{ok ? chosen.lines.last.to_s.strip : 'unresolved'}")

end

# The only honest answer to whether MASTER boots is to boot it. A stray newer json
# in the gem directory once raised "already activated json" here; the entrypoint
# now pins the Gemfile's version, so this reports what actually happens.
def boot
  # "/model" starts the runtime and prints the active model without a model call;
  # "--version" is not a flag bin/master knows and exits non-zero.
  out, ok = run(File.join(MASTER, "bin", "master"), "/model")
  if ok && out.lines.any? { |l| l.start_with?("model:") }
    say(:ok, "boot", "bin/master starts")
  else
    last = out.lines.reject { |l| l =~ /^ruby0|warning:/ }.last.to_s.strip[0, 140]
    say(:FAIL, "boot", "bin/master does not start: #{last}")
  end
end

# --- parse: a file that does not parse stops the runtime before any check can say why ---
def parse
  require File.join(MASTER, "lib", "operator", "parse_sweep")
  broken = Operator::ParseSweep.failures(ROOT)
  return say(:ok, "parse", "every tracked Ruby file parses") if broken.empty?

  say(:FAIL, "parse", "#{broken.size} file(s) do not parse, first #{Operator::ParseSweep.render(broken.first(1))}")
end

# --- bundle: a stale install fails every rake run with an error nobody reads ---
def bundle
  return say(:warn, "bundle", "bundler not found: gem install bundler") if run("bundle", "--version").last == false

  out, ok = run("bundle", "check", "--gemfile", File.join(MASTER, "Gemfile"))
  say(ok ? :ok : :warn, "bundle", ok ? "install satisfied" : out.lines.last.to_s.strip[0, 120])
end

# --- .master: the journal, saved model and run locks live here; a read-only
# directory stalls /fix before it starts, and a held lock means another run
# is live (see bin/operator lock-sweep)
def workspace
  dir = File.join(MASTER, ".master")
  return say(:warn, ".master", "missing; the first writing run creates it") unless File.directory?(dir)

  if File.writable?(dir)
    locks = Dir[File.join(dir, "**", "*.lock")].size
    say(locks.zero? ? :ok : :warn, ".master", "writable; #{locks} .lock file(s) present#{locks.zero? ? '' : ' - a run may be live'}")
  else
    say(:FAIL, ".master", "not writable by #{Etc.getlogin || Etc.getpwuid(Process.uid).name}; /fix cannot journal or lock")
  end
end

# --- hooks: the commit guards only exist where core.hooksPath points at them -------------
def hooks
  path, = run("git", "-C", ROOT, "config", "core.hooksPath")
  return say(:ok, "hooks", "commit guards installed (#{path.strip})") if path.strip.end_with?("githooks")

  say(:warn, "hooks", "no commit guards in this checkout, so a Ruby file that does not parse can be committed: bin/operator hooks")
end

# --- worktrees: each is a full checkout; merged ones are dead weight ----------------
def worktrees
  out, = run("git", "-C", ROOT, "worktree", "list", "--porcelain")
  rows = out.split("\n\n").map { |b| b.lines.to_h { |l| k, v = l.chomp.split(" ", 2); [k, v] } }.reject { |r| r["worktree"] == ROOT }
  return say(:ok, "worktrees", "none besides the shared checkout") if rows.empty?

  merged = rows.select do |r|
    branch = r["branch"].to_s.delete_prefix("refs/heads/")
    !branch.empty? && system("git", "-C", ROOT, "merge-base", "--is-ancestor", branch, "HEAD", out: File::NULL, err: File::NULL)
  end
  mb = rows.sum { |r| File.directory?(r["worktree"]) ? run("du", "-sk", r["worktree"]).first.to_i / 1024 : 0 }
  level = rows.size > 6 ? :warn : :ok
  say(level, "worktrees", "#{rows.size} (#{mb} MB), #{merged.size} merged and removable: #{merged.map { |r| File.basename(r['worktree']) }.first(6).join(' ')}")
end

# --- git: what is only here ------------------------------------------------------------
def git_state
  branch, = run("git", "-C", ROOT, "rev-parse", "--abbrev-ref", "HEAD")
  ahead, = run("git", "-C", ROOT, "rev-list", "--count", "origin/main..HEAD")
  behind, = run("git", "-C", ROOT, "rev-list", "--count", "HEAD..origin/main")
  dirty, = run("git", "-C", ROOT, "status", "--porcelain")
  tracked = dirty.lines.grep(/\A[ MADRC]{2}/).size
  say(ahead.to_i.positive? || behind.to_i.positive? ? :warn : :ok, "git",
      "#{branch.strip}: #{ahead.to_i} ahead of origin/main, #{behind.to_i} behind (as of the last fetch); #{tracked} tracked files modified")
end

# --- model lanes: the thing /fix cannot do without -----------------------------------------
def saved_model
  config = MasterPaths.config_file(root: MASTER)
  pin = File.file?(config) ? File.read(config)[/^model:\s*(\S+)/, 1] : nil
  detail = pin ? "saved model #{pin}" : "no saved model in #{config}; the pool routes, or set MASTER_MODEL"
  say(pin ? :ok : :warn, "model", detail)
end

def lanes
  saved_model
  tags, ok = run("curl", "-s", "-m", "3", "http://127.0.0.1:11434/api/tags")
  models = ok ? JSON.parse(tags)["models"].to_a.map { |m| m["name"] } : []
  say(models.empty? ? :warn : :ok, "ollama", models.empty? ? "not answering on 11434: no local lane" : "#{models.size} models: #{models.first(4).join(', ')}")

  dead = Master::Io::LaneQuota.report
  if dead.empty?
    say(:ok, "dead", "no configured or recorded dead lanes")
  else
    names = dead.first(6).map { |line| line.split(": ", 2).first }
    summary = "#{dead.size} configured or recorded: #{names.join(', ')}"
    summary += "…" if dead.size > 6
    say(:warn, "dead", summary)
  end
rescue StandardError => e
  say(:warn, "model", "lane check failed: #{e.class}")
end

# stray processes that hold CPU, RAM or a worktree
def processes
  out, = run("ps", "-axo", "pid=,etime=,command=")
  busy = %r{bin/master /fix|demucs|afplay|ruby dilla\.rb|mlx_audio\.server}
  hits = out.lines.select { |l| l =~ busy && l !~ /doctor/ }
  return say(:ok, "procs", "no /fix, audio or render processes running") if hits.empty?

  say(:warn, "procs", "#{hits.size} running: " + hits.first(4).map { |l| l.split(" ", 3).then { |p, e, c| "#{p}(#{e}) #{c[0, 38]}" } }.join("; "))
end

# vm23, read only
def remote
  return unless REMOTE

  key = File.join(Dir.home, ".ssh", "id_ed25519_brgen")
  # The remote command only prints; the counting happens here in Ruby, not in
  # a piped wc on the box (SHELL_DISCIPLINE). The trailing true keeps the ssh
  # status clean the way the echo-wrapped version did.
  out, ok = run("ssh", "-i", key, "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "dev@brgen.no", "cd /home/dev/pub5 && git rev-parse --short HEAD && ls -d /home/dev/.pub5-vps-deploy.lock 2>/dev/null; tmux ls 2>/dev/null; true")
  return say(:FAIL, "vm23", "ssh failed: key #{key}") unless ok

  lines = out.lines.map(&:chomp).reject(&:empty?)
  sha = lines.shift.to_s
  lock = lines.count { |line| line.include?(".pub5-vps-deploy.lock") }
  tmux = lines.size - lock
  head, = run("git", "-C", ROOT, "rev-parse", "--short", "origin/main")
  say(sha == head.strip ? :ok : :warn, "vm23", "checkout #{sha} (origin/main #{head.strip}); deploy lock #{lock.zero? ? 'free' : 'HELD'}; tmux sessions #{tmux}")
end

disk
rubies
bundle
boot
parse
hooks
worktrees
git_state
lanes
processes
workspace
remote
puts "doctor0: #{@worst == :ok ? 'all clear' : "#{@worst} above; fix those first"}"
exit(@worst == :FAIL ? 1 : 0)
