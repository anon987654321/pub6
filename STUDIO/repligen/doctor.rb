#!/usr/bin/env ruby
# frozen_string_literal: true

# A read-only local readiness report. This deliberately does not render,
# upload, train, fetch model schemas, change consent, or rewrite Git history.

require "json"
require "optparse"
require "rubygems/version"
require_relative "output_paths"
require_relative "subprocess"
require_relative "../photo/selfie/validate"
require_relative "client"

module Studio
  class Doctor
    ROOT_OWNERS = %w[dilla photo repligen].freeze
    ROOT_FILES = %w[README.md].freeze

    STUDIO_ROOT = File.expand_path("..", __dir__).freeze

    REQUIRED_FILES = %w[
      repligen/README.md repligen/Rakefile repligen/bin/studio repligen/doctor.rb
      repligen/api.rb repligen/interactive.rb repligen/output_paths.rb repligen/particle_logo.rb repligen/promo.rb
      repligen/subprocess.rb repligen/test_runner.rb repligen/agent-guidance/claude/settings.json
      dilla/README.md dilla/dilla.rb dilla/lib/reference_analyzer.rb
      photo/postpro/README.md photo/postpro/postpro.rb photo/postpro/video.yml
      photo/selfie/consent.rb photo/selfie/config/consent.example.yml photo/selfie/validate.rb photo/selfie/migrate_local.rb photo/selfie/lora.rb
      photo/selfie/photograph.rb photo/selfie/idea_picture.rb photo/selfie/selfie_series.rb
      photo/selfie/selfies_gallery.rb photo/selfie/selfie.rb repligen/client.rb repligen/models.yml
      dilla/lib/analog_synth.rb dilla/dilla.html
      photo/selfie/selfies/selfies.html photo/selfie/selfies/selfies.css photo/selfie/selfies/selfies.js
      photo/selfie/vendor/swiper/swiper-bundle.min.js photo/selfie/vendor/swiper/swiper-bundle.min.css
      dilla/vendor/tone/Tone.min.js
    ].freeze

    OPTIONAL_EXECUTABLES = %w[ffmpeg ffprobe node zip yt-dlp fluidsynth].freeze

    PRIVATE_SUBJECT_PATH = %r{
      \ASTUDIO/photo/selfie/lora/[^/]+/
      (?:
        (?:sources|references|evidence|weights|out|retouched|dataset(?:_[^/]*)?)(?:/|\z)
        |
        (?:consent\.yml|subject\.env|ledger\.jsonl)\z
      )
    }x.freeze
    PRIVATE_SUBJECT_MEDIA_PATH = %r{\ASTUDIO/photo/selfie/lora/[^/]+/[^/]+\.(?:jpg|jpeg|png|webp|gif|mp4|mov|webm|wav|mp3|zip|safetensors|ckpt|pt|pth)\z}i
    PRIVATE_RENDER_PATH = %r{\ASTUDIO/photo/selfie/[^/]+_(?:selfie|film)_}
    PRIVATE_POSTPRO_SOURCE = %r{\ASTUDIO/photo/postpro/IMG_}
    # Finished renders of a consenting subject, kept local beside the tools.
    PRIVATE_FINALS_PATH = %r{\ASTUDIO/photo/(?:ragnhild|johann|wenche|merethe)/}
    # Recovered subject material awaiting installation is private too; its own
    # .gitignore keeps it local, and this check catches a forced add.
    PRIVATE_STAGING_PATH = %r{\ASTUDIO/__TMP_SOURCE/}
    PRIVATE_LEGACY_SUBJECT_PATH = %r{\ASTUDIO/repligen/lora/.*/(?:sources|dataset|weights|out)(?:/|\z)}
    PRIVATE_MEDIA_EXTENSIONS = %w[jpg jpeg png webp gif mp4 mov webm wav mp3 zip safetensors ckpt pt pth].freeze
    PRIVATE_MEDIA_PATHSPECS = PRIVATE_MEDIA_EXTENSIONS.map { |extension| ":(glob)STUDIO/photo/selfie/**/*.#{extension}" }.freeze

    PRIVATE_PATHSPECS = %w[
      :(glob)STUDIO/__TMP_SOURCE/**
      :(glob)STUDIO/photo/selfie/lora/*/sources/**
      :(glob)STUDIO/photo/selfie/lora/*/references/**
      :(glob)STUDIO/photo/selfie/lora/*/evidence/**
      :(glob)STUDIO/photo/selfie/lora/*/weights/**
      :(glob)STUDIO/photo/selfie/lora/*/out/**
      :(glob)STUDIO/photo/selfie/lora/*/retouched/**
      :(glob)STUDIO/photo/selfie/lora/*/dataset/**
      :(glob)STUDIO/photo/selfie/lora/*/dataset_*/**
      :(glob)STUDIO/photo/selfie/lora/*/consent.yml
      :(glob)STUDIO/photo/selfie/lora/*/subject.env
      :(glob)STUDIO/photo/selfie/lora/*/ledger.jsonl
      :(glob)STUDIO/photo/selfie/*_selfie_*
      :(glob)STUDIO/photo/selfie/*_film_*
      :(glob)STUDIO/photo/postpro/IMG_*
      :(glob)STUDIO/photo/ragnhild/**
      :(glob)STUDIO/photo/johann/**
      :(glob)STUDIO/photo/wenche/**
      :(glob)STUDIO/photo/merethe/**
      :(glob)STUDIO/repligen/lora/**/sources/**
      :(glob)STUDIO/repligen/lora/**/dataset/**
      :(glob)STUDIO/repligen/lora/**/weights/**
      :(glob)STUDIO/repligen/lora/**/out/**
    ].concat(PRIVATE_MEDIA_PATHSPECS).freeze

    def self.ready?(checks)
      checks.none? { |check| %w[FAIL BLOCKED INCONCLUSIVE].include?(check.fetch("state")) }
    end

    def self.root_layout(root = STUDIO_ROOT)
      output, _, status = Subprocess.capture3("git", "-C", root, "ls-files", "-z", "--", ".", timeout: 10)
      return [false, "Cannot inspect tracked STUDIO entries"] unless status.success?

      entries = output.split("\0").map { |path| path.split("/").first }.uniq.sort
      invalid = ROOT_OWNERS.reject do |owner|
        path = File.join(root, owner)
        entries.include?(owner) && File.directory?(path) && !File.symlink?(path)
      end
      invalid += (entries & ROOT_FILES).reject do |name|
        path = File.join(root, name)
        File.file?(path) && !File.symlink?(path)
      end
      unexpected = entries - ROOT_OWNERS - ROOT_FILES
      valid = invalid.empty? && unexpected.empty?
      detail = valid ? "Exactly four real owners; tracked root files conform" :
        "Invalid or missing entries: #{invalid.join(', ')}; unexpected tracked entries: #{unexpected.join(', ')}"
      [valid, detail]
    rescue SystemCallError, Subprocess::TimeoutError, Subprocess::OutputLimitError => error
      [false, "Cannot inspect STUDIO root: #{error.class}"]
    end

    def initialize(root: STUDIO_ROOT, ruby_version: RUBY_VERSION)
      @root = File.expand_path(root)
      @repository_root = File.expand_path("..", @root)
      @ruby_version = ruby_version.to_s
    end

    def report
      checks = []
      add(checks, "ruby", "PASS", "Ruby #{@ruby_version}")

      layout_ok, layout_detail = self.class.root_layout(@root)
      add(checks, "root_boundary", layout_ok ? "PASS" : "FAIL", layout_detail)

      missing = REQUIRED_FILES.reject { |path| File.file?(File.join(@root, path)) }
      add(checks, "entrypoints", missing.empty? ? "PASS" : "FAIL",
          missing.empty? ? "#{REQUIRED_FILES.length} required files are present" :
            "Missing required files: #{missing.join(', ')}")

      catalogue_check(checks)
      output_path_check(checks)
      provider_credential_check(checks)
      lora_profile_checks(checks)
      private_media_check(checks)
      executable_checks(checks)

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
        parser.banner = "usage: STUDIO/repligen/bin/studio doctor [--json]"
        parser.on("--json", "print the machine-readable readiness report") { options[:json] = true }
      end.parse!(argv)

      report = new.report
      if options[:json]
        puts JSON.pretty_generate(report)
      else
        puts "STUDIO doctor — #{report.fetch('ready') ? 'READY' : 'BLOCKED'}"
        report.fetch("checks").each do |check|
          puts "#{check.fetch('id')}: #{check.fetch('state')}: #{check.fetch('detail')}"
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

    # Report the dated local evidence without treating age as a provider outage.
    def catalogue_check(checks, today: Date.today)
      models = ReplicateClient::Models
      data = models.load_catalogue(File.join(@root, "repligen", "models.yml"))
      stamp, windows = models.catalogue_diagnostics(data, today:)
      add(checks, "models_catalogue", "PASS", stamp)
      add(checks, "video_pricing_window", "PASS", windows.empty? ? "No promotions declared" : windows.join("; "))
    rescue SystemCallError, Psych::Exception, ArgumentError, KeyError, TypeError, NoMethodError => error
      add(checks, "models_catalogue", "FAIL", "Invalid or missing catalogue metadata: #{error.class}")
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

    def output_path_check(checks)
      render_path = OutputPaths.render_directory
      safe = render_path.start_with?(File::SEPARATOR) && !OutputPaths.inside_repository?(render_path)
      add(checks, "output_path", safe ? "PASS" : "FAIL",
          safe ? "Render directory is absolute and outside the checkout" :
            "Render directory must be absolute and outside the checkout")
    rescue StandardError => error
      add(checks, "output_path", "FAIL", "#{error.class}: #{error.message}")
    end

    def lora_profile_checks(checks)
      profile_report = Lora::Validator.new(root: File.join(@root, "photo", "selfie", "lora")).validate_all
      invalid = profile_report.fetch("subjects").count { |subject| subject.fetch("state") != "PASS" }
      not_training_ready = profile_report.fetch("subjects").count { |subject| !subject.fetch("training_ready") }
      state = invalid.zero? ? "PASS" : "FAIL"
      detail = "#{profile_report.fetch('subject_count')} profile(s) inspected; " \
               "#{invalid} structural failure(s); #{not_training_ready} not approved for training"
      add(checks, "lora_profiles", state, detail)
      discovered = profile_report.fetch("subjects").map { |subject| subject.fetch("subject") }
      missing = Lora::Validator::BATCH_SUBJECTS - discovered
      add(checks, "lora_batch", missing.empty? ? "PASS" : "INCONCLUSIVE",
          "#{missing.size} declared subject profile(s) missing; training is separately gated")
    rescue StandardError => error
      add(checks, "lora_profiles", "FAIL", "#{error.class}: #{error.message}")
    end

    def executable_checks(checks)
      OPTIONAL_EXECUTABLES.each do |name|
        available = Subprocess.on_path?(name)
        add(checks, "executable:#{name}", available ? "AVAILABLE" : "OPTIONAL_MISSING",
            available ? "#{name} is on PATH" : "#{name} is optional and not on PATH")
      end
    end

    def private_media_check(checks)
      indexed_private_media_check(checks)
      return unless full_repository?(checks)

      reachable_history_check(checks)
    rescue StandardError => error
      add(checks, "private_subject_history", "INCONCLUSIVE",
          "Private-media history could not be inspected: #{error.class}: #{error.message}")
    end

    def indexed_private_media_check(checks)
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
    end

    # Returns true when the clone is proven non-shallow; otherwise it records
    # the inconclusive history check itself and stops the deeper scan.
    def full_repository?(checks)
      shallow_output, shallow_error, shallow_status = Subprocess.capture3(
        "git", "-C", @repository_root, "rev-parse", "--is-shallow-repository",
        timeout: 10
      )
      return true if shallow_status.success? && shallow_output.strip == "false"

      detail = if shallow_status.success? && shallow_output.strip == "true"
                 "Local repository is shallow; reachable Git history is incomplete"
               else
                 "Shallow-repository status could not be verified; #{shallow_error.to_s.lines.last.to_s.strip}"
               end
      add(checks, "private_subject_history", "INCONCLUSIVE", detail)
      false
    end

    def reachable_history_check(checks)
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
    end

    def private_path?(path)
      path.match?(PRIVATE_SUBJECT_PATH) ||
        path.match?(PRIVATE_SUBJECT_MEDIA_PATH) ||
        path.match?(PRIVATE_RENDER_PATH) ||
        path.match?(PRIVATE_POSTPRO_SOURCE) ||
        path.match?(PRIVATE_FINALS_PATH) ||
        path.match?(PRIVATE_STAGING_PATH) ||
        path.match?(PRIVATE_LEGACY_SUBJECT_PATH)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  exit Studio::Doctor.run(ARGV)
end
