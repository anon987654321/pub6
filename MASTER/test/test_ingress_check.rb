# frozen_string_literal: true

require "minitest/autorun"
require_relative "../checks/lib/source/ingress"
require_relative "../checks/lib/source/domain_alignment"
require_relative "../../RAILS/brgen/lib/brgen/domain_registry"

class IngressCheckTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  PUBLIC = %w[/up].freeze

  def setup
    @check = Deploy::IngressCheck.new(root: ROOT)
  end

  def rc_findings(body)
    failures = []
    @check.check_master_rc(failures, body, PUBLIC)
    failures
  end

  def httpd_findings(body)
    failures = []
    @check.check_httpd(failures, body)
    failures
  end

  ACME_LOCATION = <<~HTTPD.gsub(/^/, "  ")
    location "/.well-known/acme-challenge/*" {
      root "/acme"
      request strip 2
    }
  HTTPD
  HTTPS_REDIRECT = <<~HTTPD.gsub(/^/, "  ")
    location * {
      block return 301 "https://$HTTP_HOST$REQUEST_URI"
    }
  HTTPD

  def httpd_server(*locations) = "server \"*\" {\n  listen on 0.0.0.0 port 80\n#{locations.join}}\n"

  # The HSTS preload list requires port 80 to redirect (operator, 2026-11-26).
  def test_httpd_acme_then_https_redirect_contract_passes
    assert_empty httpd_findings(httpd_server(ACME_LOCATION, HTTPS_REDIRECT))
  end

  def test_httpd_without_the_redirect_or_with_it_ahead_of_acme_is_rejected
    missing = httpd_findings(httpd_server(ACME_LOCATION)).join("\n")
    assert_includes missing, "only the ACME location, then one catch-all redirect"
    assert_includes missing, "the catch-all must be exactly a 301"

    reversed = httpd_findings(httpd_server(HTTPS_REDIRECT, ACME_LOCATION)).join("\n")
    assert_includes reversed, "only the ACME location, then one catch-all redirect"
  end

  def test_httpd_redirect_and_secondary_site_are_rejected
    source = <<~HTTPD
      server "*" {
        listen on 0.0.0.0 port 80
        location "/.well-known/acme-challenge/*" {
          root "/acme"
          request strip 2
        }
        location * {
          block return 301 "https://$HTTP_HOST$REQUEST_URI"
        }
      }
      server "brgen.no" {
        listen on 127.0.0.1 port 6666
        root "/postpro"
      }
    HTTPD

    findings = httpd_findings(source)
    assert_includes findings.join("\\n"), "must have exactly one server block"
    assert_includes findings.join("\\n"), "non-ACME content is forbidden"
  end

  def test_a_warmup_that_needs_a_token_is_refused
    body = %(curl -fsS "http://127.0.0.1:${PORT}/chat/metrics?token=${TOKEN}"\n)
    named = rc_findings(body).join(" | ")

    assert_includes named, "carries a credential"
    assert_includes named, "uses an authenticated metrics route"
    assert_includes named, "no unauthenticated loopback health request"
  end

  def test_a_start_block_with_nothing_to_warm_is_refused
    assert_includes rc_findings("rcctl restart relayd\n"), "rc.d/master: no warmup request to the local port"
  end

  # The query string is the script's own business.
  def test_any_credential_free_warmup_through_a_public_path_passes
    body = %(curl -fsS "http://127.0.0.1:${PORT}/up"\ncurl -fsS "http://127.0.0.1:${PORT}/chat/message?message=hello"\n)

    assert_empty rc_findings(body)
  end

  # The line rc.d/master carried: a restart printed the operator token into
  # ~/vps-deploy.log. Placeholders only; no real token belongs in a test.
  def test_a_script_that_prints_a_token_value_is_refused
    ruby = %q(puts t ? "web: #{u}/?token=#{t}" : "web: #{u}") + "\n"
    shell = %(print "web: ${url}/?token=${WEB_TOKEN}"\nlogger -t master "open $url?token=$tok"\n)

    assert_equal ["rc.d/master:1"], TokenEcho.echoes(ruby, "rc.d/master")
    assert_equal ["bin/x:1", "bin/x:2"], TokenEcho.echoes(shell, "bin/x")
  end

  def test_a_request_that_sends_a_token_prints_nothing
    body = %(curl -fsS "http://127.0.0.1:${PORT}/chat/metrics?token=${TOKEN}"\n) +
           %q(middleware.call(env.merge("QUERY_STRING" => "token=#{token}"))) + "\n" +
           %(puts "web: token set, /pair issue for a code"\n)

    assert_empty TokenEcho.echoes(body, "bin/smoke")
  end

  def test_no_tracked_script_prints_a_token_value
    failures = []
    TokenEcho.check(failures, ROOT)
    scripts = TokenEcho.candidates(ROOT)

    assert_empty failures
    assert_operator scripts.size, :>, 100, "the scan read almost nothing, so its silence is not a finding"
    assert_includes scripts, "OPENBSD/mirror/etc/rc.d/master"
  end

  # The registry renamed RADIO_SUBDOMAINS to PLAYLIST_SUBDOMAINS on
  # 2026-12-19. This check still read the old name and raised before it
  # measured anything, so domain_align silently stopped being release
  # evidence. Compare against the constants the registry defines.
  def test_subdomain_lists_are_the_current_registry_constants
    parsed = Deploy::DomainAlignmentCheck.new.send(:parse_registry_subdomains)

    assert_equal Brgen::DomainRegistry::PLAYLIST_SUBDOMAINS, parsed.fetch(:playlist)
    assert_equal Brgen::DomainRegistry::TV_SUBDOMAINS, parsed.fetch(:tv)
    assert_equal Brgen::DomainRegistry::DATING_SUBDOMAINS, parsed.fetch(:dating)
    assert_equal Brgen::DomainRegistry::TAKEAWAY_SUBDOMAINS, parsed.fetch(:takeaway)
    assert_equal Brgen::DomainRegistry::MAPS_SUBDOMAINS, parsed.fetch(:maps)
    assert_equal Brgen::DomainRegistry::MESSENGER_SUBDOMAINS, parsed.fetch(:messenger)
  end

  def test_city_audio_hosts_share_dns_certificates_and_routes
    check = Deploy::DomainAlignmentCheck.new
    zones = StaticDns.city_zones
    certs = StaticDns.certificates
    relay = File.read(File.join(ROOT, "OPENBSD/mirror/etc/relayd.conf")).lines.map(&:strip)
    cities = check.send(:parse_registry_entries).keys & zones.keys
    assert_includes cities, "brgen.no"
    assert_includes cities, "oshlo.no"
    cities.each do |domain|
      Brgen::DomainRegistry::PLAYLIST_SUBDOMAINS.each do |label|
        host = "#{label}.#{domain}"
        assert_includes zones.fetch(domain), label, domain
        assert_includes certs.fetch(domain), host
        [host, "#{host}:443"].each do |name|
          assert_equal 1, relay.count(%(pass request header "Host" value "#{name}" forward to <brgen>)), name
        end
      end
    end
  end

  def test_certificate_inventory_distinguishes_unowned_missing_and_unverified
    result = Deploy::CheckResult.new
    check = Deploy::DomainAlignmentCheck.new
    check.send(:check_certificate_ownership, result, %w[owned.example pending.example],
               %w[unowned.example], { "owned.example" => ["@"] })
    assert_includes result.failures, "ACME: unowned.example absent from owned domain inventory"
    assert_includes result.failures, "ACME: owned owned.example has DNS source but no certificate declaration"
    assert_includes result.unchecked, "ACME: owned pending.example has no verified zone or certificate declaration"
    assert result.incomplete?
  end

  def test_live_certificate_routes_deny_fallback_and_require_each_host
    result = Deploy::CheckResult.new
    check = Deploy::DomainAlignmentCheck.new
    text = <<~RELAYD
      block request
      pass request header "Host" value "brgen.no" forward to <brgen>
      pass request header "Host" value "brgen.no:443" forward to <brgen>
      pass request header "Host" value "ai.brgen.no" forward to <master>
      pass request header "Host" value "ai.brgen.no:443" forward to <master>
    RELAYD
    certificates = { "brgen.no" => ["ai.brgen.no"] }
    check.send(:check_live_certificate_routes, result, ["brgen.no"], certificates, text)
    assert_empty result.failures
    check.send(:check_live_certificate_routes, result, ["brgen.no"], certificates,
               text.sub('forward to <master>', 'forward to <brgen>') + "pass\n")
    assert_includes result.failures, "relayd: unmatched requests must be blocked"
    assert_includes result.failures, "relayd: ai.brgen.no must route only to master"
  end

  def test_amber_domain_routes_only_to_amber
    check = Deploy::DomainAlignmentCheck.new
    certificates = { "amber.nu" => ["www.amber.nu"] }
    text = <<~RELAYD
      block request
      pass request header "Host" value "amber.nu" forward to <amber>
      pass request header "Host" value "amber.nu:443" forward to <amber>
      pass request header "Host" value "www.amber.nu" forward to <amber>
      pass request header "Host" value "www.amber.nu:443" forward to <amber>
    RELAYD
    result = Deploy::CheckResult.new
    check.send(:check_live_certificate_routes, result, ["amber.nu"], certificates, text)
    assert_empty result.failures
    check.send(:check_live_certificate_routes, result, ["amber.nu"], certificates,
               text.sub('forward to <amber>', 'forward to <brgen>'))
    assert_includes result.failures, "relayd: amber.nu must route only to amber"
  end

  def test_the_legacy_start_block_uses_the_current_runtime_health_route
    failures = []
    @check.check_master_rc(failures)

    assert_empty failures
    assert_equal ["/up"], @check.master_loopback_health_paths
  end
end
