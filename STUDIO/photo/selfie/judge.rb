# frozen_string_literal: true

# Refuse to ship a frame that is worse than a real photograph of the subject.
# These whole-frame readings are useful proxies, not face recognition,
# composition judgement or a calibrated perceptual colour-difference score.
#
#   ruby STUDIO/photo/selfie/judge.rb --calibrate PRIVATE_REFERENCE_DIR
#   ruby STUDIO/photo/selfie/judge.rb PRIVATE_RENDER_DIR
#   STUDIO_LORA_THRESHOLDS=/private/path/thresholds.yml ruby STUDIO/photo/selfie/judge.rb DIR
#
# Calibration needs at least five regular, non-symlink images outside the
# checkout. By default it prints a path-free YAML document to stdout. An
# explicit --output writes a new mode-0600 file outside the checkout; it never
# overwrites an existing file or the tracked fallback thresholds.

require "json"
require "optparse"
require "pathname"
require "yaml"
require_relative "../../repligen/output_paths"
require_relative "../../repligen/subprocess"
require_relative "../postpro/uncanny"
require_relative "face_embed"

module Studio
  module Lora
    module Judge
      THRESHOLDS_FILE = File.join(__dir__, "config", "thresholds.yml")
      IMAGE_EXT = %w[.jpg .jpeg .png .webp].freeze
      MIN_REFERENCE_IMAGES = 5
      LIKENESS_THRESHOLD = Likeness::THRESHOLD

      METRIC_RANGES = {
        "texture" => 0.0..4.0,
        "tonal_range" => 0.0..0.5,
        "clipping" => 0.0..100.0,
        "specular_spread" => 0.0..0.5,
      }.freeze

      class Error < StandardError; end
      class CalibrationError < Error; end
      class ThresholdError < Error; end

      CHECKS = {
        "texture" => {
          direction: :floor,
          fault: "waxy, over-smoothed skin — the model rendered a face with no pores",
          remedy: "inspect the original skin texture; try lower guidance if the model supports it, and never treat added grain as recovered facial detail",
        },
        "tonal_range" => {
          direction: :floor,
          fault: "flat and veiled — no real blacks, the whole frame sits in the midtones",
          remedy: "a grade may have lifted the shadows; check postpro before blaming the render",
        },
        "clipping" => {
          direction: :ceiling,
          fault: "blown highlights — detail destroyed rather than rolled off",
          remedy: "lower guidance_scale; compare with the calibrated reference ceiling",
        },
        "specular_spread" => {
          direction: :floor,
          fault: "plastic sheen — highlight values cluster instead of varying across the lit surface",
          remedy: "check the source lighting and avoid glossy-skin or editorial-beauty phrasing",
        },
      }.freeze

      module_function

      # ArcFace cosine similarity, delegated to the vips-free Likeness module so
      # the identity gate can run on a host without libvips.
      def likeness(reference:, candidate:, threshold: LIKENESS_THRESHOLD)
        Likeness.likeness(reference:, candidate:, threshold:)
      end

      def inside_checkout_path?(candidate)
        expanded = File.expand_path(candidate)
        root = Studio::OutputPaths::REPOSITORY_ROOT
        expanded == root || expanded.start_with?("#{root}#{File::SEPARATOR}") ||
          Studio::OutputPaths.inside_repository?(expanded)
      end

      def thresholds_path
        configured = ENV.fetch("STUDIO_LORA_THRESHOLDS", "").strip
        return THRESHOLDS_FILE if configured.empty?

        path = File.expand_path(configured)
        raise ThresholdError, "threshold override must not be a symlink" if File.symlink?(path)
        if inside_checkout_path?(path)
          raise ThresholdError, "private threshold overrides must live outside the checkout"
        end
        path
      end

      def load_thresholds
        path = thresholds_path
        raise ThresholdError, "threshold file is missing or unreadable: #{File.basename(path)}" unless
          File.file?(path) && File.readable?(path)
        raise ThresholdError, "threshold file must not be a symlink" if File.symlink?(path)

        document = YAML.safe_load_file(path, permitted_classes: [], permitted_symbols: [], aliases: false)
        raise ThresholdError, "threshold YAML root must be a mapping" unless document.is_a?(Hash)

        validate_thresholds!(document["thresholds"])
      rescue Psych::Exception, SystemCallError, IOError => error
        raise ThresholdError, "cannot load thresholds: #{error.message}"
      end

      # A bad threshold must fail closed. Strings, NaN, missing dimensions and
      # values outside a metric's physical range must not silently pass a frame.
      def validate_thresholds!(raw)
        raise ThresholdError, "thresholds must be a mapping" unless raw.is_a?(Hash)
        unless raw.keys.all? { |key| key.is_a?(String) }
          raise ThresholdError, "threshold keys must be strings"
        end

        missing = CHECKS.keys - raw.keys
        unknown = raw.keys - CHECKS.keys
        raise ThresholdError, "missing threshold(s): #{missing.join(', ')}" unless missing.empty?
        raise ThresholdError, "unknown threshold(s): #{unknown.join(', ')}" unless unknown.empty?

        CHECKS.keys.to_h do |metric|
          value = raw.fetch(metric)
          range = METRIC_RANGES.fetch(metric)
          unless value.is_a?(Numeric) && value.to_f.finite? && range.cover?(value.to_f)
            raise ThresholdError, "#{metric} must be a finite number in #{range.begin}..#{range.end}"
          end

          [metric, value.to_f]
        end.freeze
      end

      # Contact sheets are for comparing takes, not candidate photographs.
      # Prefer the sidecar schema over a filename convention, while retaining
      # the old prefix exclusion for sheets created before sidecars existed.
      def contact_sheet_file?(path)
        name = path.basename.to_s
        return true if name.match?(/\Acontact_sheet/i) || name.match?(/_contact(?:_v\d+)?\.[^.]+\z/i)

        sidecar = "#{path}.json"
        return false unless File.file?(sidecar) && !File.symlink?(sidecar)

        data = JSON.parse(File.read(sidecar, encoding: "UTF-8"))
        [data["schema"], data.dig("postpro", "schema")].include?("postpro.contact.v1")
      rescue JSON::ParserError, SystemCallError, TypeError
        false
      end

      def frames_in(dir, match)
        directory = Pathname.new(dir)
        return [] unless directory.directory? && !directory.symlink?

        directory.children.select do |path|
          next false unless IMAGE_EXT.include?(path.extname.downcase)
          next false if path.symlink? || contact_sheet_file?(path)

          stat = path.lstat
          stat.file? && stat.size.positive? && File.readable?(path)
        rescue SystemCallError
          false
        end.then do |found|
          found = found.select { |path| path.basename.to_s.include?(match) } if match
          found.sort_by { |path| path.basename.to_s }
        end
      end

      def reference_directory!(dir)
        expanded = File.expand_path(dir)
        path = Pathname.new(expanded)
        raise CalibrationError, "reference path is not a directory or is a symlink" unless
          path.directory? && !path.symlink?

        real = path.realpath.to_s
        if inside_checkout_path?(expanded) || inside_checkout_path?(real)
          raise CalibrationError, "reference photographs must be stored outside the checkout"
        end
        real
      end

      def validate_reading!(reading, context:)
        CHECKS.each_key do |metric|
          unless reading.respond_to?(metric)
            raise CalibrationError, "#{context}: reading is missing #{metric}"
          end

          value = reading.public_send(metric)
          next if metric == "specular_spread" && value.nil?

          range = METRIC_RANGES.fetch(metric)
          unless value.is_a?(Numeric) && value.to_f.finite? && range.cover?(value.to_f)
            raise CalibrationError, "#{context}: #{metric} is not a finite value in #{range.begin}..#{range.end}"
          end
        end
        reading
      end

      # A reference set defines an outward-rounded min/max envelope. It is an
      # intentionally simple comparison, not a statistical confidence interval.
      # Multiple images prevent one accidental file from replacing calibration;
      # no filename, path or image hash is persisted.
      def calibrate(dir, match, output: nil)
        readings, frames = reference_readings(dir, match)
        thresholds = reference_thresholds(readings)
        validate_thresholds!(thresholds)

        specular_samples = readings.count { |reading| !reading.specular_spread.nil? }
        document = calibration_document(thresholds, image_count: frames.length,
                                                       specular_samples:)
        deliver_calibration(document, output:, frames:)
        thresholds
      end

      def reference_readings(dir, match)
        frames = frames_in(reference_directory!(dir), match)
        if frames.length < MIN_REFERENCE_IMAGES
          raise CalibrationError,
                "calibration needs at least #{MIN_REFERENCE_IMAGES} regular reference images; found #{frames.length}"
        end

        readings = frames.map do |path|
          validate_reading!(Postpro::Uncanny.read(path.to_s), context: path.basename.to_s)
        end
        [readings, frames]
      end

      def reference_thresholds(readings)
        CHECKS.to_h do |metric, spec|
          values = readings.filter_map { |reading| reading.public_send(metric)&.to_f }
          # If no reference contains a highlight, keep this dimension neutral
          # rather than calling the absence of highlights a plastic-skin signal.
          next [metric, 0.0] if values.empty? && metric == "specular_spread"
          raise CalibrationError, "no measurable #{metric} values in reference set" if values.empty?

          # Round outward, never to nearest: serialization can only grow the envelope.
          value = if spec[:direction] == :floor
                    (values.min * 1e6).floor / 1e6
                  else
                    (values.max * 1e6).ceil / 1e6
                  end
          [metric, value]
        end
      end

      def deliver_calibration(document, output:, frames:)
        if output
          path = write_calibration(output, document)
          puts "ok: calibrated #{frames.length} image(s) -> #{path}"
        else
          $stdout.write(document)
        end
      end

      def calibration_document(thresholds, image_count:, specular_samples:)
        rows = thresholds.map { |metric, value| "  #{metric}: #{format('%.6f', value)}" }.join("\n")
        <<~YAML
          # Aggregate measurements only; no source paths, filenames or image hashes.
          calibration:
            image_count: #{Integer(image_count)}
            specular_spread_sample_count: #{Integer(specular_samples)}
            method: "outward-rounded minimum/maximum envelope; specular spread is a floor"
          thresholds:
          #{rows}
        YAML
      end

      # Explicit calibration output is a new private file outside the checkout.
      # EXCL avoids races and accidental replacement; mode 0600 ignores umask.
      def write_calibration(output, document)
        path = File.expand_path(output)
        raise CalibrationError, "calibration output parent directory must already exist" unless
          File.directory?(File.dirname(path))
        raise CalibrationError, "calibration output must not be a symlink" if File.symlink?(path)
        if inside_checkout_path?(path)
          raise CalibrationError, "calibration output must be outside the checkout"
        end

        created = false
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          created = true
          file.write(document)
          file.flush
          file.fsync
        end
        File.chmod(0o600, path)
        path
      rescue Errno::EEXIST
        raise CalibrationError, "calibration output already exists; choose a new path"
      rescue SystemCallError, IOError => error
        File.delete(path) if created && File.file?(path)
        raise CalibrationError, "cannot write calibration output: #{error.message}"
      end

      def faults_for(reading, thresholds)
        limits = validate_thresholds!(thresholds)
        validate_reading!(reading, context: "candidate")
        CHECKS.filter_map do |metric, spec|
          limit = limits.fetch(metric)
          raw_value = reading.public_send(metric)
          next if metric == "specular_spread" && raw_value.nil?

          value = raw_value.to_f
          breached = spec[:direction] == :floor ? value < limit : value > limit
          next unless breached

          { metric: metric, value: value, limit: limit, fault: spec[:fault], remedy: spec[:remedy] }
        end
      end

      # The delivery verdict the ledger recorded for a still. A path with no
      # row is unproven, not rejected. A rejected still must never seed a film,
      # a gallery entry or a warp: the capture is the defect and no grade
      # reaches it.
      def self.rejected?(path, ledger:)
        row = delivery_row(path, ledger:)
        return false unless row

        quality = row["quality"] || {}
        quality["technical"] == "FAIL" || quality["delivery"] == "REJECTED_CANDIDATE"
      end

      def self.delivery_row(path, ledger:)
        return nil unless ledger && File.file?(ledger)

        target = File.expand_path(path)
        File.readlines(ledger, chomp: true).reverse_each do |line|
          next if line.strip.empty?

          entry = JSON.parse(line)
          return entry if entry["kind"] == "render" && File.expand_path(entry["path"].to_s) == target
        rescue JSON::ParserError
          next
        end
        nil
      end

      def assess(candidate:, original: nil, likeness: nil)
        reading = Postpro::Uncanny.read(candidate)
        thresholds = load_thresholds
        faults, before = tagged_faults(reading, thresholds, original)
        delta = grade_delta(reading, before)
        identity = likeness || { "state" => "INCONCLUSIVE", "reason" => "not assessed" }
        technical = technical_verdict(faults, reading)
        { "technical" => technical, "identity" => identity, "measurements" => reading.to_h,
          "original_measurements" => before&.to_h,
          "grade_delta" => delta, "faults" => faults, "review" => "NOT_REVIEWED",
          "delivery" => identity["state"] == "FAIL" || technical == "FAIL" ? "REJECTED_CANDIDATE" : "AWAITING_OPERATOR" }
      rescue StandardError => error
        { "technical" => "INCONCLUSIVE", "identity" => likeness || { "state" => "INCONCLUSIVE" },
          "reason" => "#{error.class}: #{error.message[0, 160]}", "review" => "NOT_REVIEWED",
          "delivery" => likeness && likeness["state"] == "FAIL" ? "REJECTED_CANDIDATE" : "AWAITING_OPERATOR" }
      end

      def tagged_faults(reading, thresholds, original)
        faults = faults_for(reading, thresholds)
        before = original && Postpro::Uncanny.read(original)
        if before
          original_faults = faults_for(before, thresholds).map { |fault| fault.fetch(:metric) }
          faults = faults.map do |fault|
            fault.merge(origin: original_faults.include?(fault.fetch(:metric)) ? "capture_or_grade" : "grade")
          end
        end
        [faults, before]
      end

      def grade_delta(reading, before)
        before && reading.to_h.to_h do |key, value|
          earlier = before.public_send(key)
          [key, value && earlier ? value - earlier : nil]
        end
      end

      def technical_verdict(faults, reading)
        if faults.any?
          "FAIL"
        elsif reading.specular_spread.nil?
          "INCONCLUSIVE"
        else
          "PASS"
        end
      end

      # The evidence points to the responsible layer; a repair suggestion is
      # not an automatic mutation or authorization for another paid prediction.
      def refinement(report)
        hints = []
        if report.dig("identity", "state") == "FAIL"
          hints << { "stage" => "capture", "action" => "review independent references and identity inference; do not conceal likeness drift with a grade" }
        end
        Array(report["faults"]).each do |fault|
          metric = (fault[:metric] || fault["metric"]).to_s
          remedy = fault[:remedy] || fault["remedy"]
          if (fault[:origin] || fault["origin"]) == "grade"
            hints << { "stage" => "laboratory", "action" => "compare the retained original and try a less destructive grade before paying for another capture", "metric" => metric }
            next
          end
          stage = case metric
                  when "clipping", "tonal_range" then "exposure_and_grade"
                  when "texture" then "capture_and_optical_signature"
                  else "lighting"
                  end
          hints << { "stage" => stage, "action" => remedy }
        end
        hints << { "stage" => "operator", "action" => "inspect the original and grade at full size; assess geometry, expression, lighting and composition" }
        hints
      end

      def run(argv)
        options = parse_judge_options(argv)

        if options[:calibrate]
          raise CalibrationError, "unexpected positional arguments after --calibrate" unless argv.empty?
          calibrate(options[:calibrate], options[:match], output: options[:output])
          return 0
        end
        raise CalibrationError, "--output is only valid with --calibrate" if options[:output]

        dir = review_directory!(argv)
        thresholds = load_thresholds
        rejected = review_frames(dir, thresholds, options[:match])
        quarantine_rejected!(dir, rejected) if rejected.any? && options[:quarantine]

        rejected.empty? ? 0 : 1
      rescue Error, Psych::Exception, SystemCallError, IOError, ArgumentError, TypeError => error
        warn "warn: judge refused: #{error.message}"
        2
      end

      def parse_judge_options(argv)
        options = { match: nil, quarantine: false, calibrate: nil, output: nil }
        OptionParser.new do |parser|
          parser.banner = "usage: judge.rb DIR [--match STR] [--quarantine] | --calibrate PRIVATE_DIR [--output PRIVATE_FILE]"
          parser.on("--match STR", "only files whose name contains STR") { |value| options[:match] = value }
          parser.on("--quarantine", "move rejected frames to DIR/rejected rather than only naming them") do
            options[:quarantine] = true
          end
          parser.on("--calibrate DIR", "measure a private reference directory and print YAML") do |value|
            options[:calibrate] = value
          end
          parser.on("--output PATH", "write a new mode-0600 calibration YAML outside the checkout") do |value|
            options[:output] = value
          end
        end.parse!(argv)
        options
      end

      def review_directory!(argv)
        dir = Pathname.new(argv.fetch(0) { raise CalibrationError, "usage: judge.rb DIR [--match STR] [--quarantine]" }).expand_path
        raise CalibrationError, "not a directory: #{dir}" unless dir.directory? && !dir.symlink?

        dir
      end

      def review_frames(dir, thresholds, match)
        rejected = []
        frames = frames_in(dir, match)
        raise CalibrationError, "no candidate images in #{dir}" if frames.empty?

        frames.each do |path|
          failure = review_frame(path, thresholds)
          rejected << failure if failure
        end

        puts
        puts "#{frames.length - rejected.length}/#{frames.length} frames clear the whole-frame reference envelope"
        rejected
      end

      def review_frame(path, thresholds)
        reading = Postpro::Uncanny.read(path.to_s)
        if reading.specular_spread.nil?
          puts "INFO: #{path.basename} specular spread not assessed (no highlight samples)"
        end
        faults = faults_for(reading, thresholds)
        if faults.empty?
          puts "ok:   #{path.basename}"
          return nil
        end

        puts "FAIL: #{path.basename}"
        print_faults(faults)
        path
      end

      def print_faults(faults)
        faults.each do |fault|
          comparison = CHECKS[fault[:metric]][:direction] == :floor ? "below floor" : "above ceiling"
          puts format("        %s %.4f — %s %.4f", fault[:metric], fault[:value], comparison, fault[:limit])
          puts "        #{fault[:fault]}"
          puts "        #{fault[:remedy]}"
        end
      end

      def quarantine_rejected!(dir, rejected)
        target = dir.join("rejected")
        raise CalibrationError, "refusing a symlinked quarantine directory" if target.symlink?
        target.mkpath
        rejected.each { |path| File.rename(path.to_s, target.join(path.basename).to_s) }
        puts "ok: moved #{rejected.length} frame(s) to #{target} — moved, not deleted"
      end
    end
  end
