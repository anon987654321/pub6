# frozen_string_literal: true

module Deploy
  # Cutover of selected apps under one reversible plan.
  class FleetRelease < RailsRelease
    private

    def cutover!(apps)
      # Build all affected applications before touching the host. Use the
      # normal release pipeline, not a second build system.
      Dir.mktmpdir("pub6-cutover-") do |work|
        children = prepare_cutover_children!(apps, work)
        assert_revision!
        locked do
          admit
          entries = mirror_entries("OPENBSD/mirror/etc/relayd.conf")
          actual = mirror_hashes(entries.keys)
          path = "/etc/relayd.conf"
          entry = entries.fetch(path)
          raise Failure, "relayd already changed; retry readiness" if actual.fetch(path) == entry.fetch(:hash)
          previous = mirror_preimage(entry.fetch(:source), actual.fetch(path))
          raise Failure, "unknown relayd preimage" unless previous
          routes = ingress_probe_routes(entry.fetch(:bytes), previous:).group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
          raise Failure, "cutover routes changed during preparation" unless routes == @cutover_routes

          verify_mirror_source!(entry)
          plans = children.map { |child| child.stage_cutover!(owner: @lock_owner) }
          assert_revision!
          migrate_cutover_children!(children)
          assert_revision!
          apply_mirror_files!(entries, actual, entries.transform_values { |value| value.fetch(:hash) }, cutover: plans)
        end
      end
    end

    def migrate_cutover_children!(children)
      children.each do |child|
        assert_revision!
        child.migrate_cutover!
      end
    rescue MigrationUnconfirmed
      # The child shares the fleet's lock; only the fleet can retain it.
      @lock_handed_off = true
      raise
    end

    def prepare_cutover_children!(apps, work)
      apps.map do |app|
        child = @release_factory.call(app, root: @root, app: app.name, io: @io, ledger: @ledger,
                                      migrate: @migrate, revision: @sha, reuse: false, **origin_release_options)
        child.prepare_cutover!(File.join(work, app.name).tap { |path| Dir.mkdir(path) }, hosts: @cutover_routes.fetch(app.name))
        child
      end
    end

    # The worker records directory identity before any rename. Rollback
    # refuses foreign replacements, and keeps unique backups and failed trees
    # rather than deleting them. No code generation is used for native config.
    def cutover_steps(stage, plans)
      raise Failure, "unsafe cutover stage" unless stage.match?(%r{\A/var/tmp/pub6-mirror\.[A-Za-z0-9]+\z})

      token = stage.split(".").last
      preflight, activate, restore = [], [], []
      raise Failure, "duplicate cutover backend" unless plans.map { |plan| plan.fetch(:name) }.uniq.size == plans.size

      plans.each do |plan|
        plan_preflight, plan_activate, plan_restore = cutover_plan_commands(stage, token, plan)
        preflight.concat(plan_preflight)
        activate.concat(plan_activate)
        restore.unshift(plan_restore)
      end
      # relayd restarts next and closes every connection to a backend until
      # its probe passes, so each app must serve first. A rollback waits too,
      # but a slow old release is no reason to abandon restoring ingress.
      plans.each do |plan|
        activate << "answers '#{plan.fetch(:port)}' '#{plan.fetch(:domain)}'"
        restore << "if [ -f '#{stage}/#{plan.fetch(:name)}.intent' ]; then answers '#{plan.fetch(:port)}' 127.0.0.1 || :; fi"
      end
      [preflight.join("\n"), activate.join("\n"), restore.join("\n")]
    end

    def cutover_plan_commands(stage, token, plan)
      name, before, services = plan.values_at(:name, :previous, :services)
      validate_cutover_plan!(name, before, services)
      validate_cutover_probe!(*plan.values_at(:port, :domain))
      home = "/home/#{name}"
      marker = "#{stage}/#{name}.intent"
      preflight = cutover_preflight(name, before, services, home, stage, token)
      activate, undo = cutover_activation(name, services, home, stage, token)
      [preflight, activate, cutover_restore_snippet(name, home, marker, before, services, undo)]
    end

    def validate_cutover_plan!(name, before, services)
      return if name.match?(/\A[a-z][a-z0-9_]*\z/) && before.match?(/\A[0-9a-f]{40,64}\z/) &&
                services.include?(name) && (services - [name, "#{name}_jobs"]).empty?

      raise Failure, "unsafe cutover plan"
    end

    def validate_cutover_probe!(port, domain)
      return if port.is_a?(Integer) && port.between?(1, 65_535) && domain.to_s.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/)

      raise Failure, "unsafe cutover probe"
    end

    def cutover_preflight(name, before, services, home, stage, token)
      preflight = []
      preflight << "test \"$(cat '#{home}/app/REVISION')\" = '#{before}'"
      preflight << "test \"$(cat '#{home}/release.new/app/REVISION')\" = '#{@sha}'"
      services.each { |service| preflight << "/usr/sbin/rcctl check '#{service}'" }
      %w[app __shared].each do |part|
        paths = cutover_part_paths(name, home, stage, token, part)
        preflight << "test ! -e '#{paths[:backup]}' && test ! -L '#{paths[:backup]}' || exit 1"
        preflight << "test ! -e '#{paths[:failed]}' && test ! -L '#{paths[:failed]}' || exit 1"
        preflight << "dir_id '#{paths[:live]}' > '#{paths[:old_id]}'"
        preflight << "dir_id '#{paths[:staged]}' > '#{paths[:new_id]}'"
      end
      preflight
    end

    def cutover_activation(name, services, home, stage, token)
      marker = "#{stage}/#{name}.intent"
      activate = []
      activate << "touch '#{marker}'"
      services.reverse_each { |service| activate << "/usr/sbin/rcctl stop '#{service}'" }
      undo = []
      %w[app __shared].each do |part|
        paths = cutover_part_paths(name, home, stage, token, part)
        activate << "test \"$(dir_id '#{paths[:live]}')\" = \"$(cat '#{paths[:old_id]}')\""
        activate << "test \"$(dir_id '#{paths[:staged]}')\" = \"$(cat '#{paths[:new_id]}')\""
        activate << "mv '#{paths[:live]}' '#{paths[:backup]}'"
        activate << "mv '#{paths[:staged]}' '#{paths[:live]}'"
        activate.concat(cutover_storage_steps(paths)) if part == "app"
        undo.unshift(cutover_undo_snippet(paths, storage: part == "app"))
      end
      services.each { |service| activate << "/usr/sbin/rcctl start '#{service}'" << "/usr/sbin/rcctl check '#{service}'" }
      [activate, undo]
    end

    def cutover_part_paths(name, home, stage, token, part)
      live = "#{home}/#{part}"
      staged = "#{home}/release.new/#{part}"
      {
        live:, staged:,
        backup: "#{live}.pub6-#{token}.old",
        failed: "#{live}.pub6-#{token}.failed",
        old_id: "#{stage}/#{name}.#{part}.old-id",
        new_id: "#{stage}/#{name}.#{part}.new-id"
      }
    end

    # The services are stopped. The one storage directory follows the live
    # release, journals included; the staged symlink named its old place.
    def cutover_storage_steps(paths)
      ["test -L '#{paths[:live]}/storage'", "rm '#{paths[:live]}/storage'",
       "mv '#{paths[:backup]}/storage' '#{paths[:live]}/storage'"]
    end

    def cutover_undo_snippet(paths, storage: false)
      home = <<~SH if storage
        if [ -d '#{paths[:failed]}/storage' ] && [ ! -L '#{paths[:failed]}/storage' ] && [ ! -e '#{paths[:live]}/storage' ]; then
          mv '#{paths[:failed]}/storage' '#{paths[:live]}/storage' || return 1
        fi
        test -d '#{paths[:live]}/storage' && test ! -L '#{paths[:live]}/storage' || return 1
      SH
      <<~SH + home.to_s
        if [ -d '#{paths[:backup]}' ]; then
          test "$(dir_id '#{paths[:backup]}')" = "$(cat '#{paths[:old_id]}')" || return 1
          if [ -e '#{paths[:live]}' ] || [ -L '#{paths[:live]}' ]; then
            test "$(dir_id '#{paths[:live]}')" = "$(cat '#{paths[:new_id]}')" || return 1
            test ! -e '#{paths[:failed]}' && test ! -L '#{paths[:failed]}' || return 1
            mv '#{paths[:live]}' '#{paths[:failed]}' || return 1
          fi
          mv '#{paths[:backup]}' '#{paths[:live]}' || return 1
        else
          test "$(dir_id '#{paths[:live]}')" = "$(cat '#{paths[:old_id]}')" || return 1
        fi
      SH
    end

    def cutover_restore_snippet(name, home, marker, before, services, undo)
      <<~SH
        restore_#{name}() {
          #{services.reverse.map { |service| "if /usr/sbin/rcctl check '#{service}' >/dev/null 2>&1; then /usr/sbin/rcctl stop '#{service}' || return 1; fi" }.join("\n")}
          #{undo.join("\n")}
          test "$(cat '#{home}/app/REVISION')" = '#{before}' || return 1
          #{services.map { |service| "/usr/sbin/rcctl start '#{service}' && /usr/sbin/rcctl check '#{service}' || return 1" }.join("\n")}
        }
        if [ -f '#{marker}' ]; then restore_#{name} || failed=1; fi
      SH
    end

    def verify_cutover_apps!(plans)
      plans.each do |plan|
        name, domain = plan.values_at(:name, :domain)
        raise Failure, "#{name}: cutover revision mismatch" unless remote("cat /home/#{name}/app/REVISION").strip == @sha

        # The boot check's rule, so a build it admits is not refused here.
        hosts = @cutover_routes.fetch(name)
        hosts.each do |host|
          home = cutover_get(host, "/")
          status = home.code.to_i
          next if status == 200 || own_redirect?(status, home["location"], [domain, *hosts])

          raise Failure, "#{host}: cutover tenant home answered #{status}"
        end
        response = cutover_get(domain, "/")
        stylesheet = response.body.to_s[%r{href="(/assets/application-[^"]+\.css)"}, 1]
        unless response.code == "200" && stylesheet && cutover_get(domain, stylesheet).code == "200"
          raise Failure, "#{domain}: cutover home or stylesheet failed"
        end
      end
    end

    def cutover_get(domain, path)
      settled { release_http(URI("https://#{domain}#{path}"), open_timeout: 4, read_timeout: 8) }
    end
  end
end
