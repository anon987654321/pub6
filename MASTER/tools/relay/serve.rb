#!/usr/bin/env ruby
# frozen_string_literal: true

require "uri"
require_relative "daemon"

def usage
  puts <<~TEXT
    usage: ruby MASTER/tools/relay/serve.rb [--once] [--max-turns N]

    Required:
      MASTER_RELAY_DIR             fresh private directory MASTER is waiting in
      MASTER_RELAY_BACKEND_URL     OpenAI-compatible base URL, e.g. https://host/v1
      MASTER_RELAY_BACKEND_KEY     bearer key for the backend (omit for keyless)

    Optional:
      MASTER_RELAY_BACKEND_MODEL   override the model name in each request
      MASTER_RELAY_BACKEND_TIMEOUT seconds per backend call (default 600)
      MASTER_RELAY_BACKEND_ATTEMPTS tries per request, the first included (default 5)
      MASTER_RELAY_RETRY_BASE      first backoff in seconds (default 2)
      MASTER_RELAY_POLL            idle poll interval in seconds (default 0.5)
      MASTER_RELAY_MAX_TURNS       stop after N answered requests (default 0)
  TEXT
end

# A bad number is an operator mistake: name it, show the usage, exit 2 as every other bad argument does.
def integer_option(name, value)
  Integer(value)
rescue ArgumentError, TypeError
  warn "relay0: FAIL #{name} must be an integer, got #{value.inspect}"
  usage
  exit 2
end

max_turns = integer_option("MASTER_RELAY_MAX_TURNS", ENV.fetch("MASTER_RELAY_MAX_TURNS", "0"))
args = ARGV.dup
until args.empty?
  arg = args.shift
  case arg
  when "--once"
    max_turns = 1
  when "--max-turns"
    value = args.shift
    if value.nil? || value.empty?
      warn "relay0: FAIL --max-turns requires a value"
      usage
      exit 2
    end
    max_turns = integer_option("--max-turns", value)
  when "--help", "-h"
    usage
    exit 0
  else
    warn "relay0: FAIL unknown argument #{arg}"
    usage
    exit 2
  end
end

dir = ENV["MASTER_RELAY_DIR"].to_s
url = ENV["MASTER_RELAY_BACKEND_URL"].to_s
key = ENV["MASTER_RELAY_BACKEND_KEY"].to_s
if dir.empty? || url.empty?
  warn "relay0: FAIL MASTER_RELAY_DIR and MASTER_RELAY_BACKEND_URL are required"
  usage
  exit 2
end

begin
  daemon = Master::RelayDaemon.new(
    dir: dir,
    backend_url: url,
    backend_key: key,
    model: ENV["MASTER_RELAY_BACKEND_MODEL"],
    timeout: ENV.fetch("MASTER_RELAY_BACKEND_TIMEOUT", "600"),
    attempts: ENV.fetch("MASTER_RELAY_BACKEND_ATTEMPTS", "5"),
    retry_base: ENV.fetch("MASTER_RELAY_RETRY_BASE", "2"),
    poll: ENV.fetch("MASTER_RELAY_POLL", "0.5"),
    max_turns: max_turns
  )
  host = URI.parse(url).host
  puts "relay0: serving; backend #{host}; turns0: 0"
  turns = daemon.run
  puts "relay0: stopped; turns0: #{turns}"
rescue Master::RelayDaemon::Error => e
  warn "relay0: FAIL #{e.message}"
  exit 1
end
