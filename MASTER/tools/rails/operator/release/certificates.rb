# frozen_string_literal: true

module Deploy
  # Certificates: ACME issuance, HTTP-01 probes and relayd keypairs.
  class FleetRelease < RailsRelease
    private

    # First issuance is an explicit admission, not a scheduled renewal.
    # Existing certificates and keys remain untouched; native acme-client owns
    # their renewal. No relayd restart occurs until the guarded mirror release.
    # While some domains are degraded, prepare only independently admitted
    # chains. Do not alter a live HTTP configuration or activate relayd.
    def prepare_ready_certificates!(domains)
      return if domains.empty?
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      unless mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }
        log "tls0: deferred partial certificate preparation; HTTP-01 configuration differs"
        return
      end

      log "tls0: preparing admitted domains despite pending fleet DNS: #{domains.join(', ')}"
      issue_certificates!(domains:)
    rescue RevisionAdvanced
      raise
    rescue Failure => error
      log "tls0: partial certificate preparation incomplete: #{error.message}"
      raise if @lock_handed_off
    end

    def issue_certificates!(domains: nil)
      raise Failure, "certificate admission requires a manual invocation" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      locked { admit_and_issue_certificates!(domains) }
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::OpenSSLError => error
      raise Failure, "certificate admission: #{error.message}"
    end

    def admit_and_issue_certificates!(domains)
      verify_dns_topology!
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      raise Failure, "HTTP-01 configuration differs from main" unless mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }

      root_script("/usr/sbin/rcctl check httpd")
      all_handles = StaticDns.certificates(root: @root)
      handles = domains ? all_handles.slice(*domains) : all_handles
      raise Failure, "unknown certificate preparation domain" if domains && handles.keys.sort != domains.uniq.sort

      acme_handles(pinned_mirror_bytes(ACME_CONFIG))
      missing = handles.select { |domain, _| certificate_chain(domain).empty? }
      expansions = handles.select do |domain, names|
        !missing.key?(domain) && trym_certificate_expansion?(domain, names, certificate_chain(domain))
      end
      blocked = certificate_preflight_failures(missing.merge(expansions))
      admitted = handles.reject { |domain, _| blocked.key?(domain) }
      pending = missing.slice(*admitted.keys)
      renewals = expansions.keys & admitted.keys
      admit unless pending.empty? && renewals.empty?
      completed, failures = issue_admitted_certificates!(admitted, pending, renewals:)
      failures = blocked.values.flatten + failures
      assert_revision!
      ensure_relayd_keypair_links!(all_handles, owners: completed)
      assert_revision!
      log "tls0: #{completed.size}/#{handles.size} certificate chains verified; no relayd activation"
      unless failures.empty?
        raise Failure, "certificate admission incomplete; successful chains retained:\n#{failures.join("\n")}"
      end
    end

    # Only this reviewed SAN addition may renew an existing certificate here.
    def trym_certificate_expansion?(domain, names, pem)
      return false unless domain == "amber.nu" && names.sort == %w[trym.amber.nu www.amber.nu]

      leaf = OpenSSL::X509::Certificate.new(pem)
      return false if OpenSSL::SSL.verify_certificate_identity(leaf, "trym.amber.nu")

      verify_certificate_chain!(domain, %w[amber.nu www.amber.nu], pem)
      true
    rescue Failure, OpenSSL::OpenSSLError
      false
    end

    def certificate_preflight_failures(missing)
      return {} if missing.empty?

      shared = StaticDns.primary_glue_errors(root: @root)
      shared += StaticDns.registry_delegation_errors(root: @root, domains: ["brgen.no"])
      raise Failure, "shared DNS admission: #{shared.join('; ')}" unless shared.empty?

      blocked = missing.each_with_object({}) do |(domain, names), failures|
        findings = certificate_dns_findings(domain, names)
        failures[domain] = findings unless findings.empty?
      end
      eligible = missing.reject { |domain, _| blocked.key?(domain) }
      unless eligible.empty?
        assert_revision!
        http = probe_http_challenge!(eligible.flat_map { |domain, names| [domain, *names] })
        eligible.each do |domain, names|
          findings = http.values_at(domain, *names).compact
          blocked[domain] = findings unless findings.empty?
        end
      end
      blocked.each_value { |findings| findings.each { |finding| log "tls0: #{finding}" } }
      blocked
    end

    def certificate_dns_findings(domain, names)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
      authority = StaticDns.authority_findings(root: @root, domains: [domain], unsigned:)
      groups = {
        delegation: StaticDns.registry_delegation_errors(root: @root, domains: [domain]),
        replication: authority.fetch(:replication),
        dnssec: authority.fetch(:dnssec) + StaticDns.public_errors(root: @root, domains: [domain], unsigned:),
        ingress: StaticDns.address_errors([domain, *names], root: @root, unsigned:)
      }
      # A CA may validate HTTP-01 despite a failed secondary. Permit a request
      # only under the already admitted, freshly rechecked secondary-only
      # outage; never waive CA validation or full public DNS acceptance.
      if manual_fleet? && @degraded_dns_domains&.include?(domain) &&
         secondary_only_domains(groups, [domain], unsigned) == [domain]
        verify_primary_topology!
        log "tls0: #{domain}: secondary pending; HTTP-01 and CA validation still required"
        return []
      end

      groups.values.flatten
    end

    def issue_admitted_certificates!(handles, missing, renewals: [])
      completed = []
      failures = []
      handles.each do |domain, names|
        assert_revision!
        begin
          issue_certificate!(domain) if missing.key?(domain)
          if renewals.include?(domain)
            log "tls0: #{domain}: renewing for admitted TRYM SAN"
            log run_acme_issuance!(domain, force: true)
          end
          verify_certificate_chain!(domain, [domain, *names], certificate_chain(domain))
          ensure_certificate_link!(domain, domain)
          completed << domain
        rescue Failure, OpenSSL::OpenSSLError => error
          # Only definitive failures allow another independent issuance.
          # A lost remote process retains the lock and stops the batch.
          raise if @lock_handed_off

          failures << "#{domain}: #{error.message}"
          log "tls0: #{failures.last}"
        end
      end
      [completed, failures]
    end

    def issue_certificate!(domain)
      root_script(<<~SH)
        test ! -e '/etc/ssl/#{domain}.fullchain.pem'
        test ! -L '/etc/ssl/#{domain}.fullchain.pem'
        test ! -e '/etc/ssl/#{domain}.crt'
        test ! -L '/etc/ssl/#{domain}.crt'
        key='/etc/ssl/private/#{domain}.key'
        test ! -L "$key"
        if test -e "$key"; then
          test -f "$key"
          test "$(stat -f %u "$key")" = 0
          mode=$(stat -f %Lp "$key")
          test "$((0$mode & 077))" -eq 0
        fi
        /usr/sbin/acme-client -n -f #{ACME_CONFIG} '#{domain}' >/dev/null
      SH
      log run_acme_issuance!(domain)
    end

    # Additional SNI handles may refer to an admitted SAN, never a new
    # independent ACME order. Existing links must prove the same keypair.
    def ensure_relayd_keypair_links!(handles, owners: handles.keys)
      relayd_keypair_names(pinned_mirror_bytes("/etc/relayd.conf")).each do |name|
        next if handles.key?(name)

        candidates = handles.select { |_, names| names.include?(name) }.keys
        raise Failure, "ambiguous certificate owner for #{name}" unless candidates.one?
        next unless owners.include?(candidates.first)

        ensure_certificate_link!(name, candidates.first)
      end
    end

    def certificate_chain(domain)
      root_script("path='/etc/ssl/#{domain}.fullchain.pem'; if test -L \"$path\"; then exit 1; elif test -f \"$path\"; then cat \"$path\"; elif test ! -e \"$path\"; then :; else exit 1; fi")
    end

    def verify_certificate_chain!(domain, names, pem, store: nil, now: Time.now)
      certificates = pem.scan(/-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----/).map { |text| OpenSSL::X509::Certificate.new(text) }
      leaf = certificates.shift
      raise Failure, "#{domain}: certificate chain missing or incomplete" unless leaf && certificates.any?
      raise Failure, "#{domain}: certificate outside validity window" unless leaf.not_before <= now && leaf.not_after > now + 86_400
      raise Failure, "#{domain}: existing certificate lacks required SANs; authorize renewal separately" unless names.all? { |name| OpenSSL::SSL.verify_certificate_identity(leaf, name) }
      unless store
        store = OpenSSL::X509::Store.new
        store.set_default_paths
      end
      raise Failure, "#{domain}: certificate trust chain invalid: #{store.error_string}" unless store.verify(leaf, certificates)

      true
    end

    def ensure_certificate_link!(name, owner)
      full = "/etc/ssl/#{owner}.fullchain.pem"
      certificate = "/etc/ssl/#{name}.crt"
      source_key = "/etc/ssl/private/#{owner}.key"
      key = "/etc/ssl/private/#{name}.key"
      # Native ACME atomically replaces the full-chain path on renewal.
      # A symlink follows it; a copied certificate would silently go stale.
      root_script(<<~SH)
        test -f '#{full}'
        test ! -L '#{full}'
        test -f '#{source_key}'
        test ! -L '#{source_key}'
        test "$(stat -f %u '#{source_key}')" = 0
        mode=$(stat -f %Lp '#{source_key}')
        test "$((0$mode & 077))" -eq 0
        cert_public=$(/usr/bin/openssl x509 -in '#{full}' -noout -pubkey)
        key_public=$(/usr/bin/openssl pkey -in '#{source_key}' -pubout)
        test -n "$cert_public"
        test "$cert_public" = "$key_public"
        #{certificate_link_guard(full, certificate)}
        #{name != owner ? certificate_key_guard(key, source_key) : ":"}
      SH
    end

    def certificate_link_guard(full, certificate)
      <<~SH
        if test -L '#{certificate}'; then
          link=$(readlink '#{certificate}')
          if test "$link" != '#{full}' && test "$link" != '#{File.basename(full)}'; then exit 1; fi
        elif test -e '#{certificate}'; then
          echo 'existing certificate is not a renewal-safe link: #{certificate}' >&2; exit 1
        else
          ln -s '#{full}' '#{certificate}'
        fi
      SH
    end

    def certificate_key_guard(key, source_key)
      <<~KEY
        if test -L '#{key}'; then
          link=$(readlink '#{key}')
          if test "$link" != '#{source_key}' && test "$link" != '#{File.basename(source_key)}'; then exit 1; fi
        elif test -e '#{key}'; then
          echo 'existing alias key is not owned by the ACME handle: #{key}' >&2; exit 1
        else
          ln -s '#{source_key}' '#{key}'
        fi
      KEY
    end

    def probe_http_challenge!(hosts)
      token = "pub6-#{SecureRandom.hex(24)}"
      path = "/var/www/acme/#{token}"
      body = SecureRandom.hex(32)
      root_script("test -d /var/www/acme; test ! -L /var/www/acme; umask 022; set -C; printf '%s' '#{body}' > '#{path}'")
      begin
        hosts.uniq.sort.each_with_object({}) do |host, failures|
          http = Net::HTTP.new(host, 80, nil)
          http.open_timeout = 4
          http.read_timeout = 4
          http.max_retries = 0
          response = http.get("/.well-known/acme-challenge/#{token}")
          unless response.code == "200" && response.body == body
            failures[host] = "#{host}: HTTP-01 probe failed"
          end
        rescue IOError, SystemCallError, SocketError, Timeout::Error, Net::HTTPBadResponse, Net::ProtocolError => error
          failures[host] = "#{host}: HTTP-01 probe unavailable (#{error.class})"
        end
      ensure
        root_script("test -f '#{path}' && test ! -L '#{path}' && test \"$(sha256 -q '#{path}')\" = '#{Digest::SHA256.hexdigest(body)}' && rm '#{path}'")
      end
    end

    def run_acme_issuance!(domain, force: false)
      marker = "pub6-acme-exit-#{SecureRandom.hex(16)}"
      stage = "/var/tmp/pub6-acme.#{marker.split('-').last}"
      owner = Shellwords.escape(@lock_owner)
      output = force ? launch_acme_worker!(domain, stage:, marker:, owner:, force: true) : launch_acme_worker!(domain, stage:, marker:, owner:)
      status = acme_exit_status(output, marker)
      unless status
        # A fresh connection may prove the original command finished. It
        # never repeats issuance, clears a foreign lock or guesses from age.
        status = probe_acme_receipt!(domain, stage:, owner:, marker:)
      end
      unless status
        publish_acme_terminal!(stage:, owner:)
        raise Failure, "ACME issuance completion unproved; apply lock retained; receipt #{stage}"
      end

      @lock_handed_off = false
      detail = output.lines.reject { |line| line.strip == "#{marker} #{status}" }.join.strip
      raise Failure, "ACME issuance failed (exit #{status}):\n#{detail}\nreceipt: #{stage}" unless [0, 2].include?(status)

      detail
    end

    # A synchronous native command that has definitively exited cannot race
    # a retry. If SSH disappears or no completion marker arrives, retain the
    # lock. Never remove partial key material or presume successful issuance.
    def launch_acme_worker!(domain, stage:, marker:, owner:, force: false)
      script = <<~SH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        # HTTP-01 tokens must be readable by httpd; the enclosing receipt stays private.
        umask 022
        exec /usr/sbin/acme-client -v #{force ? "-F " : ""}-f #{ACME_CONFIG} #{Shellwords.escape(domain)}
      SH
      log "tls0: #{domain}: issuance receipt #{stage}"
      @lock_handed_off = true
      worker = acme_worker_script(script:, stage:, marker:, owner:)
      begin
        root_script(<<~SH)
          umask 077
          test "$(cat #{LOCK}/owner)" = #{owner}
          mkdir -m 700 #{stage}
          printf '%s\\n' #{owner} > #{stage}/owner
          # The lease stays occupied if this SSH session disappears.
          nohup /bin/sh -ec #{Shellwords.escape(worker)} </dev/null > #{stage}/worker.log 2>&1 &
          wait "$!"
          cat #{stage}/output
          cat #{stage}/status
        SH
      rescue Failure => error
        log "tls0: #{domain}: #{error.message}; checking durable receipt"
        ""
      end
    end

    def acme_worker_script(script:, stage:, marker:, owner:)
      <<~SH
        umask 077
        test "$(cat #{LOCK}/owner)" = #{owner}
        rc=0
        /bin/sh -ec #{Shellwords.escape(script)} > #{stage}/output 2>&1 || rc=$?
        printf '\\n#{marker} %s\\n' "$rc" > #{stage}/status.new
        mv #{stage}/status.new #{stage}/status
      SH
    end

    def probe_acme_receipt!(domain, stage:, owner:, marker:)
      begin
        receipt = root_script(<<~SH)
          test "$(cat #{LOCK}/owner)" = #{owner}
          test -d #{stage} && test ! -L #{stage}
          test "$(stat -f %u #{stage})" = 0
          test "$(stat -f %Lp #{stage})" = 700
          test "$(cat #{stage}/owner)" = #{owner}
          # The detached worker may still be completing its native order.
          for attempt in 1 2 3 4 5 6; do
            test ! -L #{stage}/status
            test ! -f #{stage}/status || break
            sleep 2
          done
          test -f #{stage}/status && test ! -L #{stage}/status
          cat #{stage}/status
        SH
        status = acme_exit_status(receipt, marker)
      rescue Failure => error
        log "tls0: #{domain}: receipt unavailable: #{error.message}"
      end
      status
    end

    # Only this abandoning client may publish the terminal pointer. A
    # worker finishing while the client is still active cannot release
    # a lease that protects subsequent certificate reconciliation.
    def publish_acme_terminal!(stage:, owner:)
      begin
        root_script(<<~SH)
          umask 077
          test "$(cat #{LOCK}/owner)" = #{owner}
          test -d #{stage} && test ! -L #{stage}
          test "$(cat #{stage}/owner)" = #{owner}
          set -C
          printf '%s\\n' #{stage} > #{LOCK}/terminal
        SH
      rescue Failure => error
        log "lock0: ACME abandonment pointer unavailable: #{error.message}"
      end
    end

    # Accept one nonce-bound, nonsignal exit record; trailing SSH diagnostics
    # cannot hide it. A signal or malformed/duplicate record proves nothing.
    def acme_exit_status(output, marker)
      records = output.lines.filter_map { |line| line.strip[/\A#{Regexp.escape(marker)} (\d+)\z/, 1] }
      return unless records.one?

      status = Integer(records.first)
      status if status.between?(0, 127)
    end

    def run_locked_command!(script, kind:, label:, success:)
      marker = "pub6-#{kind}-exit-#{SecureRandom.hex(16)}"
      @lock_handed_off = true
      output = root_script(<<~SH)
        rc=0
        /bin/sh -ec #{Shellwords.escape(script)} || rc=$?
        printf '\\n#{marker} %s\\n' "$rc"
      SH
      lines = output.lines
      status = lines.last.to_s.strip[/\A#{Regexp.escape(marker)} (\d+)\z/, 1]
      raise Failure, "#{label} completion unproved; apply lock retained" unless status && Integer(status).between?(0, 255)

      @lock_handed_off = false
      detail = lines[0...-1].join.strip
      raise Failure, "#{label} failed (exit #{status}):\n#{detail}" unless success.include?(Integer(status))

      detail
    end

    def relayd_keypair_names(bytes)
      names = bytes.scan(/^\s*tls keypair "([a-z0-9][a-z0-9.-]*[a-z0-9])"\s*$/i).flatten.uniq
      count = bytes.lines.count { |line| line.match?(/^\s*tls keypair\b/) }
      raise Failure, "unrecognized relayd keypair declaration" if names.empty? || names.size != count

      names
    end

    def relayd_certificate_checks(bytes)
      relayd_keypair_names(bytes).flat_map do |name|
        ["test -s '/etc/ssl/#{name}.crt'", "test -s '/etc/ssl/private/#{name}.key'",
         "/usr/bin/openssl x509 -in '/etc/ssl/#{name}.crt' -noout -checkend 86400"]
      end
    end
  end
end
