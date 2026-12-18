# frozen_string_literal: true

module Deploy
  # Authoritative DNS: zone sources, signing, SOA contacts and secondary transfer.
  #
  # The other half of "dns" is tools/openbsd/static_dns.rb (StaticDns), which validates
  # the native sources and changes nothing. This file writes zones and cuts them
  # over during a release; the two are not each other's helpers.
  class FleetRelease < RailsRelease
    private

    # Resume from authenticated host state, never from a presumed successful
    # prior command. Reuse the same pinned revision and existing host locks.
    # Scheduled ticks remain noninteractive and cannot admit a new topology.
    def prepare_fleet_domains!
      state = dns_source_state

      # Reconcile only the observed primary-directory ownership drift before
      # asking for DNS approvals. The shared apply lock protects this change.
      reconcile_dns_directory! if state[:missing]

      # Inspect the actual known topology before any first-use mutation.
      new_domains = nil
      new_domains = review_topology_change!(state[:nsd_installed]) if state[:topology_changed]
      stage_fleet_domains!(state, new_domains)

      # The registrar is outside the host transaction. Show only DS values
      # independently confirmed by both authorities, never publish them here.
      begin
        verify_public_domains!
      rescue PublicDnsPending => error
        unless admit_secondary_degradation!(error)
          prepare_ready_certificates!(error.ready_domains)
          raise error
        end
        prepare_http_challenge_config!
        prepare_ready_certificates!(error.ready_domains | error.secondary_only)
        assert_revision!
        return
      end
      prepare_http_challenge_config!
      # Always reconcile certificate material on manual redeploy. A prior
      # run may have issued the last certificate but stopped before its links.
      # The issuer requests only missing chains and never restarts relayd.
      log "redeploy0: reconciling certificate material"
      issue_certificates!
      assert_revision!
    end

    def dns_source_state
      paths = admitted_dns_paths
      signed = paths.map { |path| "#{path}.signed" }
      expected = [ACME_CONFIG, NSD_CONFIG].to_h do |path|
        [path, Digest::SHA256.hexdigest(pinned_mirror_bytes(path))]
      end
      actual = mirror_hashes(paths + signed + expected.keys)
      {
        missing: (paths + signed).any? { |path| actual.fetch(path) == "missing" },
        topology_changed: actual.fetch(NSD_CONFIG) != expected.fetch(NSD_CONFIG),
        acme_changed: actual.fetch(ACME_CONFIG) != expected.fetch(ACME_CONFIG),
        nsd_installed: actual.fetch(NSD_CONFIG)
      }
    end

    def review_topology_change!(installed)
      previous = mirror_preimage("OPENBSD/mirror#{NSD_CONFIG}", installed)
      raise Failure, "unknown NSD preimage: #{installed}; operator review required" unless previous

      previous_names = topology_names(previous)
      desired_names = topology_names(pinned_mirror_bytes(NSD_CONFIG))
      retired = previous_names - desired_names
      confirm_retirement!(retired) unless retired.empty?
      desired_names - previous_names
    end

    def stage_fleet_domains!(state, new_domains)
      if state[:missing]
        log "redeploy0: preparing missing signed DNS sources"
        prepare_dns_sources!
        assert_revision!
      end
      if state[:acme_changed]
        log "redeploy0: admitting ACME configuration"
        with_release_scope("acme") { release_mirror! }
        assert_revision!
      end
      if state[:topology_changed]
        log "redeploy0: activating admitted DNS topology"
        with_release_scope("dns-topology") { release_mirror!(confirm_unsigned: method(:confirm_unsigned_delegation!)) }
        assert_revision!
        wait_for_secondary!((new_domains + Array(@unsigned_preserved_domains)).uniq)
      end

      # A previous activation may have succeeded before a secondary transfer.
      # Reconcile replication even when the tracked topology already matches.
      repair_soa_contacts!
      retry_secondary_transfers! unless state[:topology_changed]
    end

    # Reconcile exact source metadata and known historical zone transitions.
    # An ordinary transition still needs its own fully healthy DNS baseline;
    # unrelated secondary failures must not prevent that independent work.
    def repair_soa_contacts!
      paths = admitted_dns_paths
      return if paths.empty?

      reconcile_dns_file_ownership!(paths)
      actual = mirror_hashes(paths)
      paths.each do |path|
        desired = pinned_mirror_bytes(path)
        next if actual.fetch(path) == Digest::SHA256.hexdigest(desired)

        previous = soa_contact_preimage(path, actual.fetch(path), desired, report: true)
        unless previous
          reconcile_known_zone_update!(path, actual.fetch(path), desired)
          next
        end

        log "dns0: reconciling source metadata for #{dns_domain(path)}"
        @soa_contact_repair = path
        @soa_contact_reviewed_bytes = previous.freeze
        with_release_scope("dns") { release_mirror!(dns_path: path) }
      ensure
        @soa_contact_repair = nil
        @soa_contact_reviewed_bytes = nil
      end
    end

    def reconcile_known_zone_update!(path, installed, desired)
      hash = Digest::SHA256.hexdigest(desired)
      unless known_mirror_preimage?("OPENBSD/mirror#{path}", installed, desired: hash)
        log "dns0: #{dns_domain(path)}: unknown record drift; installed=#{installed}; desired=#{hash}"
        return
      end

      log "dns0: #{dns_domain(path)}: checking ordinary zone update against its own public baseline"
      with_release_scope("dns") { release_mirror!(dns_path: path) }
    rescue DnsBaselinePending => error
      # This exception is raised only before the mirror worker is launched.
      # An ambiguous or failed transaction is never silently deferred.
      raise if @lock_handed_off

      log "dns0: #{dns_domain(path)}: zone update deferred: #{error.message}"
    end

    # Older installations may predate the repository's retained history.
    # Read only the public unsigned source, never private signing material.
    # Accept it solely when the complete bytes transform to the pinned source
    # by a verified metadata edit. The locked transaction rechecks the hash,
    # safe parents and source type before any replacement.
    def soa_contact_preimage(path, hash, desired, report: false)
      return unless dns_source?(path) && admitted_dns_paths.include?(path) && hash.match?(/\A[0-9a-f]{64}\z/)

      previous = mirror_preimage("OPENBSD/mirror#{path}", hash)
      unless previous
        quoted = Shellwords.escape(path)
        previous = root_script(<<~SH)
          for dir in /var /var/nsd /var/nsd/zones /var/nsd/zones/master; do
            test ! -L "$dir" && test -d "$dir" || exit 1
            test "$(stat -f %u "$dir")" = 0 || exit 1
            mode=$(stat -f %Lp "$dir")
            test "$((0$mode & 022))" -eq 0 || exit 1
          done
          test ! -L #{quoted} && test -f #{quoted} || exit 1
          test "$(stat -f %u #{quoted})" = 0
          test "$(stat -f %z #{quoted})" -le 65536
          test "$(sha256 -q #{quoted})" = '#{hash}'
          cat #{quoted}
        SH
      end
      return unless Digest::SHA256.hexdigest(previous) == hash
      unless StaticDns.soa_contact_update?(dns_domain(path), previous, desired)
        report_zone_source_drift!(dns_domain(path), previous, desired) if report
        return
      end

      previous
    end

    # Public zone source only. Do not print comments, private keys, unrelated
    # host files or terminal control bytes. Compare counts as well as lines.
    def report_zone_source_drift!(domain, previous, desired)
      before = StaticDns.literal_zone_body(previous)
      after = StaticDns.literal_zone_body(desired)
      unless before && after
        log "dns0: #{domain}: literal record comparison unavailable; preserve installed source"
        return
      end

      old_lines = before.lines.map(&:chomp).tally
      new_lines = after.lines.map(&:chomp).tally
      differences = false
      (old_lines.keys | new_lines.keys).each do |line|
        delta = new_lines.fetch(line, 0) - old_lines.fetch(line, 0)
        next if delta.zero?

        differences = true
        log "dns0: #{domain}: #{delta.positive? ? 'add' : 'remove'} #{delta.abs} #{line.dump}"
      end
      log "dns0: #{domain}: record order or source metadata requires review" unless differences
    end

    # Only notify existing, verified primary zones with an incomplete
    # secondary. Never re-sign, bump serials, reload NSD or touch the registrar.
    def retry_secondary_transfers!
      pending = admitted_dns_paths.filter_map do |path|
        domain = dns_domain(path)
        begin
          StaticDns.ds_records(root: @root, domains: [domain])
          nil
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
          log "dns0: #{domain}: replication pending: #{error.message}"
          domain
        end
      end
      return if pending.empty?

      before = nil
      locked do
        assert_revision!
        verify_dns_topology!
        # Confirm the active primary still matches the local signed sources.
        verify_primary_topology!
        before = secondary_transfer_counters
        notify_secondary!(pending)
      end
      # Existing topology is already active. Observe once after NOTIFY;
      # the independent public audit decides admission, not a polling loop.
      wait_for_secondary!(pending, wait: false)
      report_secondary_transfer_delta(before)
    end

    def notify_secondary!(pending)
      pending.each do |domain|
        begin
          output = root_script("nsd-control notify #{Shellwords.escape(domain)}")
          log "dns0: #{domain}: secondary notified: #{output.strip}"
          report_secondary_status!(domain)
        rescue TransportUnconfirmed
          raise
        rescue Failure => error
          log "dns0: #{domain}: notification failed: #{error.message}"
        end
      end
    end

    # Read only aggregate counters. Neither a served AXFR nor an increased
    # refusal count identifies the provider, zone or completed transfer.
    # Some NSD builds omit statistics; absence must not block redeploy.
    TRANSFER_COUNTERS = %w[num.type.AXFR num.type.IXFR num.raxfr num.rixfr num.rcode.REFUSED num.txerr].freeze

    def secondary_transfer_counters
      counters = observe_remote { root_script("nsd-control stats_noreset") }.each_line.filter_map do |line|
        name, value = line.strip.split("=", 2)
        [name, Integer(value)] if TRANSFER_COUNTERS.include?(name) && value&.match?(/\A\d+\z/)
      end.to_h
      log "nsd0: transfer counters unavailable in this NSD build" if counters.empty?
      counters
    rescue Failure => error
      log "nsd0: transfer counters unavailable: #{error.message}"
      {}
    end

    def report_secondary_transfer_delta(before)
      return if before.nil? || before.empty?

      after = secondary_transfer_counters
      common = before.keys & after.keys
      return if common.empty?
      if common.any? { |name| after.fetch(name) < before.fetch(name) }
        log "nsd0: transfer counters reset or daemon restarted; delta unavailable"
        return
      end

      common.sort.each { |name| log "nsd0: #{name} delta=#{after.fetch(name) - before.fetch(name)}" }
      log "nsd0: aggregate transfer counters only; provider identity and zone receipt unproved"
    end

    # Native status is observational, not proof of a successful transfer.
    # Do not reset NSD counters or read unbounded production logs.
    def report_secondary_status!(domain)
      output = observe_remote { root_script("nsd-control zonestatus #{Shellwords.escape(domain)}") }
      output.each_line { |line| log "nsd0: #{domain}: #{line.strip}" unless line.strip.empty? }
    rescue Failure => error
      log "nsd0: #{domain}: status unavailable: #{error.message}"
    end

    # NSD logs through syslog by default. Collect only a bounded recent
    # excerpt scoped to the pending public zones and transfer errors.
    # No capture, counter reset, daemon restart or ACL modification.
    def report_secondary_transfer_evidence!(domains)
      return if domains.empty?
      raise Failure, "unknown secondary diagnostic domain" unless (domains - admitted_dns_paths.map { |path| dns_domain(path) }).empty?

      names = Shellwords.escape(domains.map { |domain| Regexp.escape(domain) }.join("|"))
      output = root_script(<<~SH)
        for file in /var/log/daemon /var/log/messages; do
          if test -f "$file" && test ! -L "$file"; then
            tail -n 200 "$file"
          fi
        done | grep -E 'nsd([[][0-9]+[]])?:' | grep -Ei #{names} | grep -Ei 'axfr|ixfr|xfr|notify|transfer|refused|denied' | tail -n 30
      SH
      if output.strip.empty?
        log "nsd0: no recent matching transfer diagnostics; provider receipt remains unproved"
      else
        output.each_line { |line| log "nsd0: #{line.strip}" unless line.strip.empty? }
      end
    rescue Failure => error
      log "nsd0: bounded transfer diagnostics unavailable: #{error.message}"
    end

    # Wait for transfers of newly activated and unsigned retained zones,
    # not registrar DS publication or unrelated DNS failures.
    def wait_for_secondary!(domains, wait: true)
      pending = domains.dup
      return if pending.empty?

      attempts = Hash.new(0)
      last_error = {}
      deadline = @clock.call + 120
      loop do
        pending = pending.reject { |domain| secondary_replica_agrees?(domain, attempts:, last_error:) }
        return if pending.empty?
        # The public audit will give the precise remaining evidence and DS
        # instructions for any other ready zones; do not extend this wait.
        if !wait || @clock.call >= deadline
          pending.each do |domain|
            report_secondary_status!(domain)
            log "dns0: #{domain}: secondary still pending after #{attempts[domain]} probes; last error: #{last_error.fetch(domain)}; check Domeneshop Slave-DNS transfer source and status"
          end
          report_secondary_transfer_evidence!(pending)
          return
        end

        @sleep.call(5)
      end
    end

    def secondary_replica_agrees?(domain, attempts:, last_error:)
      attempts[domain] += 1
      StaticDns.ds_records(root: @root, domains: [domain])
      log "dns0: #{domain}: authoritative replicas agree after #{attempts[domain]} probes"
      true
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      if last_error[domain] != error.message
        log "dns0: #{domain}: awaiting secondary: #{error.message}"
        last_error[domain] = error.message
      end
      false
    end

    # The wildcard HTTP-01 endpoint and redirects can be admitted independently
    # of TLS. Use the ordinary mirror transaction and external HTTP checks.
    def prepare_http_challenge_config!
      expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(HTTP_CONFIG))
      return if mirror_hashes([HTTP_CONFIG]) == { HTTP_CONFIG => expected }

      log "redeploy0: admitting HTTP-01 configuration"
      with_release_scope("httpd") { release_mirror! }
      assert_revision!
    end

    def topology_names(bytes)
      raise Failure, "unreviewable NSD topology include" if bytes.match?(/^\s*include\s*:/i)

      blocks = bytes.split(/^zone:\s*$/).drop(1)
      names = blocks.map { |block| block[/^\s*name:\s*"?([a-z0-9.-]+)"?\s*$/, 1] }
      raise Failure, "unreviewable NSD zone names" if names.empty? || names.any?(&:nil?) || names.uniq.size != names.size

      names.sort
    end

    def confirm_retirement!(names)
      raise Failure, "scheduled DNS retirement requires manual redeploy" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      if manual_fleet? && names.sort == APPROVED_RETIREMENT.sort
        log "redeploy0: approved DNS retirement: #{names.join(', ')}"
        return true
      end

      # The follow subprocess has no inherited stdin. Use the controlling
      # terminal, not a model prompt or an ambient approval flag.
      File.open("/dev/tty", "r+") do |tty|
        tty.puts "redeploy0: retiring DNS authority for #{names.join(', ')}"
        tty.print "This can interrupt those domains. Continue? [y/N] "
        tty.flush
        raise Failure, "DNS retirement declined; no topology change" unless tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      raise Failure, "DNS retirement requires operator confirmation; run the same redeploy command in a terminal"
    end

    def admitted_dns_paths
      errors = StaticDns.errors(root: @root)
      raise Failure, "DNS inventory: #{errors.join('; ')}" unless errors.empty?

      StaticDns.zone_declarations(root: @root).map { |domain, _| "/var/nsd/zones/master/#{domain}.zone" }
    end

    def prepare_dns_sources!
      paths = admitted_dns_paths
      locked do
        actual = mirror_hashes(paths + paths.map { |path| "#{path}.signed" })
        todo = first_use_dns_sources!(paths, actual)
        assert_revision!
        sign_first_use_sources!(todo) unless todo.empty?
        verify_topology_sources!
        assert_revision!
      end
    rescue IOError, SystemCallError, SocketError, Timeout::Error => error
      raise Failure, "DNS preparation unavailable: #{error.message}"
    end

    def first_use_dns_sources!(paths, actual)
      todo = []
      paths.each do |path|
        wanted = Digest::SHA256.hexdigest(pinned_mirror_bytes(path))
        source_hash = actual.fetch(path)
        signed_hash = actual.fetch("#{path}.signed")
        if source_hash != "missing"
          raise Failure, "unknown unsigned preimage #{path}" unless source_hash == wanted || known_mirror_preimage?("OPENBSD/mirror#{path}", source_hash)
        end
        if signed_hash != "missing"
          raise Failure, "signed zone without unsigned source: #{path}" if source_hash == "missing"
          next
        end
        raise Failure, "first-use source differs from main: #{path}" unless ["missing", wanted].include?(source_hash)

        # Absence of a local key is not proof that an existing domain may
        # safely be re-keyed. Require explicit negative answers, not timeouts.
        StaticDns.first_use!(dns_domain(path), root: @root,
                             confirm_secondary: manual_fleet? ? method(:confirm_first_transfer!) : nil,
                             confirm_unsigned: manual_fleet? ? method(:confirm_unsigned_delegation!) : nil)
        todo << [path, source_hash]
      end
      todo
    end

    def sign_first_use_sources!(todo)
      admit
      stage = root_script("umask 077; mktemp -d /var/tmp/pub6-mirror.XXXXXXXXXX").strip
      raise Failure, "unsafe DNS staging directory" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      { "nsd.conf" => NSD_CONFIG, "acme.conf" => ACME_CONFIG, "dns-signer" => DNS_SIGNER }.each do |name, path|
        stage_dns_payload!(stage, name, pinned_mirror_bytes(path))
      end
      todo.each_with_index { |(path, _), i| stage_dns_payload!(stage, "#{i}.zone", pinned_mirror_bytes(path)) }
      root_script("nsd-checkconf #{stage}/nsd.conf")
      sign_todo_zones!(todo, stage)
      log "dns0: staged #{todo.size} first-use signed sources; no NSD activation; backup #{stage}"
    end

    def sign_todo_zones!(todo, stage)
      todo.each_with_index do |(path, source_hash), i|
        domain = dns_domain(path)
        bytes = pinned_mirror_bytes(path)
        expected = Digest::SHA256.hexdigest(bytes)
        verify_dns_directory!
        root_script(dns_source_guard(path, source_hash, expected))
        assert_revision!
        # Additive and resumable. Never erase a generated private key or
        # signed file after an ambiguous SSH failure. Retain the lock for
        # operator inspection rather than race an orphaned host process.
        output = run_dns_bootstrap!(dns_bootstrap_script(domain, stage, i, path, source_hash, expected))
        log output.strip
      end
    end

    def dns_source_guard(path, source_hash, expected)
      <<~SH
        test ! -e '#{path}.signed' && test ! -L '#{path}.signed' || { echo "dns0: signed target appeared: #{path}.signed" >&2; exit 1; }
        #{if source_hash == "missing"
            "test ! -e '#{path}' && test ! -L '#{path}' || { echo 'dns0: source target appeared: #{path}' >&2; exit 1; }"
          else
            "test -f '#{path}' && test ! -L '#{path}' && test \"$(sha256 -q '#{path}')\" = '#{expected}' || { echo 'dns0: unsigned source changed: #{path}' >&2; exit 1; }"
          end}
      SH
    end

    def dns_bootstrap_script(domain, stage, i, path, source_hash, expected)
      <<~SH
        PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin
        export PATH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        nsd-checkzone '#{domain}' #{stage}/#{i}.zone
        #{source_hash == "missing" ? "temporary=$(mktemp /var/nsd/zones/master/.pub6-source.XXXXXXXXXX)\ntrap 'rm -f \"$temporary\"' EXIT\ninstall -o root -g _nsd -m 640 #{stage}/#{i}.zone \"$temporary\"\nln \"$temporary\" '#{path}'\nrm \"$temporary\"\ntrap - EXIT" : ":"}
        test "$(sha256 -q '#{path}')" = '#{expected}'
        NSD_CONF=#{stage}/nsd.conf ACME_CONF=#{stage}/acme.conf OPENBSD_APPLY_PARENT_PID=$$ OPENBSD_APPLY_OWNER=#{Shellwords.escape(@lock_owner)} ruby #{stage}/dns-signer --bootstrap '#{domain}'
        ldns-verify-zone '#{path}.signed'
      SH
    end

    # A synchronous native command that has definitively exited cannot race
    # a retry. If SSH disappears or no completion marker arrives, retain the
    # lock. Never remove partial key material or presume successful issuance.
    def run_dns_bootstrap!(script)
      run_locked_command!(script, kind: "dns", label: "DNS signing", success: [0])
    end

    # vm23 previously assigned the primary directory to _nsd:_nsd (97:97,
    # 0750). Root ownership prevents the service from replacing zone files;
    # preserving group and mode retains NSD's read/traverse access.
    # Only the admitted public zone sources and their signed counterparts
    # may undergo the observed _nsd:_nsd 0640 -> root:_nsd 0640 transition.
    # No recursive chown, no private keys, no changed bytes or wider access.
    def reconcile_dns_file_ownership!(paths)
      raise Failure, "DNS file ownership repair requires manual fleet" unless manual_fleet?
      unless paths.all? { |path| dns_source?(path) } && (paths - admitted_dns_paths).empty?
        raise Failure, "unadmitted DNS file ownership scope"
      end

      locked do
        assert_revision!
        verify_dns_directory!(repair: true)
        output = root_script(dns_file_ownership_script(paths))
        log output.strip unless output.strip.empty?
      end
    end

    def dns_file_ownership_script(paths)
      raise Failure, "DNS file ownership repair requires the manual fleet lock" unless manual_fleet? && @lock_owner
      files = paths.flat_map { |path| [path, "#{path}.signed"] }.map { |path| Shellwords.escape(path) }.join(" ")
      owner = Shellwords.escape(@lock_owner)
      <<~SH
        test "$(cat #{LOCK}/owner)" = #{owner}
        #{dns_ownership_check_loop(files).strip}
        #{dns_ownership_repair_loop(files, owner).strip}
      SH
    end

    def dns_ownership_check_loop(files)
      <<~SH
        for file in #{files}; do
          if test -L "$file" || ! test -f "$file" || test "$(stat -f %l "$file")" != 1; then
            echo "dns0: unsafe zone file: $file (missing, symlink, nonregular or hard-linked)" >&2
            exit 1
          fi
          uid=$(stat -f %u "$file")
          gid=$(stat -f %g "$file")
          mode=$(stat -f %Lp "$file")
          if test "$uid" = 0 && test "$((0$mode & 022))" -eq 0; then
            continue
          fi
          if test "$uid:$gid:$mode" != 97:97:640 || test "$(id -u _nsd)" != 97 || test "$(id -g _nsd)" != 97; then
            echo "dns0: unsafe zone file: $file uid=$uid gid=$gid mode=$mode; ownership repair not admitted" >&2
            exit 1
          fi
        done
      SH
    end

    def dns_ownership_repair_loop(files, owner)
      <<~SH
        for file in #{files}; do
          test ! -L "$file" && test -f "$file" && test "$(stat -f %l "$file")" = 1 || exit 1
          uid=$(stat -f %u "$file")
          mode=$(stat -f %Lp "$file")
          if test "$uid" = 0 && test "$((0$mode & 022))" -eq 0; then
            continue
          fi
          test "$(stat -f '%u:%g:%Lp' "$file")" = 97:97:640
          test "$(cat #{LOCK}/owner)" = #{owner}
          before=$(stat -f '%d:%i' "$file")
          hash=$(sha256 -q "$file")
          chown -h 0 "$file"
          test ! -L "$file" && test -f "$file" || exit 1
          test "$(stat -f '%d:%i' "$file")" = "$before"
          test "$(stat -f '%u:%g:%Lp:%l' "$file")" = 0:97:640:1
          test "$(sha256 -q "$file")" = "$hash"
          echo "dns0: reconciled $file owner 97 -> 0; group 97, mode 640 and bytes retained"
        done
      SH
    end

    def reconcile_dns_directory!
      locked do
        assert_revision!
        verify_dns_directory!(repair: manual_fleet?)
      end
    end

    def verify_dns_directory!(repair: false)
      repair_script = nil
      if repair
        raise Failure, "DNS directory repair requires the manual fleet lock" unless manual_fleet? && @lock_owner

        repair_script = dns_directory_repair_script
      end
      output = root_script(<<~SH)
        for dir in /var /var/nsd /var/nsd/zones /var/nsd/zones/master; do
          if test -L "$dir" || ! test -d "$dir"; then
            echo "dns0: unsafe directory: $dir (missing, symlink or non-directory)" >&2
            exit 1
          fi
          uid=$(stat -f %u "$dir")
          gid=$(stat -f %g "$dir")
          mode=$(stat -f %Lp "$dir")
          #{repair_script}
          if test "$uid" != 0 || test "$((0$mode & 022))" -ne 0; then
            echo "dns0: unsafe directory: $dir uid=$uid gid=$gid mode=$mode; expected root-owned, not group/other writable" >&2
            exit 1
          fi
        done
      SH
      log output.strip unless output.strip.empty?
      log "dns0: primary zone directory ownership and permissions verified"
    end

    def dns_directory_repair_script
      <<~SH
        if test "$dir" = /var/nsd/zones/master && test "$uid:$gid:$mode" = 97:97:750 &&
           test "$(id -u _nsd)" = 97 && test "$(id -g _nsd)" = 97; then
          test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
          before=$(stat -f '%d:%i' "$dir")
          chown -h 0 "$dir"
          test ! -L "$dir" && test -d "$dir" || exit 1
          test "$(stat -f '%d:%i' "$dir")" = "$before"
          test "$(stat -f '%u:%g:%Lp' "$dir")" = 0:97:750
          echo "dns0: reconciled $dir owner 97 -> 0; group 97 and mode 750 retained"
          uid=0
        fi
      SH
    end

    def confirm_unsigned_delegation!(domain)
      return false if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      @unsigned_review ||= {}
      return true if @unsigned_review[domain]
      # The DNS layer checks both resolvers and registry authorities first.
      if domain == "bsdports.net"
        log "dns0: #{domain}: approved unsigned delegation review"
        return @unsigned_review[domain] = true
      end

      File.open("/dev/tty", "r+") do |tty|
        tty.puts "dns0: #{domain}: both resolvers and two .net registry servers return no DS; DNSSEC denial lacks AD"
        tty.puts "Verify at Domeneshop that this domain has no registered DS records. Do not remove any existing DS."
        tty.print "Confirm unsigned delegation? [y/N] "
        tty.flush
        @unsigned_review[domain] = tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      false
    end

    def confirm_first_transfer!(domain, detail)
      return false if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      if manual_fleet? && APPROVED_FIRST_TRANSFER.include?(domain)
        log "dns0: #{domain}: approved first-transfer review (#{detail})"
        return true
      end

      File.open("/dev/tty", "r+") do |tty|
        tty.puts "dns0: #{domain}: secondary has no usable SOA (#{detail}); primary is absent and parent DS admission passed"
        tty.puts "Confirm in Domeneshop that this is a new secondary zone, with no previous DNS data or keys to recover."
        tty.print "Prepare this zone? [y/N] "
        tty.flush
        tty.gets.to_s.strip.downcase == "y"
      end
    rescue SystemCallError, IOError
      false
    end

    def stage_dns_payload!(stage, name, bytes)
      root_script("umask 077; printf '%s' #{Shellwords.escape(bytes)} > #{stage}/#{name}; " \
                  "test \"$(sha256 -q #{stage}/#{name})\" = '#{Digest::SHA256.hexdigest(bytes)}'")
    end

    def verify_topology_sources!
      paths = admitted_dns_paths
      actual = mirror_hashes(paths)
      paths.each do |path|
        hash = actual.fetch(path)
        expected = Digest::SHA256.hexdigest(pinned_mirror_bytes(path))
        unless hash == expected || known_mirror_preimage?("OPENBSD/mirror#{path}", hash)
          raise Failure, "DNS source missing or unknown: #{path}; run redeploy dns-prepare"
        end
        root_script("test -f '#{path}' && test ! -L '#{path}' && test -f '#{path}.signed' && test ! -L '#{path}.signed' && nsd-checkzone '#{dns_domain(path)}' '#{path}.signed' && ldns-verify-zone '#{path}.signed'")
      end
    end

    def prepare_topology_update!(confirm_unsigned: nil)
      # Explicit scope: a changed topology can retire previously served names.
      # Do not run it implicitly in an unattended fleet tick.
      raise Failure, "DNS topology change requires a manual invocation" if ENV["MASTER_DEPLOY_SCHEDULED"] == "1"

      @topology_snapshot = topology_snapshot
      @unsigned_preserved_domains = []
      failures = []
      @topology_snapshot.each do |domain, (serial, keys)|
        preserve = ->(name) { existing_authorities_match?(name, serial, keys) }
        begin
          StaticDns.parent_ds_compatible!(domain, keys, confirm_unsigned:, preserve_existing: preserve)
        rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
          failures << error.message
        end
      end
      raise Failure, "DNS topology baseline unavailable:\n#{failures.map { |failure| "dns0: #{failure}" }.join("\n")}" unless failures.empty?

      log "dns0: explicit topology activation; names absent from main will retire"
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      raise Failure, "DNS topology baseline unavailable: #{error.message}"
    end

    # This is a primary-only transaction. No DS exists at the parent, and
    # the already served primary must match the verified local signed zone.
    # A broken secondary must not prevent reconfiguring and notifying NSD.
    # Both authorities and authenticated parent DS remain mandatory for
    # public admission; this path never creates or replaces signing keys.
    def existing_authorities_match?(domain, serial, keys)
      authority = StaticDns.nameserver(root: @root)
      soa = StaticDns.query_authority(authority, domain, "SOA")
      observed_keys = StaticDns.query_authority(authority, domain, "DNSKEY")
      ns = StaticDns.query_authority(authority, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
      matches = soa.one? && soa.first.split[2] == serial.to_s &&
        StaticDns.canonical_keys(observed_keys) == StaticDns.canonical_keys(keys) &&
        ns == %w[ns.brgen.no ns.hyp.net]
      if matches
        (@unsigned_preserved_domains ||= []) << domain
        log "dns0: #{domain}: existing primary and signed source match; secondary and DS pending public admission"
      else
        log "dns0: #{domain}: existing primary differs from signed source"
      end
      matches
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      log "dns0: #{domain}: existing primary continuity unproved: #{error.message}"
      false
    end

    def signed_zone_snapshot(path)
      domain = dns_domain(path)
      output = root_script("ldns-read-zone -E DNSKEY '#{path}.signed'")
      keys = output.lines.filter_map { |line| line[/\sIN\s+DNSKEY\s+(\d+\s+\d+\s+\d+\s+[A-Za-z0-9+\/=]+)/, 1] }
      raise Failure, "#{domain}: signed DNSKEY set missing" if keys.empty?

      [runtime_soa(path), keys]
    end

    def topology_snapshot
      admitted_dns_paths.to_h { |path| [dns_domain(path), signed_zone_snapshot(path)] }
    end

    def verify_primary_topology!
      snapshot = @topology_snapshot || topology_snapshot
      server = StaticDns.nameserver(root: @root)
      snapshot.each do |domain, (expected, expected_keys)|
        soa = StaticDns.query_authority(server, domain, "SOA")
        keys = StaticDns.query_authority(server, domain, "DNSKEY")
        ns = StaticDns.query_authority(server, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
        raise Failure, "#{domain}: primary SOA or DNSKEY not confirmed" unless soa.one? && soa.first.split[2] == expected.to_s && StaticDns.canonical_keys(keys) == StaticDns.canonical_keys(expected_keys) && ns == %w[ns.brgen.no ns.hyp.net]
      end
      log "dns0: #{snapshot.size} primary zones confirmed; secondary and parent DS remain separate"
    rescue IOError, SystemCallError, SocketError => error
      raise Failure, "DNS topology verification: #{error.message}"
    end

    # Zone-content changes are independent of new delegation and topology.
    # Existing native configuration must already match the pinned inventory.
    def verify_dns_topology!
      errors = StaticDns.errors(root: @root)
      raise Failure, "DNS inventory: #{errors.join('; ')}" unless errors.empty?
      expected = [NSD_CONFIG, ACME_CONFIG].to_h { |path| [path, Digest::SHA256.hexdigest(pinned_mirror_bytes(path))] }
      raise Failure, "DNS topology or ACME configuration requires separate admission" unless mirror_hashes(expected.keys) == expected
    end

    def runtime_soa(path)
      output = root_script("ldns-read-zone -E SOA '#{path}.signed'")
      serial = output.lines.filter_map { |line| line[/\sIN\s+SOA\s+\S+\s+\S+\s+(\d+)\b/, 1] }
      raise Failure, "missing or invalid runtime SOA #{path}" unless serial.one? && Integer(serial.first).between?(0, 0xffffffff)

      Integer(serial.first)
    end

    def prepare_soa_contact_repair!(path)
      domain = dns_domain(path)
      @dns_baseline, @soa_contact_keys = signed_zone_snapshot(path)
      verify_soa_contact_primary!(domain, @dns_baseline, @soa_contact_keys)
      StaticDns.parent_ds_compatible!(domain, @soa_contact_keys, preserve_existing: ->(name) { name == domain })
    rescue IOError, SystemCallError, SocketError, Timeout::Error, ArgumentError => error
      raise Failure, "#{domain}: SOA contact repair baseline unavailable: #{error.message}"
    end

    def verify_soa_contact_primary!(domain, serial, keys, contact: nil)
      server = StaticDns.nameserver(root: @root)
      soa = StaticDns.query_authority(server, domain, "SOA")
      ns = StaticDns.query_authority(server, domain, "NS").map { |name| name.downcase.delete_suffix(".") }.sort
      observed = StaticDns.query_authority(server, domain, "DNSKEY")
      fields = soa.one? ? soa.first.split : []
      unless fields[0]&.downcase == "ns.brgen.no." && fields[2] == serial.to_s &&
             (!contact || fields[1]&.downcase == contact) &&
             ns == %w[ns.brgen.no ns.hyp.net] &&
             StaticDns.canonical_keys(observed) == StaticDns.canonical_keys(keys)
        raise Failure, "#{domain}: primary SOA or DNSKEY continuity unproved"
      end
    end

    def prepare_dns_update!(paths)
      raise Failure, "DNS scope accepts existing unsigned sources only" unless paths.all? { |path| dns_source?(path) }
      # One zone per transaction bounds propagation and rollback work.
      raise Failure, "DNS release needs one changed zone at a time" unless paths.one?

      domain = dns_domain(paths.first)
      unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
      findings = StaticDns.authoritative_errors(root: @root, domains: [domain], unsigned:)
      findings += StaticDns.public_errors(root: @root, domains: [domain], unsigned:)
      raise DnsBaselinePending, "DNS baseline: #{findings.join('; ')}" unless findings.empty?

      @dns_baseline = runtime_soa(paths.first)
      verify_dns_serial!(domain, @dns_baseline)
    rescue IOError, SystemCallError, SocketError => error
      raise Failure, "DNS baseline unavailable: #{error.message}"
    end

    def verify_dns_serial!(domain, expected)
      [StaticDns.nameserver(root: @root), "ns.hyp.net"].each do |server|
        soa = StaticDns.query_authority(server, domain, "SOA")
        raise Failure, "#{domain}: #{server} SOA has not reached #{expected}" unless soa.one? && soa.first.split[2] == expected.to_s
      end
    end

    def verify_dns_update!(path)
      domain = dns_domain(path)
      serial = runtime_soa(path)
      delta = (serial - @dns_baseline) % (1 << 32)
      raise Failure, "#{domain}: runtime SOA did not advance" unless delta.between?(1, (1 << 31) - 1)

      if @soa_contact_repair == path
        verify_soa_contact_update!(domain, serial)
        return
      end

      # Wait off-host for the secondary transfer; the detached worker retains
      # its lock and restores the source if acknowledgement never arrives.
      deadline = @clock.call + 240
      loop do
        begin
          verify_dns_serial!(domain, serial)
          unsigned = StaticDns.deployment_unsigned_domains(root: @root, domains: [domain])
          findings = StaticDns.authoritative_errors(root: @root, domains: [domain], unsigned:)
          findings += StaticDns.public_errors(root: @root, domains: [domain], unsigned:)
          raise Failure, findings.join("; ") unless findings.empty?
          log "dns0: #{domain} SOA #{serial}; both authorities verified; #{unsigned.include?(domain) ? 'unsigned delegation admitted' : 'parent DS verified'}"
          return
        rescue Failure, IOError, SystemCallError, SocketError => error
          raise Failure, "DNS confirmation failed: #{error.message}" if @clock.call >= deadline

          @sleep.call(5)
        end
      end
    end

    def verify_soa_contact_update!(domain, serial)
      # NSD reload acknowledgement means queued, not already served.
      deadline = @clock.call + 30
      begin
        verify_soa_contact_primary!(domain, serial, @soa_contact_keys, contact: "hostmaster.brgen.no.")
      rescue Failure, IOError, SystemCallError, SocketError, Timeout::Error => error
        raise Failure, "#{domain}: SOA contact activation unconfirmed: #{error.message}" if @clock.call >= deadline

        @sleep.call(2)
        retry
      end
      StaticDns.parent_ds_compatible!(domain, @soa_contact_keys, preserve_existing: ->(name) { name == domain })
      log "dns0: #{domain} SOA #{serial}; source metadata reconciled, primary keys retained; public admission pending"
    end

    # Reviewed one-time transitions from the predecessor history, whose
    # blobs are not ancestors of this checkout. Bind both exact byte hashes
    # and the path; never extend this exception to configuration admission.
    MIGRATION_PREIMAGES = {
      # 27a51affdbacb97c91c06534d022eee7072d3d94: remove retired app.
      "OPENBSD/mirror/usr/local/libexec/ci-prepare.ksh" => %w[
        8982eaebba9e2ddb6b67811aa68d9b929ed1dd84282ecd2bb675ca748183de89
        ccc1c00c515775b907691017d6e619008558b5e1f1dc285ff1b796786adc7240
      ].freeze,
      # Reviewed installed diff (2026-12-13): retire mrdamascy, refuse host installs,
      # and bound database tasks by elapsed time as well as CPU.
      "OPENBSD/mirror/usr/local/libexec/rails-task.ksh" => %w[
        0dc0d5511c89505df6160ecc317ae1b618ea58dc1d8fa7cc3409e8f63f1e33a1
        6503dc6af01be43a51b2349123d6e8e8a4556fad9ec5a778dfaef53b8dfa4f11
      ].freeze,
      # f1789f748619892adcf6d1753c572a537656fb15: current off-host release manual.
      "OPENBSD/mirror/usr/local/man/man8/vps-deploy.8" => %w[
        9b26798c6cb27fef6105bda1cc838dd11a3966648ee913eecbb6d7802b0504c0
        12beb9a1c15170396dfcba8567548fe8f23ac55a7875e0ffd73300203e8c756e
      ].freeze
    }.freeze
  end
end
