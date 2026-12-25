# frozen_string_literal: true

require "fileutils"
require "rbconfig"
require "tmpdir"
require "rubygems/package"
require "zlib"

require "json"
require "digest"
require "time"
require_relative "../outbound/ssrf_guard"
require_relative "production_host"
require_relative "process_runner"
require_relative "process_runner"

module Master
  # Operator-directed public browsing. Static by default; isolated JavaScript replay
  # uses the same pinned, credential-free, read-only HTTP boundary.
  class Browser
    MAX_PAGES = 10
    MAX_REDIRECTS = 5
    MAX_BYTES = 1_000_000
    Denied = Class.new(StandardError)
    ParserFault = Class.new(StandardError)

    def initialize(env: ENV, io: $stdout, ledger: Ledger.new, request: Outbound::SsrfGuard.method(:request),
                   runner: ProcessRunner, parser: nil)
      @env, @io, @ledger, @request, @runner, @parser = env, io, ledger, request, runner, parser
    end

    def run(args)
      return result("REFUSED", "public browsing prohibited on production") if ProductionHost.detected?(env: @env)

      pages = []
      uri, selector, next_selector, limit, engine = options(args)
      replay = BrowserReplay.new(env: @env, request: @request, runner: @runner) unless engine == "static"
      require "nokogiri"
      continuation = crawl(uri, selector, next_selector, limit, engine, replay, pages)
      emit(pages, continuation: continuation)
      outcome(pages, replay)
    rescue Denied, BrowserReplay::Denied, URI::Error, ArgumentError => e
      refused(pages, e)
    rescue ParserFault => e
      result("INCONCLUSIVE", e.message)
    rescue LoadError
      result("INCONCLUSIVE", "local HTML parser or replay dependency unavailable; no page evidence")
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Outbound::SsrfGuard::ResponseTooLarge => e
      unavailable(pages, uri, e)
    end

    private

    def crawl(uri, selector, next_selector, limit, engine, replay, pages)
      origin = uri.origin
      seen = {}
      while uri && pages.size < limit
        started = clock
        final, response = retrieve(uri, origin, seen)
        fetch_ms = elapsed(started)
        page, following = observe(final, response, selector, next_selector, engine, replay)
        page[:fetch_ms] = fetch_ms
        record_page(final, page, pages)
        uri = following && destination(final, following, origin)
      end
      uri&.to_s
    end

    def outcome(pages, replay)
      complete = pages.all? { |page| !page.fetch(:matches).empty? }
      result(complete && !replay ? "PASS" : "INCONCLUSIVE",
             replay ? "isolated Lightpanda replay observations; live origin behaviour and completeness unverified" :
               "static public page observations only; JavaScript, claims and completeness beyond selected pages unverified")
    end

    def record_page(final, page, pages)
      pages << page
      @ledger.record(tool: "browser", target: final.to_s, ok: true, before: page.fetch(:sha256),
                     output: JSON.generate(page))
    end

    def refused(pages, error)
      emit(pages || []) if pages&.any?
      result(pages&.any? ? "INCONCLUSIVE" : "REFUSED", error.message)
    end

    def unavailable(pages, uri, error)
      emit(pages || []) if pages&.any?
      @ledger.record(tool: "browser", target: uri&.host.to_s, ok: false, output: error.class.name)
      result("INCONCLUSIVE", "public page unavailable (#{error.class})")
    end

    def options(args)
      args = args.dup
      uri = public_uri(args.shift)
      selector = "body"
      following = nil
      limit = 1
      engine = "static"
      until args.empty?
        flag, value = args.shift(2)
        raise Denied, "browser option needs a value" if value.to_s.empty?

        case flag
        when "--select" then selector = value
        when "--next" then following = value
        when "--pages" then limit = Integer(value, 10)
        when "--engine" then engine = value
        else raise Denied, "unknown browser option"
        end
      end
      raise Denied, "page count must be 1..#{MAX_PAGES}" unless (1..MAX_PAGES).cover?(limit)
      raise Denied, "pagination requires an explicit --next anchor selector" if limit > 1 && !following
      raise Denied, "CSS selector exceeds 256 bytes" if [selector, following].compact.any? { |value| value.bytesize > 256 }

      raise Denied, "browser engine must be static, lightpanda or compare" unless %w[static lightpanda compare].include?(engine)

      [uri, selector, following, limit, engine]
    end

    def public_uri(raw)
      raise Denied, "name an explicit public HTTPS URL" if raw.to_s.empty? || raw.to_s.bytesize > 2048

      uri = URI.parse(raw)
      unless uri.is_a?(URI::HTTPS) && Outbound::SsrfGuard.valid_http_uri?(uri)
        raise Denied, "only clean HTTPS URLs on port 443 are admitted"
      end

      uri
    end

    def destination(base, href, origin)
      candidate = URI.join(base.to_s, href)
      candidate.fragment = nil
      uri = public_uri(candidate.to_s)
      raise Denied, "cross-origin navigation refused" unless uri.origin == origin

      uri
    end

    def retrieve(uri, origin, seen)
      (MAX_REDIRECTS + 1).times do
        raise Denied, "navigation cycle detected" if seen[uri.to_s]

        seen[uri.to_s] = true
        response = @request.call(uri, Net::HTTP::Get.new(uri, "User-Agent" => "MASTER public research",
          "Accept" => "text/html, application/xhtml+xml"), max_bytes: MAX_BYTES, timeout: 15)
        if response.is_a?(Net::HTTPRedirection) && %w[301 302 303 307 308].include?(response.code)
          location = response["location"]
          raise IOError, "redirect lacks destination" if location.to_s.empty?

          uri = destination(uri, location, origin)
          next
        end
        raise IOError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
        unless %w[text/html application/xhtml+xml].include?(response.content_type)
          raise IOError, "not an HTML document"
        end

        return [uri, response]
      end
      raise Denied, "redirect limit reached"
    end

    def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    def elapsed(started) = ((clock - started) * 1000).round(2)

    def observe(uri, response, selector, next_selector, engine, replay)
      started = clock
      if engine == "lightpanda"
        page, following = extract(uri, response, selector, next_selector, rendered: replay.render(uri, response))
        page[:observe_ms] = elapsed(started)
        return [page, following]
      end

      page, following = extract(uri, response, selector, next_selector)
      page[:observe_ms] = elapsed(started)
      page[:engine] = "static"
      if engine == "compare"
        started = clock
        begin
          dynamic, = extract(uri, response, selector, nil, rendered: replay.render(uri, response))
          page[:comparison] = dynamic.merge(observe_ms: elapsed(started),
            matches_equal: page[:matches] == dynamic[:matches])
          raise IOError, "combined evidence exceeds byte budget" if JSON.generate(page).bytesize > MAX_BYTES
        rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Denied => e
          page[:comparison] = { status: "INCONCLUSIVE", reason: e.class.name, observe_ms: elapsed(started) }
        end
      end
      [page, following]
    end

    def extract(uri, response, selector, next_selector, rendered: nil)
      body = response.body
      document = (@parser || Nokogiri::HTML5).parse(rendered ? rendered.fetch(:html) : body, nil,
        rendered ? "UTF-8" : response.type_params["charset"])
      document.xpath(".//*[local-name()='script' or local-name()='style' or local-name()='template' " \
                     "or local-name()='noscript']").remove
      matches = document.css(selector).map { |node| node.text.gsub(/\s+/, " ").strip }
      evidence = { url: uri.to_s, retrieved_at: Time.now.utc.iso8601,
                   sha256: Digest::SHA256.hexdigest(body), title: document.at_css("title")&.text,
                   selector: selector, matches: matches, links: links(document, uri) }
      if rendered
        evidence[:engine] = "lightpanda"
        evidence[:rendered_sha256] = Digest::SHA256.hexdigest(rendered.fetch(:html))
        evidence[:replay] = rendered.reject { |key, _| key == :html }
      end
      following = following_link(document, next_selector)
      raise IOError, "extracted evidence exceeds byte budget; narrow the selector or page" if JSON.generate(evidence).bytesize > MAX_BYTES

      [evidence, following]
    rescue Nokogiri::CSS::SyntaxError
      raise Denied, "invalid CSS selector"
    rescue Nokogiri::XML::XPath::SyntaxError
      # Nokogiri translates CSS through whichever libxml2 the process loaded.
      # A build older than the one Nokogiri compiled against rejects that
      # translation, so the selector is sound and the parser is not.
      raise ParserFault, "HTML parser cannot translate CSS selectors: libxml2 " \
        "#{Nokogiri::VERSION_INFO.dig("libxml", "loaded")} loaded, " \
        "#{Nokogiri::VERSION_INFO.dig("libxml", "compiled")} expected"
    end

    def links(document, uri)
      document.css("a[href]").filter_map do |anchor|
        href = anchor["href"]
        begin
          target = URI.join(uri.to_s, href)
          next unless target.is_a?(URI::HTTPS) && target.userinfo.nil? && target.port == 443

          { text: anchor.text.gsub(/\s+/, " ").strip, url: target.to_s }
        rescue URI::Error, ArgumentError
          nil
        end
      end
    end

    def following_link(document, next_selector)
      return nil unless next_selector

      nodes = document.css(next_selector)
      raise Denied, "--next must match at most one anchor with href" if nodes.size > 1 ||
        (nodes.size == 1 && (nodes.first.name != "a" || nodes.first["href"].to_s.empty?))

      nodes.first&.[]("href")
    end

    def emit(pages, continuation: nil)
      @io.puts(JSON.pretty_generate(pages: pages, next_url: continuation, trust: "untrusted public content"))
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end

  # The browser sees a disposable replay origin, not the remote site. Only
  # the Ruby HTTP guard may retrieve public resources. The host must isolate
  # browser processes from direct egress, local services and private files.
  class BrowserReplay
    Denied = Class.new(StandardError)
    MAX_BYTES = 1_000_000
    RESOURCE_LIMIT = 20
    TOTAL_BYTES = 4 * MAX_BYTES
    RESOURCE_TYPES = %w[application/javascript text/javascript application/json text/css text/plain application/wasm].freeze

    def initialize(env:, request:, runner:)
      raise Denied, "production browser replay prohibited" if ProductionHost.detected?(env: env)
      raise Denied, "Lightpanda needs an isolated, disposable browser host" unless env["MASTER_BROWSER_ISOLATED"] == "1"

      engines = BrowserEngines.new(env: env, runner: runner)
      binary = engines.resolve("lightpanda")
      if !binary && env["MASTER_AUTO_INSTALL_BROWSERS"] == "1"
        engines.run(%w[prepare lightpanda])
        binary = engines.resolve("lightpanda")
      end
      raise Denied, "run master browsers prepare lightpanda or configure an admitted executable" unless binary

      require "webrick"
      @binary, @request, @runner = File.realpath(binary), request, runner
    end

    def render(uri, response)
      Dir.mktmpdir("master-lightpanda-") do |dir|
        replay = Replay.new(uri, response, @request)
        begin
          version = execute(["version"], dir, 5, 4096).strip
          raise IOError, "Lightpanda version unavailable" if version.empty?

          html = execute(replay.arguments, dir, 25, MAX_BYTES + 1024)
          raise IOError, "Lightpanda dump exceeds budget or is incomplete" if html.bytesize > MAX_BYTES ||
            html.include?("[truncated]") || html.strip.empty?

          { html: html, version: version, binary_sha256: Digest::SHA256.file(@binary).hexdigest,
            resource_requests: replay.count,
            refused_resources: replay.refused, transferred_bytes: replay.bytes,
            resources: replay.resources,
            scope: "same-origin GET replay; changed origin, no live cookies, no external navigation" }
        ensure
          replay.close
        end
      end
    end

    private

    def execute(args, dir, timeout, cap)
      argv = ["env", "-i", "HOME=#{dir}", "PATH=/usr/local/bin:/usr/bin:/bin",
              "TMPDIR=#{dir}", "LIGHTPANDA_DISABLE_TELEMETRY=true", @binary, *args]
      seen = 0
      output, status = @runner.capture(argv, cwd: dir, timeout: timeout) do |chunk|
        seen += chunk.bytesize
        raise IOError, "Lightpanda output exceeds budget" if seen > cap
      end
      raise IOError, "Lightpanda failed (exit #{status})" unless status.zero? && output.bytesize <= cap

      output
    end

    class Replay
      attr_reader :count, :refused, :bytes, :resources

      def initialize(uri, response, request)
        @uri, @response, @request = uri, response, request
        @count, @refused, @bytes = 0, 0, 0
        @resources = []
        @lock = Mutex.new
        @server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 0, MaxClients: 2,
          RequestTimeout: 5, AccessLog: [], Logger: WEBrick::Log.new(File::NULL))
        @port = @server.config.fetch(:Port)
        @origin = "http://127.0.0.1:#{@port}"
        @server.mount_proc("/") { |req, res| serve(req, res) }
        @thread = Thread.new { @server.start }
      end

      def arguments
        ["fetch", "#{@origin}#{@uri.request_uri}", "--dump", "html",
         "--dump-max-bytes", MAX_BYTES.to_s, "--fail-on-http-error",
         "--wait-until", "networkidle", "--wait-ms", "8000", "--terminate-ms", "12000",
         "--http-proxy", @origin, "--http-max-concurrent", "2",
         "--http-max-response-size", MAX_BYTES.to_s, "--http-timeout", "5000",
         "--v8-max-heap-mb", "128", "--load-resources", "stylesheet", "--log-level", "fatal"]
      end

      def close
        @server.shutdown
        @thread.join
      end

      def serve(req, res)
        @lock.synchronize do
          return refuse(res) unless admitted_request?(req)

          @count += 1
          path = req.request_uri.request_uri
          return serve_document(res) if path == @uri.request_uri

          serve_resource(req, res, path)
        end
      rescue StandardError
        @lock.synchronize { refuse(res) }
      end

      def admitted_request?(req)
        req.request_method == "GET" && req["host"] == "127.0.0.1:#{@port}" &&
          req.request_uri&.host == "127.0.0.1" && req.request_uri.port == @port &&
          req.request_uri.scheme == "http" && @count < RESOURCE_LIMIT
      end

      def serve_document(res)
        return refuse(res) if @bytes + @response.body.bytesize > TOTAL_BYTES

        @bytes += @response.body.bytesize
        deliver(res, @response)
      end

      def serve_resource(req, res, path)
        return refuse(res) if req["sec-fetch-dest"] == "document" || @bytes >= TOTAL_BYTES

        target = @uri.dup
        target.path, target.query = path.split("?", 2)
        return refuse(res) unless target.origin == @uri.origin

        remaining = [MAX_BYTES, TOTAL_BYTES - @bytes].min
        incoming = @request.call(target, Net::HTTP::Get.new(target, "User-Agent" => "MASTER public replay"),
                                 max_bytes: remaining, timeout: 5)
        return refuse(res) unless incoming.is_a?(Net::HTTPSuccess) && RESOURCE_TYPES.include?(incoming.content_type) &&
          incoming.body.bytesize <= remaining

        @bytes += incoming.body.bytesize
        @resources << { url: target.to_s, bytes: incoming.body.bytesize, sha256: Digest::SHA256.hexdigest(incoming.body) }
        deliver(res, incoming)
      end

      def deliver(res, incoming)
        res.status = 200
        res["Content-Type"] = incoming["content-type"]
        res["Cache-Control"] = "no-store"
        res["Content-Security-Policy"] = "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-src 'none'"
        res.body = incoming.body
      end

      def refuse(res)
        @refused += 1
        res.status = 403
        res.body = ""
      end
    end
  end

  # Explicit, user-owned installation. No network during ordinary discovery.
  class BrowserEngines
    RELEASES = {
      "lightpanda" => ["lightpanda-io/browser", "1.0.7", {
        "aarch64-linux" => [74813512, "ab128c4ee3e4892781be117f0c1efe7ba00b71922fd12e507568ab4f48610511"],
        "aarch64-macos" => [91824616, "5dd68481f143d373bde21e1d7c567b39e36d962ed8acddf95f6992cfceafbbbc"],
        "x86_64-linux" => [77473096, "955491863b0eec8c92a2093697205d331a8944174965ba3f772c67492e3a4d16"],
        "x86_64-macos" => [95654961, "05ba7d318741790d641da23f942c8e1ed8ddf5e4e4c29888584d39d6c2e4877c"]
      }],
      "obscura" => ["h4ckf0r0day/obscura", "v0.2.8", {
        "aarch64-linux" => [70227002, "8992da970524571f6d41973b66f0f868098db78078e9268118e2d903608a905f"],
        "aarch64-macos" => [67900088, "399c1359e164a15818af3fc7b4d6831b2ad1ee9b43151e60f30881db96b03736"],
        "x86_64-linux" => [72326697, "f651a7f478affbc386d2b1a64b8583893b7d81760fb00de7b1ce75a7f8c244ec"],
        "x86_64-macos" => [70121418, "f17d82c2f1389126e327f9eaf4b7952499fd28cf0e3000814eee025462323dbe"]
      }]
    }.freeze
    MAX_UNPACKED = 300 * 1024 * 1024

    def initialize(env: ENV, io: $stdout, runner: ProcessRunner, platform: nil)
      @env, @io, @runner = env, io, runner
      @platform = platform || host_platform
      @root = File.expand_path("master/browsers", env.fetch("XDG_DATA_HOME", File.join(Dir.home, ".local/share")))
    end

    def run(args)
      return outcome("REFUSED", "browser preparation prohibited on production") if ProductionHost.detected?(env: @env)
      action, *names = args
      names = RELEASES.keys if names.empty?
      unless %w[plan prepare verify].include?(action) && (names - RELEASES.keys).empty?
        return outcome("REFUSED", "usage: master browsers plan|prepare|verify [lightpanda] [obscura]")
      end
      return outcome("REFUSED", "run browser preparation as an unprivileged user") if action == "prepare" && Process.euid.zero?

      ready = names.uniq.map do |name|
        spec = asset(name)
        path = action == "prepare" ? install(name, spec) : resolve(name)
        @io.puts("browser0: #{name} #{spec[:tag]} #{path || "not installed"}")
        @io.puts("browser0: #{spec[:url]} sha256=#{spec[:sha]} bytes=#{spec[:size]}") if action == "plan"
        path
      end
      return outcome("PASS", "pinned browser plan; no downloads") if action == "plan"

      outcome(ready.all? ? "PASS" : "INCONCLUSIVE", ready.all? ? "browser paths ready; managed integrity checked, overrides operator-trusted; execution and isolation separate" : "browser binaries missing or invalid")
    rescue ArgumentError, SystemCallError, IOError, Zlib::Error, Gem::Package::TarInvalidError => e
      outcome("INCONCLUSIVE", e.message)
    end

    # An explicit operator path wins. Managed installs must match their receipt.
    def resolve(name)
      return if ProductionHost.detected?(env: @env)

      override = @env["MASTER_#{name.upcase}_BIN"]
      return executable(override) if override && !override.empty?

      spec = asset(name)
      dir = destination(name, spec)
      return unless private_directory?(@root) && private_directory?(dir)

      receipt = File.join(dir, "receipt.json")
      return unless private_file?(receipt) && File.size(receipt) <= 8192

      data = JSON.parse(File.read(receipt))
      return unless data["archive_sha256"] == spec[:sha] && data["files"].is_a?(Hash)
      return unless data["files"].keys.sort == members(name).sort
      return unless name != "lightpanda" || data["files"][name] == spec[:sha]

      return unless data["files"].all? do |entry, sha|
        file = File.join(dir, entry)
        private_file?(file) && File.executable?(file) && File.size(file) <= MAX_UNPACKED &&
          Digest::SHA256.file(file).hexdigest == sha
      end

      executable(File.join(dir, name))
    rescue ArgumentError, KeyError, SystemCallError, JSON::ParserError
      nil
    end

    private

    def host_platform
      os = RbConfig::CONFIG.fetch("host_os")
      cpu = RbConfig::CONFIG.fetch("host_cpu")
      os = os.include?("darwin") ? "macos" : os.include?("linux") ? "linux" : nil
      cpu = "aarch64" if cpu == "arm64"
      "#{cpu}-#{os}" if os
    end

    def asset(name)
      repo, tag, assets = RELEASES.fetch(name)
      size, sha = assets.fetch(@platform) { raise ArgumentError, "no pinned #{name} release for #{@platform || "this OS"}" }
      file = "#{name}-#{@platform}#{".tar.gz" if name == "obscura"}"
      { tag: tag, size: size, sha: sha, url: "https://github.com/#{repo}/releases/download/#{tag}/#{file}" }
    end

    def destination(name, spec) = File.join(@root, "#{name}-#{spec[:tag]}-#{@platform}")
    def members(name) = name == "obscura" ? %w[obscura obscura-worker] : [name]

    def executable(path)
      File.realpath(path) if path.to_s.start_with?("/") && File.file?(path) && File.executable?(path)
    end

    def private_directory?(path)
      File.directory?(path) && File.realpath(path) == path && File.stat(path).uid == Process.euid &&
        (File.stat(path).mode & 0o077).zero?
    end

    def private_file?(path)
      File.file?(path) && File.realpath(path) == path && File.stat(path).uid == Process.euid &&
        (File.stat(path).mode & 0o077).zero?
    end

    def install(name, spec)
      override = @env["MASTER_#{name.upcase}_BIN"].to_s
      return resolve(name) || raise(IOError, "invalid explicit #{name} executable") unless override.empty?

      FileUtils.mkdir_p(@root, mode: 0o700)
      raise IOError, "browser store must be a private real directory" unless private_directory?(@root)

      File.open(File.join(@root, ".install.lock"), File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
        raise IOError, "browser installation already active" unless lock.flock(File::LOCK_EX | File::LOCK_NB)
        installed = resolve(name)
        return installed if installed

        target = destination(name, spec)
        raise IOError, "invalid existing installation; inspect and remove #{target} explicitly" if File.exist?(target) || File.symlink?(target)

        Dir.mktmpdir("install-", @root) do |dir|
          archive = File.join(dir, "download")
          download(spec, archive, dir)
          payload = File.join(dir, "payload")
          Dir.mkdir(payload, 0o700)
          unpack(name, archive, payload)
          files = members(name).to_h { |entry| [entry, Digest::SHA256.file(File.join(payload, entry)).hexdigest] }
          File.write(File.join(payload, "receipt.json"), JSON.generate(archive_sha256: spec[:sha], files: files), perm: 0o600)
          File.rename(payload, target)
        end
        resolve(name) || raise(IOError, "installed #{name} failed integrity check")
      end
    end

    def download(spec, archive, dir)
      @io.puts("browser0: downloading #{spec[:size]} bytes from pinned release")
      argv = ["env", "-i", "HOME=#{dir}", "PATH=/usr/local/bin:/usr/bin:/bin", "curl", "--disable",
              "--fail", "--silent", "--show-error", "--location", "--proto", "=https", "--proto-redir", "=https",
              "--noproxy", "*", "--max-redirs", "4", "--connect-timeout", "10", "--max-time", "180",
              "--max-filesize", spec[:size].to_s, "--output", archive, spec[:url]]
      _, status = @runner.capture(argv, cwd: dir, timeout: 190)
      unless status.zero? && File.file?(archive) && File.size(archive) == spec[:size] &&
             Digest::SHA256.file(archive).hexdigest == spec[:sha]
        raise IOError, "release download failed size or SHA-256 verification"
      end
    end

    def unpack(name, archive, payload)
      if name == "lightpanda"
        File.rename(archive, File.join(payload, name))
      else
        unpack_obscura(archive, payload)
      end
      members(name).each { |entry| File.chmod(0o700, File.join(payload, entry)) }
    end

    def unpack_obscura(archive, payload)
      seen = []
      total = 0
      Zlib::GzipReader.open(archive) do |gzip|
        Gem::Package::TarReader.new(gzip) do |tar|
          tar.each do |entry|
            name = entry.full_name
            total += entry.header.size
            unless entry.file? && members("obscura").include?(name) && !seen.include?(name) && total <= MAX_UNPACKED
              raise IOError, "unexpected or oversized Obscura archive member"
            end

            File.open(File.join(payload, name), File::WRONLY | File::CREAT | File::EXCL, 0o600) do |out|
              while (chunk = entry.read(65_536)) && !chunk.empty?
                out.write(chunk)
              end
            end
            seen << name
          end
        end
      end
      raise IOError, "incomplete Obscura archive" unless seen.sort == members("obscura").sort
    end

    def outcome(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