end

exit Studio::Lora::Judge.run(ARGV) if $PROGRAM_NAME == __FILE__

require "json"
require "optparse"
require_relative "face_embed"

module Studio
  module Lora
    # Post-training likeness metrics. R-FaceSim is the mean cosine of generated
    # faces against the dataset centroid; copycat finds generations that are
    # near-copies of a training frame; black-hole finds one training frame
    # attracting most generations; collapse flags a single learned mode.
    module Evaluate
      IMAGE_EXT = %w[.jpg .jpeg .png .webp].freeze
      THRESHOLD = 0.55
      COPYCAT = 0.95
      BLACKHOLE = 0.40
      COLLAPSE_STD = 0.03

      module_function

      def evaluate(subject:, generated:, threshold: THRESHOLD, copycat: COPYCAT, blackhole: BLACKHOLE,
                   collapse: COLLAPSE_STD)
        root = File.join(__dir__, "lora", subject.to_s, "dataset")
        dataset = images(root)
        candidates = images(generated)
        raw = measure(dataset, candidates)
        rows = raw.fetch("rows")
        stats = similarity_stats(rows, copycat)
        problems = similarity_problems(stats, threshold, blackhole, collapse)
        {
          "subject" => subject.to_s,
          "dataset" => root,
          "generated" => generated,
          "dataset_faces" => raw.fetch("dataset_faces"),
          "evaluated" => stats[:scored].length,
          "r_facesim_mean" => stats[:mean].round(4),
          "r_facesim_std" => stats[:std].round(4),
          "copycat_ratio" => stats[:copied].round(4),
          "blackhole_image" => stats[:top_image] && File.basename(stats[:top_image]),
          "blackhole_share" => stats[:share].round(4),
          "verdict" => problems.empty? ? "PASS" : "FAIL",
          "problems" => problems,
          "rows" => rows.map { |row| row.merge("path" => File.basename(row["path"])) }
        }
      end

      def similarity_stats(rows, copycat)
        scored = rows.select { |row| row["r_facesim"] }
        values = scored.map { |row| row["r_facesim"].to_f }
        mean = values.empty? ? 0.0 : values.sum / values.length
        counts = scored.group_by { |row| row["nearest"] }.transform_values(&:length)
        top_image, top_count = counts.max_by { |_, count| count } || [nil, 0]
        {
          scored: scored,
          mean: mean,
          std: sample_std(values, mean),
          copied: scored.empty? ? 0.0 : scored.count { |row| row["max_training"].to_f > copycat }.to_f / scored.length,
          top_image: top_image,
          share: scored.empty? ? 0.0 : top_count.to_f / scored.length
        }
      end

      def sample_std(values, mean)
        return 0.0 if values.length < 2

        Math.sqrt(values.sum { |value| (value - mean)**2 } / (values.length - 1))
      end

      def similarity_problems(stats, threshold, blackhole, collapse)
        problems = []
        problems << "r_facesim_mean #{stats[:mean].round(3)} < #{threshold}" if stats[:mean] < threshold
        problems << "copycat_ratio #{stats[:copied].round(3)} > 0" if stats[:copied].positive?
        problems << "blackhole_share #{stats[:share].round(3)} > #{blackhole}" if stats[:share] > blackhole
        problems << "r_facesim_std #{stats[:std].round(3)} < #{collapse}" if stats[:std] < collapse
        problems
      end

      def rank(subject:, generated:, **options)
        children = Dir.children(generated).select { |child| File.directory?(File.join(generated, child)) }
        return [evaluate(subject:, generated:, **options)] if children.empty?

        children.map { |child| evaluate(subject:, generated: File.join(generated, child), **options) }
                .sort_by { |report| -report["r_facesim_mean"].to_f }
      end

      def images(root)
        Dir.glob(File.join(root, "*")).select { |path| IMAGE_EXT.include?(File.extname(path).downcase) }.sort
      end

      def measure(dataset, generated)
        vectors = dataset.map { |path| FaceEmbed.embedding(path) }
        pairs = dataset.zip(vectors).select { |_, vector| vector }
        paths = pairs.map(&:first)
        valid = pairs.map(&:last)
        centroid = FaceEmbed.centroid(valid)
        rows = generated.map do |path|
          value = FaceEmbed.embedding(path)
          if value.nil?
            { "path" => path, "error" => "no face" }
          elsif centroid.nil?
            { "path" => path, "error" => "no dataset faces" }
          else
            similarities = valid.map { |reference| FaceEmbed.similarity(value, reference) }
            nearest = similarities.each_with_index.max_by { |similarity, _| similarity }[1]
            {
              "path" => path,
              "r_facesim" => FaceEmbed.similarity(value, centroid),
              "max_training" => similarities[nearest],
              "nearest" => paths[nearest]
            }
          end
        end
        { "dataset_faces" => valid.length, "rows" => rows }
      end
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  options = { subject: nil, generated: nil, rank: false }
  OptionParser.new do |parser|
    parser.banner = "Usage: ruby STUDIO/photo/selfie/evaluate.rb --subject NAME --generated DIR [--rank]"
    parser.on("--subject NAME", "subject directory under STUDIO/photo/selfie/lora") { |value| options[:subject] = value }
    parser.on("--generated DIR", "generated images, or a directory of checkpoint subdirectories") { |value| options[:generated] = value }
    parser.on("--rank", "evaluate each checkpoint subdirectory and rank them") { options[:rank] = true }
  end.parse!
  raise ArgumentError, "--subject is required" unless options[:subject]
  raise ArgumentError, "--generated is required" unless options[:generated]

  report = if options[:rank]
             Studio::Lora::Evaluate.rank(subject: options[:subject], generated: options[:generated])
           else
             Studio::Lora::Evaluate.evaluate(subject: options[:subject], generated: options[:generated])
           end
  puts JSON.pretty_generate(report)
end
