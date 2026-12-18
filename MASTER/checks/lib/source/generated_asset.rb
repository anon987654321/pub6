# frozen_string_literal: true

require_relative "../../support/check_result"
require_relative "../../support/shared_engine"
require_relative "../../../tools/rails/operator/brgen_vertical_surfaces"
require "set"
require "digest/md5"
require "json"
require_relative "../../../lib/master/deploy_inventory"
require_relative "../../../lib/master/production_host"

module Deploy
  class GeneratedAssetCheck
    ROOT = File.expand_path("../../../..", __dir__)
    RAILS_ROOT = File.join(ROOT, "RAILS")

    # Stylesheets only. Watching app/javascript/**/*.{js,ts} here
    # compared against application.css — but every app serves its JS through
    # importmap, unbundled, so no JS file has application.css as its build
    # artifact and no JS edit can make it stale. Touching a Stimulus controller
    # reported three apps' CSS as needing a rebuild that would change nothing.
    # (The one JS artifact that IS generated, the service worker, has its own
    # check at the bottom of stale?.)
    WATCHED = [
      "app/assets/stylesheets/application.scss",
      "app/assets/stylesheets/**/*.scss",
    ].freeze

    # An app's application.css is compiled from its own stylesheets *and* the
    # shared engine's, which is where the design tokens live — so watching only
    # the app tree would let a shared change pass as fresh.
    SHARED_WATCHED = [
      "app/assets/stylesheets/**/*.scss",
    ].freeze

    def self.run
      new.run
    end

    def run
      result = CheckResult.new
      inventory = Inventory.new(root: ROOT)
      return result.inconclusive!("generated_asset: the inventory lists no apps - no build was compared") if inventory.apps.empty?

      result.fail("missing MASTER/tools/rails/build_workbox.mjs") unless File.file?(File.join(ROOT, "MASTER/tools/rails/build_workbox.mjs"))

      inventory.apps.each do |app|
        app_dir = File.join(RAILS_ROOT, app.name)
        unless File.directory?(app_dir)
          result.fail("#{app.name}: missing application directory")
          next
        end

        result.checked!
        stale?(app_dir, result, app.name)
      end
      result
    end

    private

    def source_files(app_dir)
      shared_dir = File.join(RAILS_ROOT, "__shared")
      patterns = WATCHED.map { |pattern| File.join(app_dir, pattern) }
      patterns += SHARED_WATCHED.map { |pattern| File.join(shared_dir, pattern) } if SharedEngine.mounted?(app_dir)

      # brgen's application.scss @uses each vertical's partials from its engine
      # (vertical_maps_shell and the rest), so an engine edit stales the build too.
      engine = EngineRoots.glob(File.dirname(app_dir), File.basename(app_dir), "app/assets/stylesheets/**/*.scss")
      (patterns.flat_map { |pattern| Dir.glob(pattern) } + engine)
        .uniq.select { |path| File.file?(path) }
    end

    # Absolute paths with uncommitted changes, or nil when git cannot answer
    # (no repo, no git binary) — in which case the mtime check stands alone
    # rather than silently passing everything.
    def dirty_paths
      return @dirty_paths if defined?(@dirty_paths)

      out = IO.popen(["git", "-C", ROOT, "status", "--porcelain", "-z", "--", "RAILS"], err: File::NULL, &:read)
      @dirty_paths =
        if $?&.success?
          out.split("\0").filter_map do |entry|
            rel = entry[3..]

            File.join(ROOT, rel) if rel && !rel.empty?
          end.to_set
        end
    rescue SystemCallError
      @dirty_paths = nil
    end

    def stale?(app_dir, result, app_name)
      build = File.join(app_dir, "app", "assets", "builds", "application.css")
      sources = source_files(app_dir)
      return if sources.empty?

      unless File.file?(build)
        result.incomplete!("#{app_name}: generated application.css is absent - precompile assets before measuring generated output")
        return
      end

      return if failed_compile?(build, result, app_name)

      # Git ignores the build, so a checkout never writes it: a source newer than
      # the build was edited or pulled after it, even in a clean tree.
      build_mtime = File.mtime(build)
      sources.each do |source|
        next if File.mtime(source) <= build_mtime

        rel = source.sub("#{app_dir}/", "").sub("#{RAILS_ROOT}/", "")
        result.fail("#{app_name}: stale asset build - #{rel} newer than application.css")
      end

      content_stale?(sources, build, result, app_name)
      service_worker_stale?(app_dir, result, app_name)
    end

    # mtime misses a build copied or touched after its sources changed.
    # Compare custom-property literals. Interpolated source values (`#{$bg}`)
    # are skipped — those compile to a hex the source never spells, and
    # treating that as drift is why a property-by-property check was
    # withdrawn. A literal `--radius-card: 12px` in SCSS against `16px` in
    # the build is the case this exists for.
    TOKEN_DECL = /--([\w-]+)\s*:\s*([^;}{]+)/

    # Hex, lengths, and unitless numbers (weights). Everything else is
    # interpolation, calc(), a font stack, or a minified selector — the class
    # that made a property-by-property check report every dialect as drift.
    SIMPLE_ATOM = /(?:#(?:[0-9a-fA-F]{3,8})|-?[\d.]+(?:px|rem|em|%|ch)?)/i
    SIMPLE_LITERAL = /\A#{SIMPLE_ATOM.source}\z/i

    # dart-sass answers a compile error by writing the error itself as the
    # stylesheet — a comment and a body::before that prints it — and exits
    # non-zero into a build step nobody reads. The file is fresh by mtime and
    # declares no token, so the checks below all pass it; every page then
    # renders unstyled under the error text.
    SASS_ERROR = %r{\A\s*/\* Error: }

    def failed_compile?(build, result, app_name)
      head = File.read(build, 200).to_s
      return false unless head.match?(SASS_ERROR)

      result.fail("#{app_name}: application.css is a Sass error page (#{head.lines.first.strip}) " \
                  "- fix the source and rebuild with bin/rails dartsass:build")
      true
    end

    def content_stale?(sources, build, result, app_name)
      allowed = Hash.new { |h, k| h[k] = [] }
      interpolated = []
      sources.each do |path|
        body = File.read(path)
        interpolated.concat(interpolated_tokens(body))
        token_literals(body).each { |name, values| allowed[name].concat(values) }

        # --bg: #{$bg} compiles to a hex the custom property never spells.
        # The mixin default `$bg: #17161c` is that hex, the same source
        # fallback_drift_lint.collect_from_scss already reads.
        scss_var_literals(body).each { |name, values| allowed[name].concat(values) }
      end
      allowed.transform_values!(&:uniq)

      token_literals(File.read(build)).each do |name, values|
        # Same exemption fallback_drift_lint carries: --accent is a different
        # hex per vertical, so "not in the mixin default" is the design.
        next if %w[accent accent-hover].include?(name)
        next if allowed[name].empty?
        # A token some source also sets by interpolation compiles to hexes no
        # literal spells, so its literals are not the whole list: --accent-ink
        # is #fff on markedsplass and #{$bg} or the vertical ink elsewhere.
        next if interpolated.include?(name)

        extra = values - allowed[name]
        next if extra.empty?

        result.fail(
          "#{app_name}: application.css declares --#{name}: #{extra.join(', ')} " \
          "which no source declares (sources have #{allowed[name].join(', ')})",
        )
      end
    end

    def token_literals(body)
      found = Hash.new { |h, k| h[k] = [] }
      body.to_s.scan(TOKEN_DECL) do |name, raw|
        value = raw.strip.sub(/\s*!important\z/, "")
        next unless value.match?(SIMPLE_LITERAL)

        found[name] << value.downcase
      end
      found
    end

    def interpolated_tokens(body)
      # TOKEN_DECL stops at the brace, so the interpolation is matched here.
      body.to_s.scan(/--([\w-]+)\s*:[^;{}]*#\{/).flatten.uniq
    end

    def scss_var_literals(body)
      found = Hash.new { |h, k| h[k] = [] }
      body.to_s.scan(/\$([\w-]+)\s*:\s*(#{SIMPLE_ATOM.source})/i) do |name, value|
        found[name] << value.downcase
      end
      found
    end

    # tools/build_workbox.mjs writes app/views/pwa/service-worker.js. The worker
    # is served through the PWA controller rather than from public/. The check
    # therefore compares that generated view against shared/pwa/service_worker.js.
    #
    # The generator deliberately excludes digest assets from the precache manifest:
    # content-addressed URLs belong in the runtime CacheFirst path, not in a
    # manifest frozen at build time. All three apps use this shared Workbox source.
    #
    # A worker that is not recognisably Workbox-generated is not silently accepted:
    # that would turn a drifted generator path into a green asset check.
    def service_worker_stale?(app_dir, result, app_name)
      return unless SharedEngine.mounted?(app_dir)

      sw_source = File.join(RAILS_ROOT, "__shared", "pwa", "service_worker.js")

      sw_build = File.join(app_dir, "app", "views", "pwa", "service-worker.js")
      return unless File.file?(sw_source)

      unless File.file?(sw_build)
        result.fail("#{app_name}: missing app/views/pwa/service-worker.js")
        return
      end

      worker = File.read(sw_build)
      unless worker.include?("workbox:core")
        result.fail("#{app_name}: service-worker.js is not the shared Workbox build")
        return
      end

      precache_freshness(app_dir, worker, result, app_name)
      return unless File.mtime(sw_source) > File.mtime(sw_build)

      # git checkout writes files in path order, so shared/ lands after the app
      # trees and is newer than every worker in a fresh clone. Workers are
      # committed, so only an edit the tree has and the worker lacks is stale.
      dirty = dirty_paths

      return if dirty && !(dirty.include?(sw_source) && !dirty.include?(sw_build))

      result.fail("#{app_name}: stale service-worker.js relative to shared/pwa/service_worker.js " \
                  "- run npm run build:pwa")
    end

    # Workbox emits MD5 cache revisions for the public shell. Compare bytes,
    # not checkout times: a stale manifest can survive a clean Git checkout.
    def precache_freshness(app_dir, worker, result, app_name)
      entries = worker.scan(/\{"revision":"[^"]+","url":"[^"]+"\}/).map { |entry| JSON.parse(entry) }
      unless entries.any? { |entry| entry["url"] == "/offline" }
        result.fail("#{app_name}: service worker lacks the offline precache entry")
      end

      public_root = File.realpath(File.join(app_dir, "public"))
      entries.reject { |entry| entry["url"] == "/offline" }.each do |entry|
        url = entry.fetch("url")
        unless precache_file_matches?(public_root, url, entry.fetch("revision"))
          result.fail("#{app_name}: stale or unsafe precache entry #{url} - run npm run build:pwa")
        end
      end
    rescue SystemCallError, JSON::ParserError => error
      result.fail("#{app_name}: unable to verify precache manifest (#{error.class})")
    end

    def precache_file_matches?(root, url, revision)
      return false if url.start_with?("/", "assets/") || !revision.match?(/\A[0-9a-f]{32}\z/)

      path = File.realpath(File.join(root, url))
      path.start_with?(root + File::SEPARATOR) && File.file?(path) && Digest::MD5.file(path).hexdigest == revision
    rescue SystemCallError
      false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "generated_asset: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::GeneratedAssetCheck.run
  exit result.render_exit_code("generated_asset: checked fleet assets")
end
