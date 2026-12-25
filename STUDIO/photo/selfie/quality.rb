#!/usr/bin/env ruby
# frozen_string_literal: true

require "date"
require "digest"
require "json"
require "optparse"
require "time"
require "yaml"
require_relative "consent"
require_relative "validate"
require_relative "lora"

module Studio
  module Lora
    # Read-only photographic quality gate. It audits configuration, private
    # evaluation material and action-scoped consent; it never calls a provider.
    module Quality
      ROOT = Validator::SUBJECTS
      STANDARDS_PATH = Validator::STANDARDS_PATH
      STANDARD = YAML.safe_load_file(STANDARDS_PATH, permitted_classes: [], permitted_symbols: [], aliases: false).freeze
      GUIDES = Studio::Lora::Guides.load.freeze
      IMAGE_EXTENSIONS = %w[.jpg .jpeg .png .webp].freeze
      SUBJECT_NAME = /\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}\z/.freeze

      # A deliberate sitting declares its shot design in the prompt itself:
      # framing (the crop), lens or distance (the projection), light (the one
      # thing a grade can only deepen), moment (an observed, not performed,
      # expression) and eye-line (where the subject looks). The matchers
      # check the presence of photographic decisions, not their quality.
      # Optical imperfections belong to the brief; a clean portrait is valid.
      SCENE_AXES = {
        "framing" => /crop|fram|head[ -]and[ -]shoulders|waist[ -]up|mid[ -]torso|chest[ -]up/i,
        "lens_or_distance" => /\b\d+\s?mm\b|\bdistance\b|metre|meter|arm's length/i,
        "light" => /sun|light|lamp|haze|neon|tungsten|overcast|golden|dusk|dawn|blue hour|daylight|catchlight|candle|flame|softbox|shade|backlit|window/i,
        "moment" => /laugh|grin|smile|expression|amused|unguarded|tired|breath|mid[ -]word|concentration|thoughtful|mid[ -]thought|calm|composed|contemplat|reflective|candid|composure|performed|gesture|resting/i,
        "eye_line" => /eye|gaze|to[ -](the[ -])?lens|on the lens|past the lens/i,
      }.freeze

      class Error < StandardError; end

      module_function

      def default_profile
        STANDARD.fetch("inference").fetch("profile")
      end

      def profiles
        STANDARD.fetch("inference").fetch("profiles")
      end

      def evaluation_directory_name
        STANDARD.fetch("review").fetch("evaluation_directory")
      end

      def audit_configuration
        inference = STANDARD.fetch("inference")
        checks = configuration_checks(inference)
        {
          "state" => checks.all? { |item| item["state"] == "PASS" } ? "PASS" : "FAIL",
          "checks" => checks,
          "default_profile" => default_profile,
          "profiles" => configuration_profile_summaries,
          "comparison_method" => "Render the same three candidate scenes for each profile; compare all outputs against the same independent holdout set at full resolution. Record a human verdict; do not promote a profile from metrics alone.",
        }
      rescue KeyError, NoMethodError, TypeError => error
        {
          "state" => "FAIL",
          "checks" => [{ "id" => "configuration_schema", "state" => "FAIL", "detail" => error.message }],
          "profiles" => [],
        }
      end

      def configuration_checks(inference)
        checks = []
        checks << check(
          "default_profile", profiles.key?(default_profile),
          "The active profile exists in the shared inference profile map"
        )
        checks << check(
          "lossless_lora_master", inference["output_format"] == "png" && inference["output_quality"].nil?,
          "LoRA masters are requested as PNG without a lossy quality setting"
        )
        checks << check(
          "deterministic_inference", inference["go_fast"] == false && inference["seed"].is_a?(Integer),
          "The default LoRA path pins a seed and disables the non-deterministic fast path"
        )
        checks.concat(profile_checks)
        checks
      end
      private_class_method :configuration_checks

      def profile_checks
        guide = GUIDES.fetch("prompting").fetch("flux_dev_lora")
        profiles.map do |name, values|
          check(
            "profile_#{name}", profile_settings_valid?(values, guide),
            "Guidance, steps and LoRA strength stay inside documented and provider operating ranges"
          )
        end
      end
      private_class_method :profile_checks

      def profile_settings_valid?(values, guide)
        guidance_range = guide.fetch("guidance_range").map(&:to_f)
        steps_range = guide.fetch("steps").map(&:to_i)
        guide_scale_range = guide.fetch("lora_scale_range").map(&:to_f)
        values.is_a?(Hash) &&
          values["guidance_scale"].is_a?(Numeric) &&
          values["guidance_scale"].to_f.between?(*guidance_range) &&
          values["num_inference_steps"].is_a?(Integer) &&
          values["num_inference_steps"].between?(*steps_range) &&
          values["lora_scale"].is_a?(Numeric) &&
          values["lora_scale"].to_f.between?(*guide_scale_range)
      end
      private_class_method :profile_settings_valid?

      def configuration_profile_summaries
        profiles.map do |name, values|
          {
            "name" => name,
            "settings" => values,
            "status" => "UNBENCHMARKED",
            "candidate_command" => "ruby STUDIO/photo/selfie/review.rb --subject NAME --candidate --profile #{name}",
          }
        end
      end
      private_class_method :configuration_profile_summaries

      # Every sitting in the shared and per-subject scene sets must declare all
      # six shot-design axes. Read-only: this audits the prompt bodies, never
      # a provider.
      def audit_scene_design(scenes: nil, subject_scenes: nil)
        scenes ||= Selfie::SCENES
        subject_scenes ||= Selfie::SUBJECT_SCENES
        rows = []
        scenes.each_with_index do |body, index|
          rows << scene_row("scene #{index + 1}", body)
        end
        subject_scenes.each do |subject, list|
          list.each_with_index do |body, index|
            rows << scene_row("#{subject} scene #{index + 1}", body)
          end
        end
        {
          "state" => rows.all? { |row| row["state"] == "PASS" } ? "PASS" : "FAIL",
          "axes" => SCENE_AXES.keys,
          "scene_count" => rows.length,
          "scenes" => rows,
        }
      end

      def evaluation_files(subject:, root: ROOT)
        name = subject.to_s
        raise Error, "subject must be a simple directory name" unless SUBJECT_NAME.match?(name)

        subject_directory = File.join(File.expand_path(root), name)
        secure_directory!(subject_directory, "subject directory")
        evaluation = File.join(subject_directory, evaluation_directory_name)
        secure_directory!(evaluation, "private evaluation directory")

        dataset = File.join(subject_directory, STANDARD.fetch("dataset").fetch("path"))
        secure_directory!(dataset, "private training dataset")

        training_files = private_images(dataset)
        holdout_files = private_images(evaluation)
        minimum = STANDARD.fetch("review").fetch("min_evaluation_images")
        maximum = STANDARD.fetch("review").fetch("max_evaluation_images")
        raise Error, "holdout set needs at least #{minimum} private photographs; found #{holdout_files.length}" if holdout_files.length < minimum
        raise Error, "holdout set exceeds the configured maximum of #{maximum} photographs" if holdout_files.length > maximum

        training_hashes = training_files.to_h { |path| [Digest::SHA256.file(path).hexdigest, path] }
        holdout_hashes = {}
        holdout_files.each do |path|
          digest = Digest::SHA256.file(path).hexdigest
          raise Error, "duplicate image inside evaluation set: #{File.basename(path)}" if holdout_hashes.key?(digest)
          raise Error, "evaluation image overlaps the training dataset: #{File.basename(path)}" if training_hashes.key?(digest)

          holdout_hashes[digest] = path
        end
        holdout_files
      rescue SystemCallError, IOError => error
        raise Error, "cannot inventory private holdout photographs: #{error.class}"
      end

      def private_images(directory)
        Dir.children(directory).sort.filter_map do |filename|
          next unless IMAGE_EXTENSIONS.include?(File.extname(filename).downcase)

          path = File.join(directory, filename)
          stat = File.lstat(path)
          unless stat.file? && !stat.symlink? && stat.uid == Process.uid &&
                 stat.nlink == 1 && (stat.mode & 0o077).zero? && stat.size.positive?
            raise Error, "image must be a non-empty, singly-linked owner-only file: #{filename}"
          end
          path
        end
      end
      private_class_method :private_images

      def secure_directory!(path, label)
        raise Error, "#{label} is missing or symlinked" unless File.directory?(path) && !File.symlink?(path)

        stat = File.lstat(path)
        unless stat.directory? && stat.uid == Process.uid && (stat.mode & 0o077).zero?
          raise Error, "#{label} must be current-user-owned and owner-only (0700)"
        end
        true
      end
      private_class_method :secure_directory!

      # 9x8 greyscale thumbnails reduced to a 64-bit difference hash. Two
      # photographs of the same subject in different clothes and light still
      # differ in most bits; two crops of one frame barely differ at all.
      # libvips is bound when a perceptual hash actually needs it, so the
      # quality gate loads vips-free wherever the checks alone run.
      def dhash(path)
        require "vips"
        image = Vips::Image.new_from_file(path, access: :random).colourspace("b-w")
        image = image.resize(9.0 / image.width, vscale: 8.0 / image.height)
        pixels = image.to_a.flatten
        hash = 0
        8.times do |row|
          8.times do |column|
            hash = (hash << 1) | (pixels[row * 9 + column] > pixels[row * 9 + column + 1] ? 1 : 0)
          end
        end
        hash
      end

      def hamming(a, b) = (a ^ b).to_s(2).count("1")

      # Pure: pair every hash, keep the pairs too close to be different
      # photographs. Threshold is bits out of 64.
      def near_duplicate_pairs(hashes, threshold: 5)
        hashes.combination(2).filter_map do |(name_a, hash_a), (name_b, hash_b)|
          distance = hamming(hash_a, hash_b)
          { "pair" => [name_a, name_b], "distance" => distance } if distance <= threshold
        end
      end

      # A training set should be many distinct photographs of one person, not a
      # few frames in disguise: near-duplicates teach the model a smaller set
      # than the image count claims. WARN, not BLOCK - a deliberate burst can
      # be legitimate, but it must be a decision, not an accident.
      def dataset_diversity(subject:, root: ROOT)
        name = subject.to_s
        dataset = File.join(File.expand_path(root), name, STANDARD.fetch("dataset").fetch("path"))
        return { "state" => "UNKNOWN", "detail" => "no dataset" } unless File.directory?(dataset) && !File.symlink?(dataset)

        images = Dir.children(dataset).sort.select { |entry| IMAGE_EXTENSIONS.include?(File.extname(entry).downcase) }
        return { "state" => "UNKNOWN", "detail" => "no images" } if images.empty?

        hashes = images.map { |entry| [entry, dhash(File.join(dataset, entry))] }
        duplicates = near_duplicate_pairs(hashes)
        state = duplicates.empty? ? "PASS" : "WARN"
        {
          "state" => state,
          "image_count" => images.length,
          "near_duplicate_pairs" => duplicates,
          "detail" => duplicates.empty? ? "all #{images.length} images are perceptually distinct" :
            "#{duplicates.length} near-duplicate pair(s) - the dataset trains as smaller than it looks",
        }
      rescue SystemCallError, IOError => error
        { "state" => "UNKNOWN", "detail" => error.message }
      end

      # The likeness approval state for a subject, derived from evidence, not
      # from the presence of an env value alone. Pure decision so the states
      # are testable: NEVER_REVIEWED (no approval, no receipt), CURRENT
      # (approved version matches a recent receipt on the active profile),
      # STALE_AGE (receipt older than approval_max_age_days),
      # STALE_PROFILE (approved against a different inference profile than the
      # one renders now use), UNREVIEWED_VERSION (a pinned version no review
      # receipt covers).
      def approval_state(approved_version:, receipt:, current_profile:, max_age_days:, today:)
        return "NEVER_REVIEWED" if approved_version.to_s.empty? && receipt.nil?
        return "UNREVIEWED_VERSION" if receipt.nil? || receipt["model_version"].to_s != approved_version.to_s
        return "STALE_PROFILE" if receipt["inference_profile"].to_s != current_profile.to_s

        age = (today - receipt["reviewed_at"]).to_i
        return "UNREVIEWED_VERSION" if age.negative? || approved_version.to_s.empty?

        age > max_age_days ? "STALE_AGE" : "CURRENT"
      end

      def approval_status(subject:, root: ROOT, today: Date.today, profile: default_profile)
        name = subject.to_s
        raise Error, "invalid subject name" unless SUBJECT_NAME.match?(name)
        subject_directory = File.join(File.expand_path(root), name)
        env_path = File.join(subject_directory, "subject.env")
        return { "state" => "NEVER_REVIEWED" } unless File.file?(env_path) && !File.symlink?(env_path)

        stat = File.lstat(env_path)
        return { "state" => "UNKNOWN" } unless stat.uid == Process.uid && stat.nlink == 1 && (stat.mode & 0o077).zero? && stat.size <= 65_536

        approved, digest = parse_subject_approval(env_path)
        receipt, state, provenance = receipt_approval_state(subject_directory, approved, digest, profile, today)
        if state == "CURRENT"
          consent = Consent.validate(subject: name, subject_directory: subject_directory, action: :likeness_review, required_sources: ["evaluation_photographs"])
          state = "UNREVIEWED_VERSION" unless consent["valid"] == true && provenance == "PROVENANCE_INTACT"
        end
        {
          "state" => state,
          "approved_version" => approved,
          "receipt_profile" => receipt && receipt["inference_profile"],
          "receipt_date" => receipt && receipt["reviewed_at"]&.iso8601,
          "provenance" => provenance,
        }
      rescue Error, SystemCallError, IOError
        { "state" => "UNKNOWN" }
      end

      def parse_subject_approval(env_path)
        approval = File.readlines(env_path, chomp: true).filter_map do |line|
          match = /\A(LIKELINESS_REVIEWED_VERSION|LIKELINESS_REVIEWED_RECEIPT_SHA256)=(.*)\z/.match(line.strip)
          [match[1], match[2].strip.gsub(/\A["']|["']\z/, "")] if match
        end.to_h
        [approval["LIKELINESS_REVIEWED_VERSION"], approval["LIKELINESS_REVIEWED_RECEIPT_SHA256"]]
      end

      def receipt_approval_state(subject_directory, approved, digest, profile, today)
        receipt = approval_receipt(subject_directory, digest)
        state = approval_state(
          approved_version: approved,
          receipt: receipt,
          current_profile: profile,
          max_age_days: STANDARD.fetch("review").fetch("approval_max_age_days"),
          today: today
        )
        provenance = provenance_check(receipt).fetch("state")
        [receipt, state, provenance]
      end

      # Human approval names the exact receipt bytes, not whichever candidate
      # happens to have been generated most recently.
      def approval_receipt(subject_directory, digest)
        return unless digest.to_s.match?(/\A[0-9a-f]{64}\z/)

        cache = File.join(subject_directory, ".cache")
        secure_directory!(subject_directory, "subject directory")
        secure_directory!(cache, "private review cache")
        %w[likeness-review reviews].each do |kind|
          root = File.join(cache, kind)
          next unless File.directory?(root) && !File.symlink?(root)

          secure_directory!(root, "private review directory")
          Dir.children(root).sort.each do |stamp|
            next unless stamp.match?(/\A\d{8}T?\d{6,12}(?:[-_][A-Za-z0-9_-]+)?\z/)

            directory = File.join(root, stamp)
            next unless File.directory?(directory) && !File.symlink?(directory)
            secure_directory!(directory, "private review receipt directory")
            return review_receipt_entry(root, stamp) if review_receipt_matches?(directory, subject_directory, digest)
          end
        end
        nil
      rescue Error, JSON::ParserError, SystemCallError, IOError
        nil
      end

      def review_receipt_matches?(directory, subject_directory, digest)
        path = File.join(directory, "review.json")
        return unless File.file?(path) && !File.symlink?(path)

        stat = File.lstat(path)
        return unless stat.uid == Process.uid && stat.nlink == 1 && (stat.mode & 0o077).zero? && stat.size <= 1_048_576
        return unless Digest::SHA256.file(path).hexdigest == digest

        data = JSON.parse(File.read(path, encoding: "UTF-8"))
        return unless data["schema"] == "studio.lora.review.v1" && data["subject"] == File.basename(subject_directory)
        return unless data["consent_valid"] == true && data["review_consent_valid"] == true
        return unless data.dig("evaluation_set", "disjoint_from_training") == true
        rows = Array(data["images"])
        return unless rows.count { |row| row["role"] == "HOLDOUT_REFERENCE" } >= STANDARD.fetch("review").fetch("min_evaluation_images")
        return unless rows.count { |row| %w[CANDIDATE FINAL].include?(row["role"]) } >= STANDARD.fetch("review").fetch("candidate_render_count")
        true
      end

      # The newest likeness-review receipt, from either the candidate or the
      # final review directory; the directory name is the UTC stamp.
      def latest_review_receipt(subject_directory)
        cache = File.join(subject_directory, ".cache")
        candidates = %w[likeness-review reviews].flat_map do |kind|
          root = File.join(cache, kind)
          next [] unless File.directory?(root) && !File.symlink?(root)

          Dir.children(root).filter_map { |stamp| review_receipt_entry(root, stamp) }
        end
        candidates.max_by { |entry| entry.fetch("stamp") }
      end

      def review_receipt_entry(root, stamp)
        receipt = File.join(root, stamp, "review.json")
        return unless File.file?(receipt) && !File.symlink?(receipt)

        digits = stamp.delete("T")[/\A\d{14}/].to_s
        reviewed_at = begin
          Time.strptime(digits, "%Y%m%d%H%M%S")
        rescue ArgumentError
          nil
        end
        return unless reviewed_at

        data = JSON.parse(File.read(receipt, encoding: "UTF-8"))
        {
          "model_version" => data["model_version"].to_s,
          "inference_profile" => data["inference_profile"].to_s,
          "reviewed_at" => reviewed_at.to_date,
          "stamp" => stamp,
          "receipt_path" => receipt,
        }
      rescue JSON::ParserError, SystemCallError
        nil
      end
      private_class_method :review_receipt_entry

      # Pure verdict over per-image hash comparisons: INTACT when every
      # reviewed image still holds the bytes the verdict was made on, DRIFT
      # when any changed or vanished, UNKNOWN when there is nothing to check
      # (no receipt yet, or a receipt from before hashes were recorded).
      def provenance_verdict(rows)
        return "UNKNOWN" if rows.nil?

        return "PROVENANCE_DRIFT" if rows.any? { |row| row["status"] != "MATCH" }

        "PROVENANCE_INTACT"
      end

      # Verify the newest review receipt against the files it judged. A render
      # edited or replaced after review silently voids the verdict; this makes
      # the void visible.
      def provenance_check(receipt)
        return { "state" => "UNKNOWN", "detail" => "no review receipt" } unless receipt

        data = JSON.parse(File.read(receipt.fetch("receipt_path"), encoding: "UTF-8"))
        entries = Array(data["images"])
        return { "state" => "UNKNOWN", "detail" => "receipt predates provenance hashes" } if
          entries.empty? || entries.any? { |entry| entry["sha256"].to_s.empty? }

        receipt_dir = File.dirname(receipt.fetch("receipt_path"))
        rows = entries.map do |entry|
          path = File.expand_path(entry.fetch("relative_path"), receipt_dir)
          status = if !File.file?(path) || File.symlink?(path)
                     "MISSING"
                   elsif Digest::SHA256.file(path).hexdigest == entry.fetch("sha256")
                     "MATCH"
                   else
                     "CHANGED"
                   end
          { "file" => entry.fetch("file"), "role" => entry["role"], "status" => status }
        end
        {
          "state" => provenance_verdict(rows),
          "receipt" => File.basename(receipt.fetch("receipt_path")),
          "images" => rows,
        }
      rescue JSON::ParserError, SystemCallError, IOError => error
        { "state" => "UNKNOWN", "detail" => error.message }
      end

      def subject_report(subject)
        name = subject.to_s
        raise Error, "subject must be a simple directory name" unless SUBJECT_NAME.match?(name)

        subject_report_payload(name, subject_review_evidence(name))
      end

      def subject_review_evidence(name)
        training = Validator.new.validate_subject(name)
        holdout_count = begin
          evaluation_files(subject: name).length
        rescue Error => error
          error.message
        end
        review_consent = Consent.validate(
          subject: name, subject_directory: File.join(ROOT, name),
          action: :likeness_review, required_sources: ["evaluation_photographs"]
        )
        {
          "training" => training,
          "holdout_count" => holdout_count,
          "review_consent" => review_consent,
          "diversity" => dataset_diversity(subject: name),
          "approval" => approval_status(subject: name),
          "provenance" => provenance_check(latest_review_receipt(File.join(ROOT, name))),
        }
      end
      private_class_method :subject_review_evidence

      def subject_report_payload(name, evidence)
        training = evidence.fetch("training")
        holdout_count = evidence.fetch("holdout_count")
        review_consent = evidence.fetch("review_consent")
        ready = training["training_ready"] == true &&
                holdout_count.is_a?(Integer) && review_consent["valid"] == true
        {
          "subject" => name,
          "state" => ready ? "READY_FOR_CANDIDATE_REVIEW" : "BLOCKED",
          "training_ready" => training["training_ready"] == true,
          "training_blockers" => Array(training["blockers"]).map { |item| item["detail"] || item["id"] },
          "holdout_count" => holdout_count.is_a?(Integer) ? holdout_count : nil,
          "holdout_state" => holdout_count.is_a?(Integer) ? "PASS" : "BLOCKED",
          "dataset_diversity" => evidence.fetch("diversity"),
          "approval" => evidence.fetch("approval"),
          "provenance" => evidence.fetch("provenance"),
          "holdout_detail" => holdout_count.is_a?(String) ? holdout_count : nil,
          "review_consent_valid" => review_consent["valid"] == true,
          "review_consent_errors" => Array(review_consent["errors"]),
          "provider_calls" => 0,
        }
      end
      private_class_method :subject_report_payload

      def report(subject: nil)
        configuration = audit_configuration
        subjects = subject_names_for_report(subject).map do |name|
          subject_report(name)
        rescue Error, ArgumentError => error
          { "subject" => name, "state" => "BLOCKED", "detail" => error.message, "provider_calls" => 0 }
        end
        scene_design = audit_scene_design
        {
          "schema" => "studio.lora.quality.v1",
          "state" => report_state(configuration, scene_design, subjects),
          "read_only" => true,
          "provider_calls" => 0,
          "configuration" => configuration,
          "scene_design" => scene_design,
          "comparison_status" => "UNBENCHMARKED",
          "subjects" => subjects,
          "film_review" => {
            "identity_continuity" => "HUMAN_REVIEW_REQUIRED",
            "temporal_artifacts" => "HUMAN_REVIEW_REQUIRED",
            "camera_motion" => "HUMAN_REVIEW_REQUIRED",
            "lighting_continuity" => "HUMAN_REVIEW_REQUIRED",
            "soundtrack_and_mix" => "HUMAN_REVIEW_REQUIRED",
          },
        }
      end

      def subject_names_for_report(subject)
        if subject && !subject.to_s.empty?
          [subject.to_s]
        else
          (Validator::BATCH_SUBJECTS | Validator.subject_names(root: ROOT)).sort
        end
      end
      private_class_method :subject_names_for_report

      def report_state(configuration, scene_design, subjects)
        configuration["state"] == "PASS" && scene_design["state"] == "PASS" && !subjects.empty? &&
          subjects.all? { |entry| entry["state"] == "READY_FOR_CANDIDATE_REVIEW" } ? "PASS" : "BLOCKED"
      end
      private_class_method :report_state

      def check(id, passed, detail)
        { "id" => id, "state" => passed ? "PASS" : "FAIL", "detail" => detail }
      end
      private_class_method :check

      def scene_row(id, body)
        missing = SCENE_AXES.reject { |_axis, matcher| body.match?(matcher) }.keys
        {
          "id" => id,
          "state" => missing.empty? ? "PASS" : "FAIL",
          "missing" => missing,
        }
      end
      private_class_method :scene_row

      def run_cli(argv)
        options = { subject: nil, json: false }
        OptionParser.new do |parser|
          parser.banner = "Usage: ruby STUDIO/photo/selfie/quality.rb [--subject NAME] [--json]"
          parser.on("--subject NAME", "Audit one subject's training, holdout and consent state") { |value| options[:subject] = value }
          parser.on("--json", "Print the full machine-readable quality report") { options[:json] = true }
          parser.on("-h", "--help", "Show this help") { puts parser; return 0 }
        end.parse!(argv)
        result = report(subject: options[:subject])
        if options[:json]
          puts JSON.pretty_generate(result)
        else
          print_quality_report(result)
        end
        result.fetch("state") == "PASS" ? 0 : 1
      rescue Error, Psych::Exception, SystemCallError, IOError, ArgumentError => error
        warn "BLOCKED: #{error.class}: #{error.message}"
        2
      end

      def print_quality_report(result)
        puts "Photographic configuration: #{result.dig("configuration", "state")}"
        design = result.fetch("scene_design")
        puts "Scene shot design: #{design.fetch("state")} (#{design.fetch("scene_count")} sittings, axes: #{design.fetch("axes").join(", ")})"
        design.fetch("scenes").select { |row| row["state"] == "FAIL" }.each do |row|
          puts "  #{row.fetch("id")}: missing #{row.fetch("missing").join(", ")}"
        end
        result.fetch("configuration").fetch("profiles", []).each do |profile|
          puts "  #{profile.fetch("name")}: UNBENCHMARKED — #{profile.fetch("settings").inspect}"
        end
        result.fetch("subjects").each do |entry|
          puts "#{entry.fetch("subject")}: #{entry.fetch("state")}"
          puts "  holdout: #{entry.fetch("holdout_detail")}" if entry["holdout_detail"]
          Array(entry["training_blockers"]).each { |message| puts "  training: #{message}" }
          Array(entry["review_consent_errors"]).each { |message| puts "  consent: #{message}" }
        end
        puts "No provider calls were made."
      end
      private_class_method :print_quality_report
    end
  end
end

exit Studio::Lora::Quality.run_cli(ARGV) if $PROGRAM_NAME == __FILE__
