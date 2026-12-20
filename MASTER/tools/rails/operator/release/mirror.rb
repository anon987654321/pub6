# frozen_string_literal: true

module Deploy
  # Mirror transaction: admitted host files, preimages and the apply worker.
  class FleetRelease < RailsRelease
    private

    def release_dns_updates!(paths)
      return if paths.empty?

      original = @name
      begin
        @name = "dns"
        paths.each do |path|
          assert_revision!
          release_mirror!(dns_path: path)
        end
      ensure
        @name = original
      end
    end

    def mirror_blob(oid)
      raise Failure, "unsafe mirror blob" unless oid.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/)

      bytes, ok = @runner.call("git", "--no-replace-objects", "-C", @root, "cat-file", "blob", oid, env: {}, chdir: nil)
      digest = oid.size == 64 ? Digest::SHA256 : Digest::SHA1
      unless ok && digest.hexdigest("blob #{bytes.bytesize}\0".b + bytes.b) == oid
        raise Failure, "mirror blob unavailable or corrupted"
      end

      bytes
    end

    def mirror_hashes(paths)
      paths = paths.uniq
      unless paths.all? { |path| path.match?(%r{\A/(?:etc|usr/local|var/nsd)/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z}) &&
                                  (path.split("/") & %w[. ..]).empty? }
        raise Failure, "unsafe mirror inventory path"
      end

      # One authenticated root read, not separate doas probes whose failure
      # could be mistaken for a missing file. Never return file contents.
      script = paths.map do |path|
        "printf '%s ' '#{path}'; if test -L '#{path}'; then echo symlink; " \
          "elif test -f '#{path}'; then sha256 -q '#{path}'; " \
          "elif test -e '#{path}'; then echo nonregular; else echo missing; fi"
      end.join("\n")
      rows = root_script(script).lines.map { |line| line.strip.split(" ", 2) }
      unless rows.size == paths.size && rows.map(&:first).sort == paths.sort &&
             rows.all? { |_, hash| hash&.match?(/\A(?:[0-9a-f]{64}|missing|symlink|nonregular)\z/) }
        raise Failure, "incomplete or malformed authenticated mirror inventory"
      end

      rows.to_h
    end

    def mirror_blocker(path, entry, actual)
      if %w[missing symlink nonregular].include?(actual)
        reason = actual == "missing" ? "missing installed file" : "unsafe installed file (#{actual})"
      elsif !mirror_apply_path?(path) && !dns_source?(path)
        reason = "separate configuration admission required"
      else
        reason = "unknown installed preimage"
      end
      "#{reason}: #{path}; installed=#{actual}; desired=#{entry.fetch(:hash)}"
    end

    # Narrow first migration exceptions. PF changes comments only; doas
    # removes SKIP_MASTER_SCAN from the inherited environment allowlist.
    # Neither grants new authority. Never admit another change to these
    # files merely because its old bytes occur somewhere in Git history.
    SECURITY_PREIMAGES = {
      "/etc/pf.conf" => %w[
        aca5125be471264ef97eb4f5cc38fe38a23e32064fae2d8c965e6a22a3725ab4
        35772a23d5292be62933e7f7028ba8bb8ae48b57939796707d2af9673abae4bc
      ].freeze,
      "/etc/doas.conf" => %w[
        63023992c4374cd80cb9b044a8ca25f530085271266493d63fcf1cdf54feaada
        5dd6ed938f7df507a9287c07dffb162ac1c7a8dfb20a5b6fbc57eea05f3c7899
      ].freeze,
      "/etc/ssh/sshd_config" => %w[
        a427581cadde3ac2f8a0239b15af2afc97e6b9be434a12c3ea5b7e8b6a06d172
        2431fc9c84a0216c3466a6a7b6fb85cc37e4ca5d6fd82b3cad31d0c15d202328
      ].freeze
    }.freeze

    # Reviewed installed script bytes: daily/weekly at beb242470c82327376a61d822cea1692443953d8;
    # web launchers at a0acadb633c5faca166d7be11feddea1fcf604d5;
    # workers at 96cfcadbdb79180cdd84ab1daced72e2379a0789.
    # No service is enabled, started or restarted by installing these files.
    SCRIPT_PREIMAGES = {
      "/etc/daily.local" => %w[
        f93eff514ebc798d41c580feac18201c7bd89814f74577a897d00200ce157cdf
        b2e34aeb3aa4d83cec6256d768effc8bee6f8e29ced35c9a50d74d951a34859c
      ].freeze,
      "/etc/weekly.local" => %w[
        98959240e564e0380d15d14a25d180f3a5bd29c6d88b0a66c5a848899275dd07
        1e58fc3f2794dc8f70c5e6e280f8f86a004eeffe97aa2805d0fa3becf032eb2b
      ].freeze,
      "/etc/rc.d/amber" => %w[
        ea13db2460b3894f826efd3a3ed62ff194cada359604529a23c7fb0f472e3d3e
        04c1f47f6848b45340b9b4a34e55a6f9b7076b13ec17aa29fd2df86f79e71453
      ].freeze,
      "/etc/rc.d/amber_jobs" => %w[
        8151b2c435078df425ebc8652361800acecfa416a0f32381b8488f0bef2bf330
        2c00a5ddbb890798090bb56af663d4dc80bf764ec564f44a12433ab68d08a9a3
      ].freeze,
      "/etc/rc.d/brgen" => %w[
        de374f108df2dd10f4dc699c473531a2c071b8fe562daa3623cec170ee4d25e6
        cf8e5368f6afcfa73df56abc5e8c9ba034ba9e21dd2bd48f442797fe1080bde1
      ].freeze,
      "/etc/rc.d/brgen_jobs" => %w[
        34923979ba321b72ba316834d0bbdde853dbe65a9a90748f5f74883f5650c375
        a36a5c970c228a50b11f03d8ef7145514aee5bb41d502741c1fc5ae9a19d90dc
      ].freeze,
      "/etc/rc.d/bsdports" => %w[
        0f740c4e5c9384d99581dcccd9b8247183d9b2ebf1e31535b55de0317c87ea44
        f9b963f6db35c96e89fdf8a3875c339ae89135a932470b5138a63ff031d37297
      ].freeze,
      "/etc/rc.d/bsdports_jobs" => %w[
        6380e81144e99f01f3c9ddccc2c2506f95487be6bdad4e4a2da3d495608600c8
        3a136ea8f4942c7c9a72d7661f8e7f7cab1bbc13855246d9959e84c773757838
      ].freeze
    }.freeze

    # The exact previously reviewed launchers may already be installed.
    # Accept that intermediate state only for the reviewed marker migration.
    SCRIPT_INTERMEDIATE_PREIMAGES = {
      "/etc/rc.d/brgen" => "24af7424886c6b9a30c0dcb5998969fc483e50d2989f4c6387d76bf77febaf36",
      "/etc/rc.d/amber" => "842503c2dc381f4175898649fd7f256b256c854567e08194f3bdf491b84bec1f",
      "/etc/rc.d/bsdports" => "34a5d83b4b1e751d91c511f226398e96ac320757d8528d356155049a94bf1376"
    }.freeze

    def mirror_transition_admitted?(path, entry, installed, readiness: false)
      reviewed = SECURITY_PREIMAGES[path] || SCRIPT_PREIMAGES[path]
      if reviewed
        return (installed == reviewed.first || installed == SCRIPT_INTERMEDIATE_PREIMAGES[path]) &&
          reviewed.last == entry.fetch(:hash) &&
          entry.fetch(:source) == "OPENBSD/mirror#{path}" &&
          Digest::SHA256.hexdigest(entry.fetch(:bytes)) == entry.fetch(:hash)
      end

      (mirror_apply_path?(path) || (readiness && dns_source?(path))) &&
        known_mirror_preimage?(entry.fetch(:source), installed, desired: entry.fetch(:hash))
    end

    def mirror_apply_path?(path)
      (@name == "dns" && dns_source?(path)) || (@name == "dns-topology" && path == NSD_CONFIG) || path == ACME_CONFIG || WEB_CONFIG.key?(path) || path.match?(%r{\A/usr/local/(?:bin|libexec|man/man8)/[A-Za-z0-9_.-]+\z})
    end

    def dns_source?(path)
      path.match?(%r{\A/var/nsd/zones/master/[a-z0-9][a-z0-9.-]*[a-z0-9]\.zone\z})
    end

    def dns_domain(path)
      File.basename(path, ".zone")
    end

    def pinned_mirror_bytes(path)
      entry = git("ls-tree", @sha, "--", "OPENBSD/mirror#{path}")
      oid = entry[/\A100(?:644|755) blob ([0-9a-f]{40,64})\t/, 1]
      raise Failure, "missing pinned mirror source #{path}" unless oid

      mirror_blob(oid)
    end

    def known_mirror_preimage?(source, hash, desired: nil)
      return true if desired && MIGRATION_PREIMAGES[source] == [hash, desired]

      !mirror_preimage(source, hash).nil?
    end

    def mirror_preimage(source, hash)
      return unless hash&.match?(/\A[0-9a-f]{64}\z/)

      # Older production installations can predate the last 20 changes.
      # Read the complete committed path history off-host; hash each blob once.
      @mirror_history ||= {}
      candidates = @mirror_history[source] ||= git("log", "--format=%H", @sha, "--", source).lines.filter_map do |revision|
        git("ls-tree", revision.strip, "--", source)[/\A100(?:644|755) blob ([0-9a-f]{40,64})\t/, 1]
      end.uniq
      candidates.each do |oid|
        bytes = mirror_blob(oid)
        return bytes if Digest::SHA256.hexdigest(bytes) == hash
      end
      nil
    end

    def verify_mirror_source!(entry)
      bytes = entry.fetch(:bytes)
      raise Failure, "non-text mirror payload" unless bytes.dup.force_encoding(Encoding::UTF_8).valid_encoding? && !bytes.include?("\0")

      source = entry.fetch(:source)
      return if SECURITY_PREIMAGES.key?(source.delete_prefix("OPENBSD/mirror"))
      return if mirror_config_admission!(source, bytes)
      return if source.end_with?(".8")

      verify_mirror_syntax!(source, bytes)
    end

    def mirror_config_admission!(source, bytes)
      if @name == "dns" && dns_source?(source.delete_prefix("OPENBSD/mirror"))
        raise Failure, "external or generated DNS records: #{source}" if bytes.match?(/^\s*\$(?:INCLUDE|GENERATE)\b/i)
        return true
      end

      if @name == "dns-topology" && source == "OPENBSD/mirror#{NSD_CONFIG}"
        raise Failure, "external NSD configuration include" if bytes.match?(/^\s*include\s*:/i)
        return true
      end

      if source == "OPENBSD/mirror#{ACME_CONFIG}"
        acme_handles(bytes)
        raise Failure, "external configuration include: #{source}" if bytes.match?(/^\s*include\b/i)
        return true
      end
      if WEB_CONFIG.key?(source.delete_prefix("OPENBSD/mirror"))
        raise Failure, "external configuration include: #{source}" if bytes.match?(/^\s*include\b/i)

        # Native parser admission is a lightweight operational check on the
        # staged configuration, not a production test suite or build.
        return true
      end
      false
    end

    def verify_mirror_syntax!(source, bytes)
      interpreter = case bytes.lines.first.to_s
                    when /\A#!.*\bruby\b/ then RbConfig.ruby
                    when %r{\A#!\s*/bin/ksh\b} then "ksh"
                    when %r{\A#!\s*(?:/bin/|/usr/bin/env )sh\b} then "/bin/sh"
                    when /\A#!.*\bzsh\b/ then "zsh"
                    else
                      raise Failure, "no admitted syntax verifier for #{source}" unless source.end_with?(".rb")

                      RbConfig.ruby
                    end
      Dir.mktmpdir("mirror-check-") do |directory|
        path = File.join(directory, File.basename(source))
        File.binwrite(path, bytes)
        sh!("mirror syntax #{source}", interpreter, interpreter == RbConfig.ruby ? "-c" : "-n", path)
      end
    end

    def acme_handles(bytes)
      names = bytes.scan(/^domain[ \t]+"?([a-z0-9][a-z0-9.-]*[a-z0-9])"?[ \t]*\{/).flatten
      count = bytes.lines.count { |line| line.match?(/^domain[ \t]+/) }
      raise Failure, "invalid or duplicate ACME handles" if names.empty? || names.size != count || names.uniq != names
      raise Failure, "ACME handle inventory differs from admitted zones" unless names.sort == StaticDns.zone_declarations(root: @root).map(&:first).sort

      bytes.scan(/^domain\s+"?([a-z0-9][a-z0-9.-]*[a-z0-9])"?\s*\{(.*?)^\}/m).each do |domain, body|
        # challengedir is optional in acme-client.conf(5) and defaults to
        # /var/www/acme; when a block names one it must name that default.
        unless body.scan(/^\s*domain key "([^"]+)"/).flatten == ["/etc/ssl/private/#{domain}.key"] &&
               body.scan(/^\s*domain certificate "([^"]+)"/).flatten == ["/etc/ssl/#{domain}.crt"] &&
               body.scan(/^\s*domain full chain certificate "([^"]+)"/).flatten == ["/etc/ssl/#{domain}.fullchain.pem"] &&
               body.scan(/^\s*challengedir "([^"]+)"/).flatten.all?("/var/www/acme")
          raise Failure, "noncanonical ACME paths for #{domain}"
        end
      end

      names
    end

    def root_script(script)
      remote("doas -n /bin/sh -ec #{Shellwords.escape(script)}")
    end

    MIRROR_CONFIRM_POLLS = 30
    MIRROR_STATUS_POLLS = 45
    MIRROR_POLL_GAP = 5

    def apply_mirror_files!(changed, actual, expected, cutover: [], master_cutover: nil, boot_enabled: nil)
      verify_mirror_transaction_scope!(changed, master_cutover, boot_enabled)
      # Stage root-owned bytes, not a user-writable archive in /tmp.
      stage = root_script("umask 077; mktemp -d /var/tmp/pub6-mirror.XXXXXXXXXX").strip
      raise Failure, "unsafe mirror staging directory" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      log "mirror0: backup #{stage}"
      dns_paths = @name == "dns" ? changed.keys : []
      web_services = stage_mirror_payloads!(stage, changed, actual, cutover, master_cutover, dns_paths)
      preflight = mirror_preflight_steps(changed, actual, stage, dns_paths)
      install = mirror_install_steps(changed, actual, stage, dns_paths)
      rollback = mirror_rollback_steps(changed, actual, stage)
      activation, restore_services = mirror_activation_steps(stage, changed, web_services, dns_paths)
      app_preflight, app_activation, app_restore = cutover_steps(stage, cutover) unless cutover.empty?
      if master_cutover
        app_preflight, app_activation, app_restore, master_start, master_stop = master_launcher_steps(stage, actual.fetch(MASTER_LAUNCHER), expected.fetch(MASTER_LAUNCHER))
        activation = [activation, master_start].reject(&:empty?).join("\n")
      end
      worker = mirror_worker_script(stage, preflight:, install:, rollback:, activation:, restore_services:,
                                    app_preflight:, app_activation:, app_restore:, master_stop:,
                                    poll_confirm: dns_paths.empty? && !changed.key?(NSD_CONFIG) && cutover.empty? && !master_cutover)
      run_mirror_transaction!(stage, worker, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
    ensure
      @cutover_poll_limit = nil
    end

    def verify_mirror_transaction_scope!(changed, master_cutover, boot_enabled)
      if master_cutover && changed.keys != [MASTER_LAUNCHER]
        raise Failure, "MASTER launcher transaction must be isolated"
      end
      if boot_enabled && changed.keys != [BOOT_CONFIG]
        raise Failure, "boot policy transaction must be isolated"
      end
    end

    def stage_mirror_payloads!(stage, changed, actual, cutover, master_cutover, dns_paths)
      rows = changed.to_a
      unless dns_paths.empty?
        signer = pinned_mirror_bytes(DNS_SIGNER)
        root_script("umask 077; printf '%s' #{Shellwords.escape(signer)} > #{stage}/dns-signer; " \
                    "test \"$(sha256 -q #{stage}/dns-signer)\" = '#{Digest::SHA256.hexdigest(signer)}'")
      end
      web_services = WEB_CONFIG.filter_map { |path, service| service if changed.key?(path) }
      # The durable manifest maps each numbered backup to its actual path.
      manifest = JSON.pretty_generate(revision: @sha, owner: @lock_owner, cutover: cutover, master_cutover: !master_cutover.nil?, files: rows.map.with_index do |(path, entry), index|
        { index:, path:, before: actual.fetch(path), after: entry.fetch(:hash), mode: entry.fetch(:mode) }
      end)
      root_script("umask 077; printf '%s' #{Shellwords.escape(manifest)} > #{stage}/manifest.json")
      rows.each_with_index do |(_path, entry), index|
        root_script("umask 077; printf '%s' #{Shellwords.escape(entry[:bytes])} > #{stage}/#{index}.new; " \
                    "test \"$(sha256 -q #{stage}/#{index}.new)\" = '#{entry[:hash]}'")
      end
      web_services
    end

    def mirror_preflight_steps(changed, actual, stage, dns_paths)
      changed.to_a.each_with_index.map do |(path, entry), index|
        checks = mirror_preflight_base(path, entry, actual, stage, index)
        mirror_preflight_syntax_checks!(checks, path, stage, index)
        mirror_preflight_service_checks!(checks, path, entry, stage, index, dns_paths)
        checks.join("\n")
      end.join("\n")
    end

    def mirror_preflight_base(path, entry, actual, stage, index)
      parents = File.dirname(path).split("/").reject(&:empty?).each_with_object([]) do |part, chain|
        chain << "#{chain.last}/#{part}"
      end
      checks = parents.map { |parent| "safe_dir '#{parent}'" }
      checks << "safe_file '#{path}'"
      checks << "test \"$(sha256 -q '#{path}')\" = '#{actual.fetch(path)}'"
      checks << "test \"$(sha256 -q #{stage}/#{index}.new)\" = '#{entry[:hash]}'"
      checks << "cp -p '#{path}' #{stage}/#{index}.old"
      checks
    end

    def mirror_preflight_syntax_checks!(checks, path, stage, index)
      if path == "/etc/pf.conf"
        # This admitted transition is comment-only. Validate both files,
        # but never reload PF or disturb the active ruleset or states.
        checks << "/sbin/pfctl -n -f #{stage}/#{index}.old"
        checks << "/sbin/pfctl -n -f #{stage}/#{index}.new"
      elsif path == "/etc/doas.conf"
        checks << "/usr/bin/doas -C #{stage}/#{index}.old"
        checks << "/usr/bin/doas -C #{stage}/#{index}.new"
      elsif SCRIPT_PREIMAGES.key?(path) || path == MASTER_LAUNCHER
        interpreter = path.start_with?("/etc/rc.d/") ? "/bin/ksh" : "/bin/sh"
        checks << "#{interpreter} -n #{stage}/#{index}.old"
        checks << "#{interpreter} -n #{stage}/#{index}.new"
        checks << "test -x '#{path}'"
      end
    end

    def mirror_preflight_service_checks!(checks, path, entry, stage, index, dns_paths)
      if (service = WEB_CONFIG[path])
        checks << "/usr/sbin/rcctl check #{service}"
        checks << "/usr/sbin/#{service} -n -f #{stage}/#{index}.old"
        checks << "/usr/sbin/#{service} -n -f #{stage}/#{index}.new"
        checks.concat(relayd_certificate_checks(entry.fetch(:bytes))) if service == "relayd"
      end
      if dns_paths.include?(path)
        checks.concat(mirror_dns_preflight_checks(path, stage, index))
      end
      if path == NSD_CONFIG
        checks << "nsd-checkconf #{stage}/#{index}.old"
        checks << "nsd-checkconf #{stage}/#{index}.new"
        checks << "nsd-control status"
      end
      if path == ACME_CONFIG
        acme_handles(entry.fetch(:bytes)).each do |domain|
          checks << "/usr/sbin/acme-client -n -f #{stage}/#{index}.new '#{domain}'"
        end
      end
    end

    def mirror_dns_preflight_checks(path, stage, index)
      domain = dns_domain(path)
      ["safe_file '#{path}.signed'",
       "nsd-checkzone '#{domain}' #{stage}/#{index}.old",
       "nsd-checkzone '#{domain}' #{stage}/#{index}.new",
       "ldns-verify-zone '#{path}.signed'",
       "nsd-control status"]
    end

    def mirror_install_steps(changed, actual, stage, dns_paths)
      changed.to_a.each_with_index.map do |(path, entry), index|
        <<~SH
          test "$(sha256 -q '#{path}')" = '#{actual.fetch(path)}'
          touch #{stage}/#{index}.intent
          replace '#{path}' #{stage}/#{index}.old #{stage}/#{index}.new #{WEB_CONFIG.key?(path) || SECURITY_PREIMAGES.key?(path) || path == BOOT_CONFIG || path == ACME_CONFIG || path == NSD_CONFIG || dns_paths.include?(path) ? "$(stat -f %Lp #{stage}/#{index}.old)" : entry[:mode]}
          test "$(sha256 -q '#{path}')" = '#{entry[:hash]}'
        SH
      end.join("\n")
    end

    def mirror_rollback_steps(changed, actual, stage)
      changed.to_a.each_with_index.to_a.reverse.map do |(path, entry), index|
        <<~SH
          if [ -f #{stage}/#{index}.intent ]; then
            if [ -L '#{path}' ] || [ ! -f '#{path}' ]; then
              failed=1
            else
              current=$(sha256 -q '#{path}') || current=unreadable
              case "$current" in
                '#{actual.fetch(path)}') ;;
                '#{entry.fetch(:hash)}')
                  mode=$(stat -f %Lp #{stage}/#{index}.old) &&
                    replace '#{path}' #{stage}/#{index}.old #{stage}/#{index}.old "$mode" &&
                    test "$(sha256 -q '#{path}')" = '#{actual.fetch(path)}' || failed=1
                  ;;
                *) echo "foreign mirror change: #{path}" >&2; failed=1 ;;
              esac
            fi
          fi
        SH
      end.join("\n")
    end

    # relayd can answer rcctl check and die a second later on a start-up race
    # (ca: invalid relay hash), so its restart goes through the script that
    # waits, looks again and retries.
    def web_restart(service)
      return "/usr/local/libexec/relayd-kick.ksh" if service == "relayd"

      "/usr/sbin/rcctl restart #{service}"
    end

    def mirror_activation_steps(stage, changed, web_services, dns_paths)
      activation = web_services.map do |service|
        "touch #{stage}/#{service}.intent\n#{web_restart(service)}\n/usr/sbin/rcctl check #{service}"
      end.join("\n")
      restore_services = web_services.map do |service|
        "if [ -f #{stage}/#{service}.intent ]; then #{web_restart(service)} && /usr/sbin/rcctl check #{service} || failed=1; fi"
      end.join("\n")
      if changed.key?(NSD_CONFIG)
        activation, restore_services = mirror_nsd_activation(stage, activation, restore_services)
      end
      dns_paths.each do |path|
        activation, restore_services = mirror_dns_activation(stage, path, activation, restore_services)
      end
      [activation, restore_services]
    end

    def mirror_nsd_activation(stage, activation, restore_services)
      marker = "#{stage}/nsd.intent"
      activation = [activation, "touch #{marker}", "nsd-control reconfig", "nsd-control status", "nsd-control notify"].reject(&:empty?).join("\n")
      restore_services = [restore_services, "if [ -f #{marker} ]; then nsd-control reconfig && nsd-control status && nsd-control notify || failed=1; fi"].reject(&:empty?).join("\n")
      [activation, restore_services]
    end

    def mirror_dns_activation(stage, path, activation, restore_services)
      domain = dns_domain(path)
      marker = "#{stage}/dns.intent"
      # Use the exact staged signer for forward and compensating updates,
      # even if other installed maintenance scripts differ.
      resign = "OPENBSD_APPLY_PARENT_PID=$$ OPENBSD_APPLY_OWNER=#{Shellwords.escape(@lock_owner)} ruby #{stage}/dns-signer --resign '#{domain}'"
      reload = "nsd-control reload '#{domain}'"
      notify = "nsd-control notify '#{domain}'"
      activate = "#{reload} && #{notify}"
      activation = [activation, "touch #{marker}", resign, reload, notify].reject(&:empty?).join("\n")
      restore_services = [restore_services, "if [ -f #{marker} ]; then #{resign} && #{activate} || failed=1; fi"].reject(&:empty?).join("\n")
      [activation, restore_services]
    end

    def mirror_worker_script(stage, preflight:, install:, rollback:, activation:, restore_services:,
                             app_preflight:, app_activation:, app_restore:, master_stop:, poll_confirm:)
      <<~SH
        umask 077
        PATH=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin
        export PATH
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        # Record ownership before the first mutation; only this worker may
        # claim a staged transaction, even if a transport retries its launch.
        mkdir #{stage}/running
        #{mirror_worker_functions}
        #{mirror_worker_probe}
        #{mirror_worker_replace}
        #{mirror_worker_finish(stage, master_stop, rollback, app_restore, restore_services)}
        #{preflight}
        #{app_preflight}
        #{app_activation}
        #{install}
        #{activation}
        touch #{stage}/ready
        remaining=#{poll_confirm ? MIRROR_CONFIRM_POLLS : 180}
        while [ ! -f #{stage}/decision ] && [ "$remaining" -gt 0 ]; do
          sleep #{MIRROR_POLL_GAP}
          remaining=$((remaining - 1))
        done
        # Hard-link arbitration: timeout and acknowledgement cannot both win.
        ln #{stage}/abort #{stage}/decision 2>/dev/null || true
        test "$(cat #{stage}/decision)" = commit
      SH
    end

    def mirror_worker_functions
      <<~SH
        unsafe_path() {
          echo "mirror0: unsafe $1: $2" >&2
          stat -f 'uid=%u gid=%g mode=%Lp links=%l' "$2" >&2 || true
          exit 1
        }
        safe_dir() {
          test -d "$1" && test ! -L "$1" && test "$(stat -f %u "$1")" = 0 &&
            mode=$(stat -f %Lp "$1") && test "$((0$mode & 022))" -eq 0 || unsafe_path directory "$1"
        }
        safe_file() {
          test -f "$1" && test ! -L "$1" && test "$(stat -f %u "$1")" = 0 &&
            test "$(stat -f %l "$1")" = 1 &&
            mode=$(stat -f %Lp "$1") && test "$((0$mode & 022))" -eq 0 || unsafe_path file "$1"
        }
        dir_id() {
          test -d "$1" && test ! -L "$1" || return 1
          stat -f %i "$1"
        }
      SH
    end

    def mirror_worker_probe
      <<~SH
        # rcctl proves a process; only /up proves the app behind it serves.
        answers() {
          tries=60
          until test "$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' -H "Host: $2" "http://127.0.0.1:$1/up")" = 200; do
            tries=$((tries - 1))
            test "$tries" -gt 0 || { echo "mirror0: port $1 never answered /up for $2" >&2; return 1; }
            sleep 2
          done
        }
      SH
    end

    def mirror_worker_replace
      <<~SH
        replace() {
          temporary=$(mktemp "$1.pub6.XXXXXXXXXX") || return 1
          if cp -p "$2" "$temporary" && cat "$3" > "$temporary" &&
             chmod "$4" "$temporary" && mv -f "$temporary" "$1"; then
            return 0
          fi
          rm -f "$temporary"
          return 1
        }
      SH
    end

    def mirror_worker_finish(stage, master_stop, rollback, app_restore, restore_services)
      <<~SH
        finish() {
          result=$?
          trap - 0 INT TERM
          #{mirror_worker_result_branch(stage, master_stop, rollback, app_restore, restore_services)}
          if test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}; then
            # No mutation follows this receipt. A later invocation can finish
            # release if this worker is interrupted before the atomic rename.
            printf '%s\\n' #{stage} > #{LOCK}/terminal
            #{terminal_lock_reaper_command(stage)}
          fi
          exit "$result"
        }
        trap finish 0
        trap '' HUP
        trap 'exit 1' INT TERM
      SH
    end

    def mirror_worker_result_branch(stage, master_stop, rollback, app_restore, restore_services)
      <<~SH
        if [ "$result" -ne 0 ]; then
          failed=0
          #{master_stop || ":"}
          if [ "$failed" -eq 0 ]; then
            #{rollback}
          fi
          if [ "$failed" -eq 0 ]; then
            #{app_restore || ":"}
            if [ "$failed" -eq 0 ]; then
              #{restore_services.empty? ? ":" : restore_services}
            fi
          fi
          if [ "$failed" -ne 0 ]; then
            touch #{stage}/rollback-incomplete
            exit 1
          fi
          touch #{stage}/rolled-back
        else
          touch #{stage}/complete
        fi
      SH
    end

    def run_mirror_transaction!(stage, worker, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      root_script("umask 077; printf '%s' #{Shellwords.escape(worker)} > #{stage}/worker; " \
                  "printf commit > #{stage}/commit; printf abort > #{stage}/abort")
      # From this point only the detached transaction may release the host
      # lock. Ambiguous launch or rollback retains it for inspection.
      @lock_handed_off = true
      root_script("nohup /bin/sh -e #{stage}/worker </dev/null >#{stage}/worker.log 2>&1 &")
      @cutover_poll_limit = 300 if master_cutover || !cutover.empty?
      await_mirror_state!(stage, "ready")
      ready = true
      verify_mirror_acceptance!(stage, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      acknowledgement_started = true
      root_script("test -f #{stage}/ready && ln #{stage}/commit #{stage}/decision")
      await_mirror_state!(stage, "complete")
      @lock_handoff_complete = true
      log "mirror0: installed #{changed.size} files; previous bytes retained at #{stage}"
    rescue MirrorRevisionAdvanced => error
      # A newer main is retryable only after the original worker proves that
      # it restored the old state AND released its own lease.
      request_mirror_abort!(stage) if ready && !acknowledgement_started
      raise RevisionAdvanced, error.message if @lock_handoff_complete

      raise Failure, "#{error.message}; rollback or lock release unconfirmed; refusing automatic retry"
    rescue TransportUnconfirmed
      # An uncertain remote command must not be followed by another mutation.
      raise
    rescue Failure, Interrupt
      request_mirror_abort!(stage) if ready && !acknowledgement_started
      raise
    end

    def verify_mirror_acceptance!(stage, changed, expected, cutover, master_cutover, web_services, dns_paths, boot_enabled:)
      verify_host
      if changed.key?("/etc/doas.conf")
        # A new SSH connection must still elevate without a password. The
        # detached root worker restores the old policy if this fails.
        raise Failure, "operator elevation lost; unconfirmed transaction will roll back" unless remote("/usr/bin/doas -n /usr/bin/id -u").strip == "0"
      end
      raise Failure, "OPENBSD mirror postcondition failed; unconfirmed transaction will roll back" unless mirror_hashes(expected.keys) == expected

      verify_web_services!(web_services) unless web_services.empty?
      verify_cutover_apps!(cutover) unless cutover.empty?
      master_cutover.verify_launcher_cutover! if master_cutover
      if boot_enabled
        raise Failure, "boot service set changed unexpectedly; rolling back" unless remote("/usr/sbin/rcctl ls on").split.sort == boot_enabled
      end
      dns_paths.each { |path| verify_dns_update!(path) }
      verify_primary_topology! if changed.key?(NSD_CONFIG)
      assert_mirror_revision!
    end

    def assert_mirror_revision!
      previous = @mirror_revision_check
      @mirror_revision_check = true
      assert_revision!
    ensure
      @mirror_revision_check = previous
    end

    # A rejected acceptance check need not hold the host idle until timeout.
    # The original worker alone performs rollback and releases its lease.
    def request_mirror_abort!(stage)
      raise Failure, "unsafe mirror recovery stage" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      root_script(<<~SH)
        test "$(cat #{LOCK}/owner)" = #{Shellwords.escape(@lock_owner)}
        test -d #{stage} && test ! -L #{stage}
        test -f #{stage}/ready && test ! -L #{stage}/ready
        test -f #{stage}/abort && test ! -L #{stage}/abort
        ln #{stage}/abort #{stage}/decision 2>/dev/null || true
        test -f #{stage}/decision && test ! -L #{stage}/decision
        test "$(cat #{stage}/decision)" = abort
      SH
      log "mirror0: abort acknowledged; waiting for verified rollback"
      await_mirror_state!(stage, "rolled-back")
      @lock_handoff_complete = true
      log "mirror0: rollback confirmed; apply lock released"
    rescue Failure, Interrupt, SystemCallError => error
      log "mirror0: rollback unconfirmed: #{error.message}; worker retains authority"
    end

    def await_mirror_state!(stage, desired)
      (@cutover_poll_limit || MIRROR_STATUS_POLLS).times do
        status = root_script(<<~SH).strip
          if [ -f #{stage}/rollback-incomplete ]; then echo rollback-incomplete
          elif [ -f #{stage}/released ] && [ -f #{stage}/rolled-back ]; then echo rolled-back
          elif [ -f #{stage}/released ] && [ -f #{stage}/complete ]; then echo complete
          elif [ -f #{stage}/ready ] && [ ! -f #{stage}/decision ]; then echo ready
          else echo pending; fi
        SH
        return if status == desired
        if %w[rolled-back rollback-incomplete complete].include?(status)
          report_worker_failure(stage)
          raise Failure, "mirror transaction #{status}: #{stage}"
        end

        @sleep.call(MIRROR_POLL_GAP)
      end
      report_worker_failure(stage)
      raise Failure, "mirror transaction not confirmed: #{stage}; inspect detached worker and lock"
    end

    def report_worker_failure(stage)
      return unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      output = root_script("test -d '#{stage}' && test ! -L '#{stage}' && test -f '#{stage}/worker.log' && test ! -L '#{stage}/worker.log' && cat '#{stage}/worker.log'")
      log "mirror0: worker log: #{stage}/worker.log"
      output.each_line { |line| log "worker0: #{line.chomp}" }
    rescue Failure => error
      log "mirror0: worker log unavailable: #{error.message}"
    end
  end
end
