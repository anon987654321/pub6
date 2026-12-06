# frozen_string_literal: true

require "base64"
require "digest"
require "tmpdir"
require "uri"
require "fileutils"

module Master
  # Static pages and direct PNG observations. Browser execution is opt-in on a network-isolated
  # development host. A proxy flag is not a substitute for OS isolation.
  class Perception
    VIEWPORTS = [[1280, 800], [390, 844]].freeze
    FACE_FILES = %w[MASTER/web/index.html MASTER/web/particles.js MASTER/web/speech.js].freeze
    SURFACE = /\.(?:html?|erb|haml|slim|css|scss|sass|svg|pdf|png|jpe?g|webp|wav|mp3|ogg|flac|mp4|webm)\z/i

    def self.targets(files)
      files.select { |path| SURFACE.match?(path) || FACE_FILES.include?(path) }
    end

    def self.from_env(root:, ledger:, env:, log: Log)
      return nil unless env["MASTER_BROWSER_ISOLATED"] == "1"

      browser, spec = env.values_at("MASTER_CHROME_BIN", "MASTER_VISION_MODEL")
      return nil if browser.to_s.empty? || spec.to_s.empty?
      return nil unless browser.start_with?("/") && File.file?(browser) && File.executable?(browser)

      model = Provider.from_env(env.to_h.merge("MASTER_MODEL" => spec), local_only: true)
      return nil unless model&.local_repair?(env)

      new(root: root, ledger: ledger, browser: browser, model: model, log: log)
    rescue Provider::Error => e
      log.out("view", e.message)
      nil
    end

    def initialize(root:, ledger:, browser:, model:, log: Log, runner: ProcessRunner)
      @root = File.realpath(root)
      @ledger = ledger
      @browser = browser
      @model = model
      @log = log
      @runner = runner
    end

    # A face has one entry page and two owned scripts. Other static pages
    # are reviewed alone, not as a certificate for their whole application.
    def review_pages(files)
      targets = self.class.targets(files)
      pages = targets.grep(/\.html?\z/i)
      pages |= [FACE_FILES.first] if (targets & FACE_FILES).any?
      reviews = pages.to_h { |page| [page, review(page)] }
      targets.grep(/\.png\z/i).each { |path| reviews[path] = review_photograph(path) }
      reviews
    end

    def unresolved(files, reviews)
      self.class.targets(files).reject do |path|
        page = FACE_FILES.include?(path) ? FACE_FILES.first : path
        # Only the known face has a complete owned-input mapping. Other pages
        # can supply useful observations but cannot clear the release gate.
        page == FACE_FILES.first && reviews[page]&.fetch(:status) == "PASS"
      end
    end

    private

    def inputs(page)
      files = page == FACE_FILES.first ? FACE_FILES : [page]
      files.to_h do |path|
        full = File.expand_path(path, @root)
        raise ArgumentError, "render input escapes root" unless full.start_with?("#{@root}/")
        raise ArgumentError, "unsafe or missing render input: #{path}" unless File.file?(full) &&
          File.realpath(full) == full

        [path, File.binread(full)]
      end
    end

    def fingerprint(files)
      Digest::SHA256.hexdigest(JSON.generate(files.transform_values { |bytes| Digest::SHA256.hexdigest(bytes) }))
    end

    def review(page)
      files = inputs(page)
      before = fingerprint(files)
      reviews = Dir.mktmpdir("master-view-") do |dir|
        files.each do |path, bytes|
          File.binwrite(File.join(dir, File.basename(path)), bytes)
        end
        VIEWPORTS.map { |width, height| capture_review(dir, page, width, height) }
      end
      raise ArgumentError, "render inputs changed during review" unless fingerprint(inputs(page)) == before

      status = page == FACE_FILES.first && reviews.all? { |r| r.fetch(:status) == "PASS" } ? "PASS" : "INCONCLUSIVE"
      evidence = { status: status, model: @model.label, views: reviews }
      @ledger.record(tool: "perceptual_review", target: page, ok: status == "PASS",
                     before: before, output: JSON.generate(evidence))
      @log.out("view", "#{page}: #{status} (#{@model.label})")
      evidence
    rescue ArgumentError, SystemCallError, Provider::Error => e
      @ledger.record(tool: "perceptual_review", target: page, ok: false, output: e.message)
      @log.out("view", "#{page}: #{e.message}")
      { status: "INCONCLUSIVE", reason: e.message }
    end

    # Direct observations cannot establish consent, likeness or documentary truth.
    # Keep the release gate unresolved until independent evidence exists.
    def review_photograph(path)
      files = inputs(path)
      bytes = files.fetch(path)
      before = fingerprint(files)
      dimensions = bytes.byteslice(16, 8)&.unpack("NN")
      unless bytes.start_with?("\x89PNG\r\n\x1a\n".b) && bytes.byteslice(12, 4) == "IHDR" &&
             dimensions&.size == 2 && dimensions.all?(&:positive?)
        raise ArgumentError, "invalid PNG photograph"
      end

      view = critique(bytes, path, dimensions, photograph: true)
      raise ArgumentError, "photograph changed during review" unless fingerprint(inputs(path)) == before

      evidence = { status: "INCONCLUSIVE", model: @model.label, photographic_observation: view,
                   reason: "identity, consent and independent editorial review not established" }
      @ledger.record(tool: "perceptual_review", target: path, ok: false,
                     before: before, output: JSON.generate(evidence))
      evidence
    rescue ArgumentError, SystemCallError, Provider::Error => e
      @ledger.record(tool: "perceptual_review", target: path, ok: false, output: e.message)
      { status: "INCONCLUSIVE", reason: e.message }
    end

    def capture_review(dir, page, width, height)
      png = File.join(dir, "view-#{width}.png")
      argv = [@browser, "--headless", "--disable-background-networking",
              "--disable-extensions", "--no-first-run", "--no-default-browser-check",
              "--proxy-server=http://127.0.0.1:1", "--proxy-bypass-list=<-loopback>",
              "--user-data-dir=#{File.join(dir, "profile-#{width}")}",
              "--window-size=#{width},#{height}", "--force-device-scale-factor=1",
              "--virtual-time-budget=7000", "--screenshot=#{png}",
              "file://#{URI::DEFAULT_PARSER.escape(File.join(dir, File.basename(page)))}"]
      _, exit_code = @runner.capture(argv, cwd: dir, timeout: 45)
      raise ArgumentError, "browser capture failed at #{width}x#{height} (exit #{exit_code})" unless exit_code.zero? && File.file?(png)

      bytes = File.binread(png)
      expected = [width, height]
      raise ArgumentError, "invalid screenshot dimensions" unless bytes.start_with?("\x89PNG\r\n\x1a\n".b) && bytes.byteslice(12, 4) == "IHDR" && bytes.byteslice(16, 8)&.unpack("NN") == expected

      critique(bytes, page, expected)
    end

    def critique(bytes, page, viewport, photograph: false)
      task = if photograph
               "Review this actual photograph at #{viewport.join('x')}. Assess composition, gesture, light, " \
                 "tonal separation, skin texture where visible, and purposeful restraint. " \
                 "Distinguish intentional white backgrounds from lost subject highlights. " \
                 "Do not infer identity, consent, personality or unseen provenance. "
             else
               "Review this actual screenshot of #{page} at #{viewport.join('x')}. " \
                 "Assess visible hierarchy, alignment, clipping, contrast, legibility and interaction cues. " \
                 "Identify concrete visible observations and repairs. Do not infer unseen behavior. "
             end
      task += "Return JSON with status PASS or INCONCLUSIVE and a nonempty observations array of strings."
      reply = @model.chat(system: Constitution.load.system_prompt(full: false),
                          history: [{ role: :user, text: task, image_png: Base64.strict_encode64(bytes) }], tools: [])
      data = JSON.parse(reply.fetch(:text))
      observations = data.fetch("observations")
      valid = data.fetch("status") == "PASS" && observations.is_a?(Array) &&
              observations.any? && observations.all? { |entry| entry.is_a?(String) && !entry.strip.empty? } &&
              reply.fetch(:calls).empty?
      { status: valid ? "PASS" : "INCONCLUSIVE", viewport: viewport,
        sha256: Digest::SHA256.hexdigest(bytes), observations: observations }
    rescue JSON::ParserError, KeyError, TypeError
      raise Provider::Error, "invalid visual review response"
    end
  end
end
