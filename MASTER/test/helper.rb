# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require_relative "../lib/master"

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

module TestHelpers
  def call(name, args, id: "c#{rand(1000)}") = { id: id, name: name, args: args }
  def say(text) = { text: text, calls: [] }
  def act(*calls) = { text: "", calls: calls }

  def council_critique(index)
    ids = (1..12).reject { |i| (i - 1) / 4 == index }
    JSON.generate(ids.to_h { |i| ["c#{i}", "Critique #{index}: tradeoff for c#{i}"] })
  end

  def git_repo(dir)
    system("git", "-C", dir, "init", "-q", exception: true)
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
