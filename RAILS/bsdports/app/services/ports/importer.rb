# frozen_string_literal: true

require "set"
require "uri"

module Ports
  class Importer
    Result = Data.define(:platform, :import_run, :ports_count, :tree_path)

    def self.call(platform:, tree_path: nil, use_ftp_fallback: true)
      new(platform:, tree_path:, use_ftp_fallback:).call
    end

    def initialize(platform:, tree_path: nil, use_ftp_fallback: true)
      @platform = platform
      @tree_path = tree_path
      @use_ftp_fallback = use_ftp_fallback
      @pending_deps = []
      @dependency_sync_port_ids = Set.new
      @ports_count = 0
      @package_index_port_ids = []
      @package_index_refresh = false
    end

    # Three sources, best metadata first. Each is tried only if the one above
    # produced nothing, and the run fails loudly if all three do.
    #
    #   1. a local ports tree           full metadata, needs /usr/ports
    #   2. ports.tar.gz over HTTPS      full metadata, needs ~2 GB free disk
    #   3. the published package index  names + versions only, needs 1 MB
    #
    # No local tree is the NORMAL case, not a fatal one: platform.tree_path is
    # /usr/ports, which a base OpenBSD install does not ship and vm23 does not
    # have, and BSDPORTS_TREE_PATH is set nowhere in this repo. The old order
    # raised on a nil root *before* the fallback line, so the fallback built for
    # exactly this situation could only ever run when a tree existed and yielded
    # zero ports. That is why bsdports.org has shown "Ingen porter funnet" since
    # launch: the import failed into an ImportRun row every night, and the site
    # has no surface that reports one.
    def call
      @import_run = platform.import_runs.create!(status: "running", started_at: Time.current)
      root = TreeLocator.resolve(platform:, override: tree_path)
      import_from_tree(root) if root
      source = ports_count.zero? ? remote_source : root.to_s

      if ports_count.zero?
        raise "no ports imported for #{platform.slug} " \
              "(tree=#{root || 'none'}, remote_fallback=#{use_ftp_fallback})"
      end

      resolve_dependencies
      rebuild_fts
      # The imported ids and the run status commit together. A failed/partial
      # index can neither revive rows it happened to touch nor mark untouched
      # package rows unavailable.
      ImportRun.transaction do
        @import_run.mark_succeeded!(ports_count:, source_revision: source.to_s)
        reconcile_package_index_availability! if @package_index_refresh
      end
      Result.new(platform:, import_run: @import_run, ports_count:, tree_path: source.to_s)
    rescue StandardError => e
      @import_run&.mark_failed!(e.message)
      raise
    end

    private

    attr_reader :platform, :tree_path, :use_ftp_fallback, :pending_deps,
                :ports_count, :dependency_sync_port_ids

    # The label of whichever remote source produced rows, or nil.
    def remote_source
      return nil unless use_ftp_fallback

      import_from_tarball || import_from_package_index
    end

    # One transaction per port, deliberately. A transaction around the whole
    # import would hold SQLite's single writer lock for the minutes an import
    # takes, and every web write in that window would wait out its 5 s
    # busy_timeout and fail. Per-port saves interleave with the web instead.
    def import_from_tree(root)
      TreeLocator.each_port(root) do |_category, _name, makefile|
        metadata = Openbsd::MakefileParser.parse(makefile)
        next unless metadata

        upsert_port(metadata)
      end
    end

    # Full metadata over the wire, when the host can spare the disk.
    def import_from_tarball
      index = Openbsd::PackageIndexFetcher.new(platform:)
      tarball = Openbsd::PortsTarball.new(platform:, release: safe_release(index))
      imported = nil
      tarball.with_tree do |tree_root|
        import_from_tree(tree_root)
        imported = tarball.url
      end
      ports_count.zero? ? nil : imported
    end

    # Names and versions only — see PackageIndexParser on why that is all the
    # mirror publishes. A catalogue with thin rows beats an empty page, and the
    # rows are marked "uncategorised" rather than given an invented category.
    def import_from_package_index
      fetcher = Openbsd::PackageIndexFetcher.new(platform:)
      entries = fetcher.each_entry
      return nil if entries.nil? || entries.empty?

      entries.each { |metadata| upsert_port(metadata) }
      @package_index_refresh = true
      fetcher.index_url
    end

    def safe_release(fetcher)
      fetcher.release
    rescue StandardError => e
      Rails.logger.warn("bsdports release detection failed: #{e.message}")
      nil
    end

    def upsert_port(metadata)
      port = Port.find_or_initialize_by(platform:, pkgpath: metadata[:pkgpath])
      old_version = port.version
      thin = metadata.key?(:full_pkgname)
      thin ? assign_thin_attributes(port, metadata) : assign_full_attributes(port, metadata)
      port.save!
      @package_index_port_ids << port.id if thin
      record_version_change(port, old_version)
      queue_dependencies(port, metadata)
      @ports_count += 1
    end

    # The package index publishes a name and version and nothing else, so a
    # synthetic row keeps whatever a richer source last said about it.
    def assign_thin_attributes(port, metadata)
      attributes = { name: metadata[:name], version: metadata[:version].presence || "unknown",
                     last_updated: Date.current }
      if port.new_record?
        attributes[:category] = upsert_category(metadata[:category])
        # A new synthetic row stays hidden until this complete index run has
        # succeeded. Existing rows keep their last known availability on failure.
        attributes[:available] = false
      end
      port.assign_attributes(attributes)
    end

    def assign_full_attributes(port, metadata)
      port.assign_attributes(
        name: metadata[:name],
        version: metadata[:version].presence || "unknown",
        last_updated: Date.current,
        category: upsert_category(metadata[:category]),
        comment: metadata[:comment],
        description: metadata[:description],
        homepage: safe_homepage(metadata[:homepage], metadata[:pkgpath]),
        permit_file_distfiles: metadata[:permit_file_distfiles] == true
      )
      port[:maintainer] = metadata[:maintainer]
      port.maintainer_id = upsert_maintainer(metadata[:maintainer])&.id
    end

    # A package index is a complete snapshot only after every row parsed
    # and every upsert succeeded. Keep older synthetic rows for direct history,
    # but remove them from current catalogue results until they reappear.
    def reconcile_package_index_availability!
      seen_at = @import_run.started_at
      now = Time.current
      Port.where(id: @package_index_port_ids.uniq).update_all(
        available: true, package_index_seen_at: seen_at, updated_at: now
      )
      Port.where(platform:)
          .where("pkgpath LIKE ?", "#{Ports::Openbsd::PackageIndexParser::SYNTHETIC_PREFIX}/%")
          .where("package_index_seen_at IS NULL OR package_index_seen_at <> ?", seen_at)
          .update_all(available: false, updated_at: now)
    end

    def safe_homepage(value, pkgpath)
      return if value.blank?

      uri = URI.parse(value)
      return value if uri.is_a?(URI::HTTP) && uri.host.present?

      Rails.logger.warn("bsdports ignored non-web homepage for #{pkgpath}")
      nil
    rescue URI::InvalidURIError
      Rails.logger.warn("bsdports ignored invalid homepage for #{pkgpath}")
      nil
    end

    def upsert_category(name)
      Category.find_or_create_by!(platform:, name:) do |category|
        category.slug = name.parameterize
        category.description = "#{platform.name} #{name} ports"
      end
    end

    def upsert_maintainer(raw)
      return nil if raw.blank?

      Maintainer.find_or_create_by!(name: raw.strip)
    end

    def record_version_change(port, old_version)
      return if old_version.blank? || old_version == port.version

      port.port_updates.create!(
        old_version: old_version,
        new_version: port.version,
        commit_message: "import sync",
        committed_at: Time.current
      )
    end

    def queue_dependencies(port, metadata)
      keys = %i[build_depends run_depends test_depends lib_depends]
      # Thin or partial rows do not describe the full dependency state. Reconcile
      # only when the source explicitly supplies all four dependency classes.
      return unless keys.all? { |key| metadata.key?(key) && !metadata[key].nil? }

      dependency_sync_port_ids << port.id
      {
        "build" => metadata[:build_depends],
        "run" => metadata[:run_depends],
        "test" => metadata[:test_depends],
        "lib" => metadata[:lib_depends],
      }.each do |dep_type, pkgpaths|
        Array(pkgpaths).each do |pkgpath|
          pending_deps << { port:, pkgpath:, dep_type: }
        end
      end
    end

    def resolve_dependencies
      prune_dependencies
      record_unresolved_dependencies(create_desired_dependencies)
    end

    # A repeated import is a desired-state sync, not an append-only graph:
    # retain edges that still match the source and remove edges that disappeared
    # or changed type, then create the missing desired edges below.
    def prune_dependencies
      desired = Hash.new { |hash, port_id| hash[port_id] = Set.new }
      pending_deps.each do |entry|
        desired[entry[:port].id] << [ entry[:pkgpath], entry[:dep_type] ]
      end

      Dependency.includes(:depends_on).where(port_id: dependency_sync_port_ids.to_a).find_each do |dependency|
        key = [ dependency.depends_on&.pkgpath, dependency.dep_type ]
        dependency.destroy! unless desired[dependency.port_id].include?(key)
      end
    end

    # Returns the pkgpaths this run could not resolve to an imported port.
    def create_desired_dependencies
      unresolved = []
      pending_deps.each do |entry|
        depends_on = Port.find_by(platform:, pkgpath: entry[:pkgpath])
        if depends_on
          entry[:port].dependencies.find_or_create_by!(depends_on:, dep_type: entry[:dep_type])
        else
          unresolved << entry[:pkgpath]
        end
      end
      unresolved
    end

    def record_unresolved_dependencies(unresolved)
      return if unresolved.empty?

      names = unresolved.uniq.sort
      message = "unresolved dependencies: #{names.first(12).join(', ')}"
      message += " (+#{names.size - 12} more)" if names.size > 12
      record_run_error(message)
    end

    # The ports are imported either way, so these failures do not fail the run;
    # they are recorded on it, where a stale index can be traced.
    def rebuild_fts
      Port.connection.execute("INSERT INTO ports_fts(ports_fts) VALUES('rebuild')")
    rescue ActiveRecord::StatementInvalid => e
      record_run_error("fts rebuild failed: #{e.message}")
    end

    def record_run_error(message)
      Rails.logger.warn("bsdports import: #{message}")
      @import_run&.update!(error_message: [ @import_run.error_message, message ].compact.join(" | "))
    end
  end
end
