#!/usr/bin/env ruby
# frozen_string_literal: true

# Boot the real /fix container against a disposable repository.
# Unit tests stub the repair loop, so this catches a reader of a method that
# no longer exists before a commit touches MASTER/lib, MASTER/law or data.

require "fileutils"
require "tmpdir"
require_relative "../lib/master"

# A commit hook exports its own repository and index. The disposable repository
# would inherit them and stage its sample into the commit being made.
IO.popen(%w[git rev-parse --local-env-vars], &:readlines).each { |name| ENV.delete(name.chomp) }

Dir.mktmpdir("master-boot") do |dir|
  run = ->(*args) { system(*args, chdir: dir, exception: true) }
  run.call("git", "init", "-q")
  run.call("git", "config", "user.email", "boot@example.invalid")
  run.call("git", "config", "user.name", "boot")
  FileUtils.mkdir_p(File.join(dir, "MASTER"))
  File.write(File.join(dir, "MASTER", "sample.rb"), "def sample = 1\n")
  run.call("git", "add", "-A")
  run.call("git", "commit", "-qm", "boot")

  ledger = Master::Ledger.new
  tools = Master::Tools.new(root: dir, ledger: ledger)
  result = Master::Fix.new(root: dir, tools: tools, ledger: ledger, log: Master::Log).run(["MASTER/sample.rb"])
  unless %w[PASS INCONCLUSIVE].include?(result.status)
    abort("boot-smoke: /fix returned #{result.status}: #{result.reason}")
  end
end

puts "boot0: /fix container booted and scanned a disposable repository"
