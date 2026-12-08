#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "rbconfig"
require_relative "../../MASTER/lib/master/production_host"
require_relative "../../MASTER/lib/master/process_runner"
require "yaml"
require_relative "../lib/utf8"
require_relative "../lib/token_echo"

ROOT = File.expand_path("../..", __dir__)
RAILS_ROOT = File.join(ROOT, "RAILS")
RELAYD = File.join(ROOT, "OPENBSD", "mirror", "etc", "relayd.conf")
HTTPD = File.join(ROOT, "OPENBSD", "mirror", "etc", "httpd.conf")
APPS_YML = File.join(RAILS_ROOT, "apps.yml")

# The apps vm23 serves. A deployed: false app (apps.yml) lives in the tree with
# no domain, relay or production host yet, so the smoke contract skips it.
def deployed_apps
  YAML.safe_load(File.read(APPS_YML)).fetch("apps", {}).reject { |_name, meta| meta["deployed"] == false }
end

def assert_forward(relayd_text, failures, name, port, domain)
  # relayd uses a named table plus a forward line in the relay, not a named
  # backend block. Check both halves against the same service name.
  failures << "relayd: missing backend table <#{name}>" unless relayd_text.match?(/^table\s+<#{Regexp.escape(name)}>\s+\{/)
  failures << "relayd: missing forward port #{port} for #{name}" unless relayd_text.match?(/^\s*forward to <#{Regexp.escape(name)}> port #{port} check http "\/up"/)
  failures << "relayd: missing Host route for #{domain} in #{name}" unless relayd_text.match?(/^\s*match request header "Host" value "#{Regexp.escape(domain)}" forward to <#{Regexp.escape(name)}>/)
end

def check_relayd(failures)
  unless File.file?(RELAYD)
    failures << "missing tracked relayd.conf template"
    return
  end

  relayd = File.read(RELAYD)
  failures << "relayd: missing X-Forwarded-Proto" unless relayd.include?("X-Forwarded-Proto")
  failures << "relayd: missing /up health check" unless relayd.include?('check http "/up"')

  apps = deployed_apps
  apps.each do |name, metadata|
    assert_forward(relayd, failures, name, metadata.fetch("port"), metadata.fetch("domain"))
  end
end

# Port 80 is httpd's: the ACME location, then a 301 to HTTPS for the rest.
# The part that matters most is the ACME location:
# acme-client writes HTTP-01 challenges to /var/www/acme, which is "/acme" inside
# httpd's chroot. Lose the location and renewal fails without a word until every
# certificate lapses.
def check_httpd(failures, source = nil)
  source ||= File.file?(HTTPD) ? File.read(HTTPD) : nil
  return failures << "missing tracked httpd.conf" unless source

  check_httpd_listener(failures, source)
  check_httpd_locations(failures, source)
  check_httpd_acme(failures, source)
end

def check_httpd_listener(failures, source)
  failures << "httpd: must have exactly one server block for ACME only" unless source.scan(/^\s*server\b/).length == 1
  listeners = source.lines.grep(/^\s*listen\s/)
  return if listeners.length == 1 && listeners.first.match?(/\A\s*listen on 0\.0\.0\.0 port 80\s*\z/)

  failures << "httpd: only 0.0.0.0:80 may listen; TLS and app traffic belong to relayd"
end

HTTPD_LOCATIONS = ['location "/.well-known/acme-challenge/*" {', "location * {"].freeze
HTTPD_REDIRECT = ['block return 301 "https://$HTTP_HOST$REQUEST_URI"'].freeze

# ACME first, then the one catch-all redirect: httpd matches locations in
# order, so a redirect ahead of ACME would answer challenges with a 301.
def check_httpd_locations(failures, source)
  unless source.lines.grep(/^\s*location\s/).map(&:strip) == HTTPD_LOCATIONS
    failures << "httpd: only the ACME location, then one catch-all redirect, may be served"
  end
  unless source.scan(/\bblock\s+return\b.*$/).map(&:strip) == HTTPD_REDIRECT
    failures << "httpd: the catch-all must be exactly a 301 to https://$HTTP_HOST$REQUEST_URI"
  end
  foreign = %r{\broot\s+(?!["']/acme["'])|port\s+6666|/postpro}i
  failures << "httpd: non-ACME content is forbidden" if source.match?(foreign)
end

def check_httpd_acme(failures, source)
  acme = source[%r{location "/\.well-known/acme-challenge/\*" \{(.*?)\}}m, 1]
  return failures << "httpd: no /.well-known/acme-challenge/ location" if acme.nil?
  return if acme.include?('root "/acme"') && acme.include?("request strip 2")

  failures << "httpd: ACME location must map /var/www/acme through root \"/acme\" and request strip 2"
end

MASTER_RC = File.join(ROOT, "OPENBSD", "mirror", "etc", "rc.d", "master")
MASTER_RUNTIME = File.join(ROOT, "MASTER", "lib", "master", "web.rb")

# Every path rc.d/master's post-start block asks the local Falcon for, with the
# line that asks.
def warmup_requests(rc_text)
  rc_text.each_line.filter_map do |line|
    path = line[%r{http://127\.0\.0\.1:\$\{?PORT\}?(/[^"'\s]*)}, 1]
    [path, line] if path && line.include?("curl")
  end
end

# Only the unauthenticated loopback health route is a readiness contract.
# The rehearsal below independently exercises it against the running runtime.
def master_loopback_health_paths
  return [] unless File.file?(MASTER_RUNTIME)

  source = File.read(MASTER_RUNTIME, encoding: "UTF-8")
  return [] unless source.include?('when ["GET", "/up"]') &&
                   source.include?('request.request_method == "GET" && request.path == "/up"')

  %w[/up]
end

# Retain the legacy startup template until the candidate passes migration and
# rollback acceptance. This checks its token-free health request, not whether
# the old service can boot the new application.
def check_master_rc(failures, rc_text = (File.read(MASTER_RC) if File.file?(MASTER_RC)), health_paths = master_loopback_health_paths)
  return failures << "rc.d/master: startup template missing" unless rc_text

  requests = warmup_requests(rc_text)
  failures << "rc.d/master: no warmup request to the local port" if requests.empty?
  unless requests.any? { |request| health_paths.include?(request.first.split("?").first) }
    failures << "rc.d/master: no unauthenticated loopback health request (#{health_paths.join(' ')})"
  end

  requests.each do |path, line|
    failures << "rc.d/master: warmup #{path} carries a credential" if line.match?(/token=|Authorization:|X-Token/i)
    failures << "rc.d/master: warmup #{path} uses an authenticated metrics route" if path.start_with?("/chat/metrics")
  end
end

def check_apps_production(failures)
  apps = deployed_apps
  apps.each do |name, metadata|
    production = File.join(RAILS_ROOT, name, "config", "environments", "production.rb")
    next unless File.file?(production)

    text = File.read(production)
    baseline = File.join(RAILS_ROOT, "__shared", "config", "environments", "production_baseline.rb")
    text += "\n#{File.read(baseline)}" if text.include?("production_baseline") && File.file?(baseline)
    domain = metadata.fetch("domain")
    failures << "#{name}: production.rb missing assume_ssl" unless text.match?(/\bconfig\.assume_ssl\s*=\s*true\b/)

    failures << "#{name}: production.rb has force_ssl" if text.match?(/\bconfig\.force_ssl\s*=\s*true\b/)
    failures << "#{name}: production.rb missing host #{domain}" unless text.match?(/\b#{Regexp.escape(domain)}\b/)
    # Fix: /up check was performance theater (matching /upload)
    failures << "#{name}: production.rb missing /up host_authorization exclude" unless text.include?("/up")
    failures << "#{name}: production.rb missing /health host_authorization exclude" unless text.include?("/health")
    check_fleet_route(failures, name)
  end
end

# The fleet route draws controllers from the shared engine, so it is asked only
# of apps whose Gemfile mounts pub5-shared. master's own HealthController answers
# /health with TTS, git and container state, which check_master_web and
# health_check.rb read; mrdamascy is standalone and answers /up alone.
def check_fleet_route(failures, name)
  gemfile = File.join(RAILS_ROOT, name, "Gemfile")
  return unless File.file?(gemfile) && File.read(gemfile).include?('gem "pub5-shared"')

  routes = File.join(RAILS_ROOT, name, "config", "routes.rb")
  return unless File.file?(routes) && !File.read(routes).include?("fleet.rb")

  failures << "#{name}: routes must load shared fleet health endpoint"
end

def check_master_web(failures, runner: Master::ProcessRunner)
  # Release smoke must exercise Rails through Falcon, not merely the shared
  # dispatcher through WEBrick. The probe uses a frozen, installed bundle.
  commands = [
    ["RAILS/test/master_web_face_contract_test.rb"],
    ["RAILS/master/probe.rb", "--rehearse"]
  ]
  commands.each do |command|
    output, status = runner.capture([RbConfig.ruby, *command], cwd: ROOT, timeout: 120)
    failures << "#{command.join(' ')}: exit #{status}\n#{output}" unless status.zero?
  end
end

def check_operator(failures)
  bootstrap_path = File.join(ROOT, "OPENBSD", "BOOTSTRAP.sh")
  bootstrap = File.file?(bootstrap_path) ? File.read(bootstrap_path) : ""
  failures << "BOOTSTRAP.sh: production db:seed is not explicitly gated" unless bootstrap.include?("RUN_PRODUCTION_SEEDS")

  installer_path = File.join(ROOT, "OPENBSD", "OPERATOR.sh")
  installer = File.file?(installer_path) ? File.read(installer_path) : ""
  failures << "missing canonical OPENBSD/OPERATOR.sh" if installer.empty?
  %w[--plan --apply --verify].each do |mode|
    failures << "OPERATOR.sh: missing #{mode}" unless installer.include?(mode)
  end
  failures << "OPERATOR.sh: must copy only tracked mirror files" unless installer.include?('ls-files -z -- OPENBSD/mirror') && installer.include?('safe.directory=')
  failures << "OPERATOR.sh: must validate PF before applying" unless installer.include?('pfctl -nf "$MIRROR/etc/pf.conf"')
  failures << "OPERATOR.sh: must validate relayd before applying" unless installer.include?('relayd -n -f "$MIRROR/etc/relayd.conf"')
  failures << "OPERATOR.sh: must protect sshd_config" unless installer.include?('etc/ssh/sshd_config')
  failures << "OPERATOR.sh: must not invoke Ruby for filesystem installation" if installer.match?(/(?:^|[\s;&|])(?:ruby|bundle)\s/)
end

def check_system_configs(failures)
  # Relayd timeout
  relayd_text = File.file?(RELAYD) ? File.read(RELAYD) : ""
  if (relayd_timeout = relayd_text.match(/timeout\s+(\d+)/))
    failures << "relayd: timeout should allow slow document boot (>= 15000)" if relayd_timeout[1].to_i < 15_000
  end
end

# Definitions above, the run below, so test/test_check_fixtures.rb can hand each
# check the shape it must flag.
return unless $PROGRAM_NAME == __FILE__

abort "deploy smoke: REFUSED production host" if Master::ProductionHost.detected?

failures = []
check_relayd(failures)
check_httpd(failures)
check_master_rc(failures)
TokenEcho.check(failures, ROOT)
check_apps_production(failures)
check_master_web(failures)
check_operator(failures)
check_system_configs(failures)

if failures.any?
  warn "Deploy smoke check failures:"
  failures.each { |failure| warn "  - #{failure}" }
  exit 1
end

apps_count = deployed_apps.size
puts "Deploy smoke check passed (relayd and httpd templates + #{apps_count} production configs + RAILS/master runtime probes)."
