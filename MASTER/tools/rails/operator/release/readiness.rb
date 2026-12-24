# frozen_string_literal: true

module Deploy
  # Public readiness: DNS admission, certificates, relayd and ingress gates.
  class FleetRelease < RailsRelease
    private

    def verify_public_domains!
      domains = StaticDns.zone_declarations(root: @root).map(&:first)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root)
      unsigned.each { |domain| log "dnssec0: #{domain}: unsigned delegation admitted by temporary policy; no DS published" }
      delegation = StaticDns.registry_delegation_errors(root: @root)
      glue = StaticDns.primary_glue_errors(root: @root)
      shared_failure = !glue.empty? || delegation.any? { |finding| finding.start_with?("brgen.no:") }
      delegation += glue
      authority = StaticDns.authority_findings(root: @root, unsigned:)
      public_dns = StaticDns.public_errors(root: @root, unsigned:)
      ingress = StaticDns.address_errors(web_hostnames, root: @root, unsigned:)
      groups = { delegation: delegation, replication: authority.fetch(:replication),
                 dnssec: authority.fetch(:dnssec) + public_dns, ingress: ingress }
      groups.each do |stage, errors|
        log "#{stage}0: #{errors.empty? ? 'PASS' : 'FAIL'} (#{errors.size} findings)"
        errors.each { |finding| log "#{stage}0: #{finding}" }
      end
      findings = groups.values.flatten
      return if findings.empty?
      recommend_initial_ds!(findings)
      ready = shared_failure ? [] : independently_ready_domains(domains, findings)
      secondary_only = secondary_only_domains(groups, domains, unsigned)
      raise PublicDnsPending.new(ready, secondary_only:)
    end

    def recommend_initial_ds!(findings)
      domains = admitted_dns_paths.map { |path| dns_domain(path) }
      domains.select { |domain| findings.any? { |finding| finding.start_with?("#{domain} ") || finding.start_with?("#{domain}:") } }.each do |domain|
        next unless findings.any? { |finding| (finding.start_with?("#{domain} ") || finding.start_with?("#{domain}:")) && finding.include?("DS") }

        begin
          StaticDns.initial_ds_candidates(domain, root: @root).each { |record| log "registrar0: initial DS candidate: #{record}" }
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError, JSON::ParserError, KeyError, OpenSSL::SSL::SSLError => error
          log "registrar0: #{domain}: #{error.message}; no DS change recommended"
        end
      end
    end

    # Only the observed secondary outage with independently established
    # unsigned delegation may use the origin-verified application lane.
    def secondary_only_domains(groups, domains, unsigned)
      return [] unless groups.reject { |name, _| name == :replication }.values.all?(&:empty?)

      failures = groups.fetch(:replication)
      pending = failures.map do |finding|
        finding[/\A([a-z0-9.-]+): authoritative check failed: authoritative ns\.hyp\.net SOA unavailable: SERVFAIL\z/, 1]
      end
      return [] if pending.empty? || pending.any?(&:nil?) || pending.include?("brgen.no")
      return [] unless (pending - domains).empty? && (pending - unsigned).empty?

      pending.uniq.sort
    end

    def admit_secondary_degradation!(error)
      return false unless manual_fleet? && error.secondary_only.any? && error.ready_domains.include?("brgen.no")

      verify_dns_topology!
      verify_primary_topology!
      @degraded_dns_domains = error.secondary_only
      @origin_ip = StaticDns.nameserver(root: @root)
      log "redeploy0: secondary-only outage; verifying origin TLS independently of recursive DNS"
      log "redeploy0: public admission pending: #{@degraded_dns_domains.join(', ')}"
      true
    end

    # All findings are scoped to a domain or a host under it. Unknown/global
    # findings refuse partial work rather than being guessed away.
    def independently_ready_domains(domains, findings)
      blocked = findings.map do |finding|
        host = finding[/\A([a-z0-9.-]+)(?:\s|:)/, 1]
        domains.find { |domain| host && (host == domain || host.end_with?(".#{domain}")) }
      end
      return [] if blocked.any?(&:nil?)

      domains - blocked
    end

    # Read-only admission before builds or final activation. The manual fleet
    # coordinator has already handled first-use stages where possible.
    def fleet_readiness!(inventory)
      preflight_apply_lock! if @name == "readiness"
      paths = admitted_dns_paths
      entries = mirror_entries("OPENBSD/mirror")
      actual = mirror_hashes(entries.keys + paths.map { |path| "#{path}.signed" })
      changed, issues = fleet_readiness_gates(paths, entries, actual)
      refuse_readiness!(issues)

      admit_public_dns_degradation!(issues)
      if @degraded_dns_domains && changed.keys.any? { |path| dns_source?(path) }
        raise Failure, "ordinary DNS source updates require healthy public replicas; already reconciled metadata retained"
      end

      verify_readiness_certificates!(issues)
      refuse_readiness!(issues)
      verify_relayd_readiness!(inventory, entries, actual, changed)
      report_cron(live_crontab) if @name == "readiness"
      assert_revision!
      updates = changed.keys.select { |path| dns_source?(path) }.sort
      log "readiness0: #{@degraded_dns_domains ? 'INCONCLUSIVE; origin release admitted' : 'PASS'}; #{updates.size} existing zone updates; #{changed.size - updates.size} other mirror changes"
      updates
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::OpenSSLError => error
      raise Failure, "release readiness unavailable: #{error.message}"
    end

    # Readiness records a pending public DNS as a blocker alongside other
    # certificate evidence instead of degrading; other scopes admit the
    # in-force secondary-only outage through MASTER's own admission logic.
    def admit_public_dns_degradation!(issues)
      verify_public_domains!
    rescue PublicDnsPending => error
      if @name == "readiness"
        # Independent certificate evidence remains useful during a DNS
        # outage. Readiness never admits a degraded release or writes TLS.
        issues << error.message
      else
        raise unless admit_secondary_degradation!(error)
      end
    end

    def fleet_readiness_gates(paths, entries, actual)
      expected = entries.transform_values { |entry| entry.fetch(:hash) }
      issues = []
      missing = paths.select { |path| actual.fetch(path) == "missing" || actual.fetch("#{path}.signed") == "missing" }
      issues << "missing signed sources: #{missing.map { |path| dns_domain(path) }.join(', ')}; prepared by /redeploy" unless missing.empty?
      issues << "NSD topology differs; retirement requires review during /redeploy" unless actual.fetch(NSD_CONFIG) == expected.fetch(NSD_CONFIG)
      issues << "ACME configuration differs; admitted by /redeploy" unless actual.fetch(ACME_CONFIG) == expected.fetch(ACME_CONFIG)

      changed = entries.select { |path, entry| actual.fetch(path) != entry.fetch(:hash) }
      blocked = changed.reject do |path, entry|
        [NSD_CONFIG, ACME_CONFIG].include?(path) ||
          startup_approved?(path, entry, actual.fetch(path)) ||
          mirror_transition_admitted?(path, entry, actual.fetch(path), readiness: true)
      end
      issues.concat(blocked.map { |path, entry| mirror_blocker(path, entry, actual.fetch(path)) })
      [changed, issues]
    end

    def verify_readiness_certificates!(issues)
      StaticDns.certificates(root: @root).each do |domain, sans|
        begin
          verify_certificate_chain!(domain, [domain, *sans], certificate_chain(domain))
        rescue Failure, OpenSSL::OpenSSLError => error
          issues << error.message
        end
      end
    end

    def verify_relayd_readiness!(inventory, entries, actual, changed)
      relayd = entries.fetch("/etc/relayd.conf")
      begin
        root_script(relayd_certificate_checks(relayd.fetch(:bytes)).join("\n"))
      rescue Failure => error
        raise Failure, "relayd keypairs not ready: #{error.message}"
      end
      return unless changed.key?("/etc/relayd.conf")

      previous = mirror_preimage(relayd.fetch(:source), actual.fetch("/etc/relayd.conf"))
      raise Failure, "relayd preimage changed during readiness" unless previous

      if @name == "cutover"
        @cutover_routes = ingress_probe_routes(relayd.fetch(:bytes), previous:).group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
      else
        verify_ingress_backends!(inventory, relayd.fetch(:bytes), previous:)
      end
    end

    def refuse_readiness!(issues)
      return if issues.empty?

      issues.each { |issue| log "readiness0: BLOCKED #{issue}" }
      reason = manual_fleet? ? "admission incomplete; completed preparation retained; rerun redeploy after resolving the listed gates" :
                                "admission incomplete; no fleet changes; run redeploy to prepare admitted stages"
      raise Failure, reason
    end

    # The current process must already recognize the new Host before we switch
    # relayd. A new app that needs its own ingress to pass health is a separate
    # coordinated cutover, not permission to accept a 403 or a wrong tenant.
    # The installed configuration may still route with "match" rules; a host
    # it already forwards to the same backend is not a new route.
    def ingress_routes(bytes)
      bytes.scan(/^\s*(?:pass|match) request header "Host" value "([a-z0-9.-]+)" forward to <([a-z0-9_-]+)>/).uniq
    end

    def ingress_probe_routes(relayd, previous:)
      routes = ingress_routes(relayd)
      raise Failure, "no explicit ingress routes" if routes.empty?

      # Only newly routed hosts need a local compatibility smoke check. One
      # request per certificate owner/backend bounds production work; external
      # TLS health still checks every configured hostname after activation.
      owners = StaticDns.certificates(root: @root).flat_map do |domain, sans|
        [domain, *sans].map { |host| [host, domain] }
      end.to_h
      (routes - ingress_routes(previous)).group_by do |host, backend|
        [owners.fetch(host) { raise Failure, "unadmitted ingress host #{host}" }, backend]
      end.map do |(domain, _), candidates|
        candidates.min_by { |host, _| [host == domain ? 0 : 1, host] }
      end
    end

    def verify_ingress_backends!(inventory, relayd, previous:)
      apps = inventory.apps.to_h { |app| [app.name, app] }
      routes = ingress_probe_routes(relayd, previous:)
      routes.each do |host, backend|
        app = apps.fetch(backend) { raise Failure, "unknown ingress backend #{backend}" }
        raise Failure, "unsafe ingress probe host" unless host.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/)
        raise Failure, "unsafe ingress backend port" unless app.port.between?(1, 65_535)

        command = "/usr/local/bin/curl -fsS --max-time 5 -o /dev/null -H #{Shellwords.escape("Host: #{host}")} -H 'X-Forwarded-Proto: https' http://127.0.0.1:#{app.port}/"
        _, ok = @runner.call("ssh", *ssh_args, command)
        next if ok

        if manual_fleet?
          @cutover_routes = routes.group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
          log "redeploy0: #{host}: coordinated Rails/relayd cutover required"
          return
        end
        raise Failure, "#{host}: current #{backend} cannot serve this Host; run redeploy manually"
      end
    end

    UNSETTLED = [IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError].freeze
    SETTLE_RETRIES = 12
    SETTLE_GAP = 5

    # A restarted relayd drops connections until its own probes pass. Retry a
    # lost connection, never an answer, within one budget for the whole release.
    def settled
      yield
    rescue *UNSETTLED
      @settle_retries ||= SETTLE_RETRIES
      raise unless @settle_retries.positive?

      @settle_retries -= 1
      @sleep.call(SETTLE_GAP)
      retry
    end

    # Never acknowledge a service change on a local rcctl result alone.
    # TLS verifies the canonical host name and chain in the off-host client.
    def verify_web_services!(services)
      # Check every configured virtual host, not only the four app apexes.
      # An app can be healthy while a city or vertical is missing TLS coverage.
      web_hostnames.each do |host|
        if services.include?("httpd")
          uri = URI("http://#{host}/")
          response = settled { release_http(uri) }
          unless response.code == "301" && response["location"] == "https://#{host}/"
            raise Failure, "httpd external redirect failed for #{host}"
          end
        end
        if services.include?("relayd")
          uri = URI("https://#{host}/up")
          response = settled { release_http(uri) }
          raise Failure, "relayd external TLS health failed for #{host}" unless response.code == "200"
        end
      rescue *UNSETTLED => error
        raise Failure, "web service health failed for #{host}: #{error.class}"
      end
      log "mirror0: #{@origin_ip ? 'direct origin web health verified; public DNS separate' : 'external web health verified'}"
    end

    def web_hostnames
      domains = StaticDns.certificates(root: @root).flat_map { |domain, sans| [domain, *sans] }
      raise Failure, "empty web host inventory" if domains.empty?

      domains.uniq.sort
    end
  end
end
