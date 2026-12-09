# frozen_string_literal: true

require_relative "../../support/check_result"
require_relative "../../support/token_echo"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../../lib/master/production_host"

module Deploy
  # Source-only ingress contracts. Falcon is rehearsed independently.
  class IngressCheck
    ROOT = File.expand_path("../../../..", __dir__)

    def initialize(root: ROOT)
      @root = root
    end

    def run
      result = CheckResult.new
      failures = []
      check_relayd(failures)
      check_httpd(failures)
      check_master_rc(failures)
      TokenEcho.check(failures, @root)
      result.checked!(4)
      failures.each { |failure| result.fail(failure) }
      result
    end

    def check_relayd(failures)
      source = read("OPENBSD/mirror/etc/relayd.conf")
      return failures << "missing tracked relayd.conf" unless source

      failures.concat(Inventory.new(root: @root).mirror_errors)
      failures << "relayd: missing X-Forwarded-Proto" unless source.include?("X-Forwarded-Proto")
      timeout = source[/^\s*timeout\s+(\d+)/, 1]
      failures << "relayd: timeout should allow slow document boot (>= 15000)" if timeout && timeout.to_i < 15_000
    end

    # Port 80 is httpd's: the ACME location, then a 301 to HTTPS for the rest.
    # The part that matters most is the ACME location:
    # acme-client writes HTTP-01 challenges to /var/www/acme, which is "/acme" inside
    # httpd's chroot. Lose the location and renewal fails without a word until every
    # certificate lapses.
    def check_httpd(failures, source = nil)
      source ||= read("OPENBSD/mirror/etc/httpd.conf")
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

    # Every path rc.d/master's post-start block asks the local Falcon for, with the
    # line that asks.
    def warmup_requests(rc_text)
      rc_text.each_line.filter_map do |line|
        path = line[%r{http://127\.0\.0\.1:\$\{?PORT\}?(/[^"'\s]*)}, 1]
        [path, line] if path && line.include?("curl") && !line.lstrip.start_with?("#")
      end
    end

    # Only the unauthenticated loopback health route is a readiness contract.
    # The rehearsal below independently exercises it against the running runtime.
    def master_loopback_health_paths
      source = read("MASTER/lib/master/web.rb")
      return [] unless source
      return [] unless source.include?('when ["GET", "/up"]') &&
                       source.include?('Web.routed_method(request) == "GET" && request.path == "/up"')

      %w[/up]
    end

    # Retain the legacy startup template until the candidate passes migration and
    # rollback acceptance. This checks its token-free health request, not whether
    # the old service can boot the new application.
    def check_master_rc(failures, rc_text = read("OPENBSD/mirror/etc/rc.d/master"), health_paths = master_loopback_health_paths)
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

    private

    def read(path)
      full = File.join(@root, path)
      File.read(full, encoding: "UTF-8") if File.file?(full)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "ingress: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::IngressCheck.new.run
  exit({ passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(result.render("ingress: source checks passed")))
end
