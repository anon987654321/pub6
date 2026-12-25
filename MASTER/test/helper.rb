# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require_relative "../lib/master"

# Minitest 6 dropped minitest/mock; the suite needs only Object#stub.
class Object
  def stub(name, value)
    owner = singleton_class
    original = owner.instance_method(name) if owner.method_defined?(name, false) || owner.private_method_defined?(name, false)
    owner.define_method(name) { |*args, **kw, &blk| value.respond_to?(:call) ? value.call(*args, **kw, &blk) : value }
    begin
      yield self
    ensure
      owner.remove_method(name)
      owner.define_method(name, original) if original
    end
  end
end

# Sets MASTER_CONCURRENCY for the block and restores the old value after it.
module ConcurrencyOverride
  def with_concurrency(limit)
    old = ENV["MASTER_CONCURRENCY"]
    ENV["MASTER_CONCURRENCY"] = String(limit)
    yield
  ensure
    old ? ENV["MASTER_CONCURRENCY"] = old : ENV.delete("MASTER_CONCURRENCY")
  end
end

# A provider that replays scripted replies and records what it was sent.
class ScriptedProvider
  attr_reader :requests

  def initialize(*replies)
    @replies = replies
    @requests = []
  end

  def label = "scripted:test"

  def chat(system:, history:, tools:)
    @requests << { system: system, history: history.dup, tools: tools }
    @replies.shift || { text: "status: INCONCLUSIVE", calls: [] }
  end
end

# A terminal stand-in: keys arrive as keystrokes, output is collected.
class FakeTerminal
  attr_reader :written

  def initialize(keys = [], tty: true)
    @keys = keys.dup
    @tty = tty
    @written = +""
  end

  def tty? = @tty
  def raw = yield
  def getch = @keys.shift
  def wait_readable(_timeout = nil) = true
  def print(text) = @written << text.to_s
  def puts(text = "") = @written << "#{text}\n"
  def gets = "#{@keys.shift}\n"
end

module TestHelpers
  # A check that needs a host tool the checkout does not own skips by name.
  # Verification accepts only the skips this declares, and prints them.
  def requires(*names)
    absent = Master::Capabilities.missing(names)
    return if absent.empty?

    Master::Capabilities.record_skip(absent)
    skip "#{Master::Capabilities::SKIP_PREFIX}: #{absent.join(', ')} unavailable"
  end

  def call(name, args, id: "c#{rand(1000)}") = { id: id, name: name, args: args }
  def say(text) = { text: text, calls: [] }
  def act(*calls) = { text: "", calls: calls }

  def council_critique(index)
    ids = (1..12).reject { |i| (i - 1) / 4 == index }
    JSON.generate(ids.to_h do |i|
      ["c#{i}", { critique: "Critique #{index}: tradeoff for c#{i}",
                 proposals: 3.times.map { |j| "Alternative #{index}:#{i}:#{j}" } }]
    end)
  end

  def council_ballot(batch, keep: ["c1"])
    parents = (1..12).each_slice(3).to_a.fetch(batch)
    ids = parents.map { |i| "c#{i}" } + parents.flat_map { |i| (13 + (i - 1) * 6..18 + (i - 1) * 6).map { |j| "c#{j}" } }
    JSON.generate(ids.to_h { |id| [id, { decision: keep.include?(id) ? "KEEP" : "INCONCLUSIVE", reason: "fixture rationale #{id}" }] })
  end

  def council_ballots
    4.times.map { |batch| say(council_ballot(batch, keep: %w[c1 c13])) }
  end

  def revision_ballot
    JSON.generate((1..3).to_h { |i| ["r#{i}", { decision: i == 2 ? "KEEP" : "REJECT", reason: "fixture remedy #{i}" }] })
  end

  def git_repo(dir)
    system("git", "-C", dir, "init", "-q", exception: true)
    # Detached Git maintenance can race teardown of this temporary repository.
    system("git", "-C", dir, "config", "maintenance.auto", "false", exception: true)
    system("git", "-C", dir, "config", "user.email", "t@example.invalid", exception: true)
    system("git", "-C", dir, "config", "user.name", "test", exception: true)
  end

  def commit_all(dir)
    system("git", "-C", dir, "add", "-A", exception: true)
    system("git", "-C", dir, "commit", "-qm", "seed", exception: true)
  end

  # Duck-types Master::Log: out(unit, fact, io:), finding(obj, io:).
  def quiet_log
    Module.new do
      def self.lines = (@lines ||= [])

      def self.out(unit, fact, io: nil)
        lines << "#{unit}0: #{fact}"
      end

      def self.finding(finding, io: nil)
        out("law", finding.to_s, io: io)
      end
    end
  end
end

Minitest.after_run { Master::Capabilities.report }
