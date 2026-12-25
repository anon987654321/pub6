#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "optparse"
require_relative "client"
require_relative "chain"

# A hard spend ceiling for a graph run. The chain asks before each paid step
# with that step's estimate; local ffmpeg steps cost nothing.
class RepligenBudget
  attr_reader :remaining

  def initialize(usd)
    @remaining = Float(usd)
    raise ArgumentError, "budget must be positive" unless @remaining.positive?
  end

  def consume!(amount)
    @remaining -= Float(amount)
    raise "repligen budget exhausted: $#{format('%.2f', @remaining)} remaining" if @remaining.negative?
  end
end

options = {
  chain: "spectacle", subject: "johann", out: Dir.pwd, plan: false,
  budget: nil, source: nil, reference: nil, until_step: nil, force: false
}
OptionParser.new do |parser|
  parser.banner = "Usage: ruby STUDIO/repligen/repligen.rb [--plan] --chain NAME --subject NAME --source PATH [--reference PATH] [--until STEP] [--out DIR] [--budget USD] [--force]"
  parser.on("--chain NAME", "chain name from chains.yml (default spectacle)") { |value| options[:chain] = value }
  parser.on("--subject NAME", "subject directory under STUDIO/photo/selfie (default johann)") { |value| options[:subject] = value }
  parser.on("--source PATH", "starting frame") { |value| options[:source] = value }
  parser.on("--reference PATH", "reference photograph for the identity gate") { |value| options[:reference] = value }
  parser.on("--until STEP", "run steps up to and including this id") { |value| options[:until_step] = value }
  parser.on("--out DIR", "output directory (default current directory)") { |value| options[:out] = value }
  parser.on("--plan", "validate the graph and estimate cost; spend nothing") { options[:plan] = true }
  parser.on("--budget USD", Float, "hard spend ceiling; refuses a chain with an unpriced step") { |value| options[:budget] = value }
  parser.on("--force", "continue past a failed identity gate (pipeline test only)") { options[:force] = true }
end.parse!

if options[:plan]
  puts JSON.pretty_generate(
    Studio::ReplicateClient::Chain.plan(
      definition: options[:chain], source: options[:source],
      reference: options[:reference], until_step: options[:until_step]
    )
  )
  exit 0
end

raise ArgumentError, "--source is required for a run" if options[:source].to_s.empty?

client = Studio::ReplicateClient.new
budget = options[:budget] ? RepligenBudget.new(options[:budget]) : nil
result = Studio::ReplicateClient::Chain.run_graph(
  client: client,
  source: options[:source],
  definition: options[:chain],
  subject: options[:subject],
  directory: options[:out],
  budget: budget,
  reference: options[:reference],
  until_step: options[:until_step],
  force: options[:force]
)
puts JSON.pretty_generate(result)
