#!/usr/bin/env ruby
# frozen_string_literal: true

# A read-only local readiness report. This deliberately does not render,
# upload, train, fetch model schemas, change consent, or rewrite Git history.

require "json"
require "yaml"
require "date"
require "optparse"
require "rubygems/version"
require_relative "output_paths"
require_relative "subprocess"
require_relative "../lora/validate"
require_relative "client"

module Studio
  class Doctor
    MINIMUM_RUBY = Gem::Version.new("3.2.0").freeze
    ROOT_OWNERS = %w[dilla lora postpro replicate].freeze

    STUDIO_ROOT = File.expand_path("..", __dir__).freeze

    REQUIRED_FILES = %w[
      replicate/README.md replicate/Rakefile replicate/bin/studio replicate/doctor.rb
      replicate/api.rb replicate/interactive.rb replicate/output_paths.rb replicate/particle_logo.rb replicate/promo.rb
      replicate/subprocess.rb replicate/test_runner.rb replicate/agent-guidance/claude/settings.json
      dilla/README.md dilla/dilla.rb dilla/lib/reference_analyzer.rb
      postpro/README.md postpro/postpro.rb postpro/video.yml
      lora/consent.rb lora/consent.example.yml lora/validate.rb lora/migrate_local.rb lora/lora.rb
      lora/photograph.rb lora/idea_picture.rb lora/selfie_series.rb
      lora/selfies_gallery.rb lora/generate_selfies.rb replicate/client.rb replicate/models.yml
      dilla/analog_core.rb dilla/rg69/rg69.html
      lora/selfies/selfies.html lora/selfies/selfies.css lora/selfies/selfies.js
      lora/vendor/swiper/swiper-bundle.min.js lora/vendor/swiper/swiper-bundle.min.css
      dilla/vendor/tone/Tone.min.js
    ].freeze

    OPTIONAL_EXECUTABLES = %w[ffmpeg ffprobe node zip yt-dlp fluidsynth].freeze

    PRIVATE_SUBJECT_PATH = %r{
      \ASTUDIO/lora/[^/]+/
      (?:
        (?:sources|references|evidence|weights|out|retouched|dataset(?:_[^/]*)?)(?:/|\z)
        |
        (?:consent\.yml|subject\.env|ledger\.jsonl)\z
      )
    }x.freeze
    PRIVATE_SUBJECT_MEDIA_PATH = %r{\ASTUDIO/lora/[^/]+/[^/]+\.(?:jpg|jpeg|png|webp|gif|mp4|mov|webm|wav|mp3|zip|safetensors|ckpt|pt|pth)\z}i
    PRIVATE_RENDER_PATH = %r{\ASTUDIO/lora/[^/]+_(?:selfie|film)_}
    PRIVATE_POSTPRO_SOURCE = %r{\ASTUDIO/postpro/IMG_}
    PRIVATE_LEGACY_SUBJECT_PATH = %r{\ASTUDIO/replicate/lora/.*/(?:sources|dataset|weights|out)(?:/|\z)}
    PRIVATE_MEDIA_EXTENSIONS = %w[jpg jpeg png webp gif mp4 mov webm wav mp3 zip safetensors ckpt pt pth].freeze
    PRIVATE_MEDIA_PATHSPECS = PRIVATE_MEDIA_EXTENSIONS.map { |extension| ":(glob)STUDIO/lora/**/*.#{extension}" }.freeze

    PRIVATE_PATHSPECS = %w[
      :(glob)STUDIO/lora/*/sources/**
      :(glob)STUDIO/lora/*/references/**
      :(glob)STUDIO/lora/*/evidence/**
      :(glob)STUDIO/lora/*/weights/**
      :(glob)STUDIO/lora/*/out/**
      :(glob)STUDIO/lora/*/retouched/**
      :(glob)STUDIO/lora/*/dataset/**
      :(glob)STUDIO/lora/*/dataset_*/**
      :(glob)STUDIO/lora/*/consent.yml
      :(glob)STUDIO/lora/*/subject.env
      :(glob)STUDIO/lora/*/ledger.jsonl
      :(glob)STUDIO/lora/*_selfie_*
      :(glob)STUDIO/lora/*_film_*
      :(glob)STUDIO/postpro/IMG_*
      :(glob)STUDIO/replicate/lora/**/sources/**
      :(glob)STUDIO/replicate/lora/**/dataset/**
      :(glob)STUDIO/replicate/lora/**/weights/**
      :(glob)STUDIO/replicate/lora/**/out/**
    ].concat(PRIVATE_MEDIA_PATHSPECS).freeze

    def self.ruby_supported?(version)
      Gem::Version.new(version.to_s) >= MINIMUM_RUBY
    rescue ArgumentError
      false
    end

    def self.ready?(checks)
      checks.none? { |check| %w[FAIL BLOCKED INCONCLUSIVE].include?(check.fetch("state")) }
    end

    def self.root_layout(root = STUDIO_ROOT)
      expected = ROOT_OWNERS.sort
      entries = Dir.children(root).sort
      invalid = ROOT_OWNERS.reject do |owner|
        path = File.join(root, owner)
        File.directory?(path) && !File.symlink?(path)
      end
      valid = entries == expected && invalid.empty?
      detail = if valid
                 "Exactly four real owners are present: #{expected.join(', ')}"
               else
                 "Expected exactly #{expected.join(', ')}; found #{entries.join(', ')}"
               end
      [valid, detail]
    rescue SystemCallError => error
      [false, "Cannot inspect STUDIO root: #{error.class}"]
    end

    def initialize(root: STUDIO_ROOT, ruby_version: RUBY_VERSION)
      @root = File.expand_path(root)
      @repository_root = File.expand_path("..", @root)
      @ruby_version = ruby_version.to_s
    end

    def report
      checks = []
      add(checks, "ruby", self.class.ruby_supported?(@ruby_version) ? "PASS" : "FAIL",
          "Ruby #{@ruby_version}; minimum supported version is #{MINIMUM_RUBY}")

      layout_ok, layout_detail = self.class.root_layout(@root)
      add(checks, "root_boundary", layout_ok ? "PASS" : "FAIL", layout_detail)

      missing = REQUIRED_FILES.reject { |path| File.file?(File.join(@root, path)) }
      add(checks, "entrypoints", missing.empty? ? "PASS" : "FAIL",
          missing.empty? ? "#{REQUIRED_FILES.length} required files are present" :
            "Missing required files: #{missing.join(', ')}")

      video_pricing_window_check(checks)

      begin
        render_path = OutputPaths.render_directory
        safe = render_path.start_with?(File::SEPARATOR) && !OutputPaths.inside_repository?(render_path)
        add(checks, "output_path", safe ? "PASS" : "FAIL",
            safe ? "Render directory is absolute and outside the checkout" :
              "Render directory must be absolute and outside the checkout")
      rescue StandardError => error
        add(checks, "output_path", "FAIL", "#{error.class}: #{error.message}")
      end

      provider_credential_check(checks)

      begin
        profile_report = Lora::Validator.new(root: File.join(@root, "lora")).validate_all
        invalid = profile_report.fetch("subjects").count { |subject| subject.fetch("state") != "PASS" }
        not_training_ready = profile_report.fetch("subjects").count { |subject| !subject.fetch("training_ready") }
        state = invalid.zero? ? "PASS" : "FAIL"
        detail = "#{profile_report.fetch('subject_count')} profile(s) inspected; " \
                 "#{invalid} structural failure(s); #{not_training_ready} not approved for training"
        add(checks, "lora_profiles", state, detail)
      rescue StandardError => error
        add(checks, "lora_profiles", "FAIL", "#{error.class}: #{error.message}")
      end

      private_media_check(checks)

      OPTIONAL_EXECUTABLES.each do |name|
        available = Subprocess.on_path?(name)
        add(checks, "executable:#{name}", available ? "AVAILABLE" : "OPTIONAL_MISSING",
            available ? "#{name} is on PATH" : "#{name} is optional and not on PATH")
      end

      {
        "schema" => "studio.doctor.v1",
        "read_only" => true,
        "provider_calls" => 0,
        "ready" => self.class.ready?(checks),
        "checks" => checks
      }
    end

    def self.run(argv)
      options = { json: false }
      OptionParser.new do |parser|
        parser.banner = "usage: STUDIO/replicate/bin/studio doctor [--json]"
        parser.on("--json", "print the machine-readable readiness report") { options[:json] = true }
      end.parse!(argv)

      report = new.report
      if options[:json]
        puts JSON.pretty_generate(report)
      else
        puts "STUDIO doctor — #{report.fetch('ready') ? 'READY' : 'BLOCKED'}"
        report.fetch("checks").each do |check|
          puts format("%-17s %-15s %s", check.fetch("state"), check.fetch("id"), check.fetch("detail"))
        end
        puts "provider_calls: 0 (read-only)"
      end
      report.fetch("ready") ? 0 : 2
    rescue OptionParser::ParseError => error
      warn "studio doctor: #{error.message}"
      64
    end

    private

    def add(checks, id, state, detail)
      checks << { "id" => id, "state" => state, "detail" => detail }
    end

    def provider_credential_check(checks, paths: [ReplicateClient::CONFIG_PATH, File.expand_path("~/.config/master/env")])
      unsafe = paths.any? do |path|
        (File.exist?(path) || File.symlink?(path)) && !ReplicateClient.private_token_file?(path)
      end
      if unsafe
        add(checks, "provider_credentials", "FAIL",
            "A provider credential file has unsafe ownership, link count or permissions")
        return
      end

      available = !ReplicateClient.load_token.to_s.strip.empty?
      add(checks, "provider_credentials", available ? "PASS" : "INCONCLUSIVE",
          available ? "A private Replicate credential is available; its value is hidden" :
            "No usable Replicate credential is configured; provider readiness is inconclusive")
    rescue StandardError => error
      add(checks, "provider_credentials", "INCONCLUSIVE",
          "Provider credential readiness could not be inspected: #{error.class}")
    end

    def private_media_check(checks)
      index_output, index_error, index_status = Subprocess.capture3(
        "git", "-C", @repository_root, "ls-files", "-z",
        timeout: 10
      )
      if index_status.success?
        indexed = index_output.split("\0").count { |path| private_path?(path) }
        add(checks, "private_subject_index", indexed.zero? ? "PASS" : "BLOCKED",
            indexed.zero? ? "No subject-private paths are tracked in the current index" :
              "#{indexed} subject-private path(s) are tracked in the current index")
      else
        add(checks, "private_subject_index", "INCONCLUSIVE",
            "Git index could not be inspected; #{index_error.to_s.lines.last.to_s.strip}")
      end

      shallow_output, shallow_error, shallow_status = Subprocess.capture3(
        "git", "-C", @repository_root, "rev-parse", "--is-shallow-repository",
        timeout: 10
      )
      unless shallow_status.success? && shallow_output.strip == "false"
        detail = if shallow_status.success? && shallow_output.strip == "true"
                   "Local repository is shallow; reachable Git history is incomplete"
                 else
                   "Shallow-repository status could not be verified; #{shallow_error.to_s.lines.last.to_s.strip}"
                 end
        add(checks, "private_subject_history", "INCONCLUSIVE", detail)
        return
      end

      history_output, history_error, history_status = Subprocess.capture3(
        "git", "-C", @repository_root, "log", "--all", "--format=", "--name-only", "--",
        *PRIVATE_PATHSPECS,
        timeout: 45
      )
      if history_status.success?
        historical = history_output.lines.map(&:strip).reject(&:empty?).uniq
        add(checks, "private_subject_history", historical.empty? ? "PASS" : "BLOCKED",
            historical.empty? ?
              "No subject-private paths found in reachable local branches or tags; other clones and remote mirrors are not assessed" :
              "#{historical.length} subject-private path(s) remain in reachable local Git history; other clones and remote mirrors are not assessed")
      else
        add(checks, "private_subject_history", "INCONCLUSIVE",
            "Reachable local Git history could not be inspected; #{history_error.to_s.lines.last.to_s.strip}")
      end
    rescue StandardError => error
      add(checks, "private_subject_history", "INCONCLUSIVE",
          "Private-media history could not be inspected: #{error.class}: #{error.message}")
    end


    # Read-only: surface catalogue promotional windows that affect spend estimates.
    # Does not call Replicate. After promotion_until, Models.video_cost_usd already
    # uses list rates; this check only makes the approaching cliff visible.
    PROMO_WARN_WITHIN_DAYS = 21

    def video_pricing_window_check(checks)
      path = File.join(@root, "replicate", "models.yml")
      unless File.file?(path)
        add(checks, "video_pricing_window", "FAIL", "replicate/models.yml is missing")
        return
      end

      begin
        data = YAML.safe_load(File.read(path), permitted_classes: [Date], aliases: true)
      rescue StandardError => error
        add(checks, "video_pricing_window", "FAIL", "Could not parse models.yml: #{error.class}: #{error.message}")
        return
      end

      catalogue = data.is_a?(Hash) ? data : {}
      film = catalogue["image_to_video"] || catalogue[:image_to_video] || {}
      unless film.is_a?(Hash)
        add(checks, "video_pricing_window", "INCONCLUSIVE", "image_to_video catalogue is not a mapping")
        return
      end

      windows = []
      film.each do |engine, spec|
        next unless spec.is_a?(Hash)
        pricing = spec["pricing"] || spec[:pricing]
        next unless pricing.is_a?(Hash)
        raw = pricing["promotion_until"] || pricing[:promotion_until]
        next if raw.nil? || raw.to_s.strip.empty?
        begin
          until_date = Date.parse(raw.to_s)
        rescue ArgumentError, TypeError
          windows << "#{engine}: unparseable promotion_until=#{raw.inspect}"
          next
        end
        days = (until_date - Date.today).to_i
        windows << { engine: engine.to_s, until: until_date, days: days }
      end

      if windows.empty?
        add(checks, "video_pricing_window", "PASS", "No promotional pricing windows declared in image_to_video")
        return
      end

      bad = windows.select { |w| w.is_a?(String) }
      if bad.any?
        add(checks, "video_pricing_window", "FAIL", bad.join("; "))
        return
      end

      expired = windows.select { |w| w[:days] < 0 }
      soon = windows.select { |w| w[:days].between?(0, PROMO_WARN_WITHIN_DAYS) }
      active = windows.select { |w| w[:days] > PROMO_WARN_WITHIN_DAYS }

      detail_parts = []
      detail_parts << "expired: #{expired.map { |w| "#{w[:engine]}(until #{w[:until]})" }.join(', ')}" if expired.any?
      detail_parts << "ending within #{PROMO_WARN_WITHIN_DAYS}d: #{soon.map { |w| "#{w[:engine]}(#{w[:days]}d)" }.join(', ')}" if soon.any?
      detail_parts << "active: #{active.map { |w| "#{w[:engine]}(until #{w[:until]})" }.join(', ')}" if active.any?

      state = if expired.any? || soon.any?
                "WARN"
              else
                "PASS"
              end
      add(checks, "video_pricing_window", state, detail_parts.join("; "))
    end

    def private_path?(path)
      path.match?(PRIVATE_SUBJECT_PATH) ||
        path.match?(PRIVATE_SUBJECT_MEDIA_PATH) ||
        path.match?(PRIVATE_RENDER_PATH) ||
        path.match?(PRIVATE_POSTPRO_SOURCE) ||
        path.match?(PRIVATE_LEGACY_SUBJECT_PATH)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  exit Studio::Doctor.run(ARGV)
end
