# frozen_string_literal: true

require "json"
require "optparse"
require_relative "face_embed"

module Studio
  module Lora
    # Local dataset audit: duplicates, sharpness, framing coverage, identity
    # outliers and caption lint. These mirror the 2026 dataset-coach workflow;
    # they are heuristics for review, not verdicts, and every threshold is
    # stated so a surprising result can be argued with rather than trusted.
    module Audit
      IMAGE_EXT = %w[.jpg .jpeg .png .webp].freeze
      SOFT_SHARPNESS = 100.0
      IDENTITY_FLOOR = 0.60
      MAX_HAMMING = 5
      CAPTION_FLAGS = {
        "permanent identity trait" =>
          /\b(blue|brown|green|grey|gray|hazel)\s+eyes\b|\b(pale|fair|olive|dark)\s+skin\b|\b(blonde|brunette|red|grey|gray)\s+hair\b|\bjawline\b|\bface\s+shape\b/i
      }.freeze

      # SC-17: photographic direction vocabulary. A caption that names one of
      # these words covers that axis. Identity never appears here: the
      # subject's name or trigger in a caption is leakage, because identity
      # belongs to the trigger token, not to the training captions.
      DIRECTION_AXES = {
        "pose" => /\b(seated|sitting|standing|leaning|reclining|arms crossed|hand on hip|over (?:her|his|their) shoulder|crouching|walking)\b/i,
        "expression" => /\b(smil(?:e|ing)|grin(?:ning)?|laugh(?:ing)?|serious|pensive|surprised|unguarded|amused|half-smile)\b/i,
        "distance" => /\b(close-?up|portrait|chest-up|head-and-shoulders|waist-?up|full body|wide environmental)\b/i,
        "optics" => /\b(\d{2,3}\s?mm|wide angle|telephoto|macro|bokeh|f\/\d(?:\.\d)?)\b/i,
        "lighting" => /\b(window light|golden hour|backlit|backlight|rim light|softbox|neon|overcast|tungsten|dappled|studio (?:light|strobe)|flash)\b/i,
        "environment" => /\b(beach|forest|street|studio|kitchen|caf[eé]|mountain|fjord|market|canopy|ferry|rooftop|garden)\b/i,
        "composition" => /\b(rule of thirds|centered|symmetr(?:y|ic)|negative space|foreground (?:blur|element)|low angle|high angle|off-center|clipped by the frame)\b/i
      }.freeze
      REPETITION_FLOOR = 3

      module_function

      def audit(subject:, directory: nil)
        root = directory || File.join(__dir__, "lora", subject.to_s, "dataset")
        images = Dir.glob(File.join(root, "*")).select { |path| IMAGE_EXT.include?(File.extname(path).downcase) }.sort
        rows = measure(images)
        {
          "subject" => subject.to_s,
          "dataset" => root,
          "image_count" => images.length,
          "duplicates" => duplicates(rows),
          "soft" => rows.select { |row| row["sharpness"] && row["sharpness"] < SOFT_SHARPNESS }
                       .map { |row| File.basename(row["path"]) },
          "identity_outliers" => rows.select { |row| row["identity_similarity"] && row["identity_similarity"] < IDENTITY_FLOOR }
                                     .map { |row| [File.basename(row["path"]), row["identity_similarity"].round(3)] },
          "coverage" => coverage(rows),
          "caption_flags" => caption_flags(root),
          "direction_coverage" => direction_coverage(root, subject: subject),
          "images" => rows.map { |row| row.merge("path" => File.basename(row["path"])) }
        }
      end

      def measure(images)
        rows = images.map do |path|
          width, height, rgb = FaceEmbed.image(path)
          face = FaceEmbed.detect(path, width:, height:).first
          grays = Array.new(width * height) { |index| gray(rgb, index) }
          {
            "path" => path,
            "sharpness" => sharpness(grays, width, height),
            "dhash" => dhash(grays, width, height),
            "face_ratio" => face ? FaceEmbed.area(face["bbox"]) / (width * height) : nil,
            "yaw" => face ? yaw_proxy(face["kps"]) : nil,
            "identity_similarity" => nil,
            "embedding" => face ? FaceEmbed.embed_crop(width, height, rgb, face["kps"]) : nil
          }
        end
        vectors = rows.map { |row| row.delete("embedding") }
        centroid = FaceEmbed.centroid(vectors)
        rows.each_with_index do |row, index|
          vector = vectors[index]
          row["identity_similarity"] = FaceEmbed.similarity(vector, centroid) if centroid && vector
        end
        rows
      end

      def sharpness(grays, width, height)
        total = 0.0
        total_sq = 0.0
        count = 0
        (1...height - 1).each do |y|
          (1...width - 1).each do |x|
            index = y * width + x
            laplacian = grays[index - width] + grays[index + width] + grays[index - 1] + grays[index + 1] - 4 * grays[index]
            total += laplacian
            total_sq += laplacian * laplacian
            count += 1
          end
        end
        return 0.0 if count.zero?

        mean = total / count
        total_sq / count - mean * mean
      end

      def dhash(grays, width, height)
        small = Array.new(9 * 8)
        8.times do |y|
          9.times do |x|
            sx = (x * width / 9.0).floor
            sy = (y * height / 8.0).floor
            small[y * 9 + x] = grays[sy * width + sx]
          end
        end
        bits = 0
        8.times do |y|
          8.times do |x|
            bits = (bits << 1) | (small[y * 9 + x + 1] > small[y * 9 + x] ? 1 : 0)
          end
        end
        format("%016x", bits)
      end

      def gray(rgb, index)
        base = index * 3
        0.299 * rgb.getbyte(base) + 0.587 * rgb.getbyte(base + 1) + 0.114 * rgb.getbyte(base + 2)
      end

      # SCRFD gives five points but no pose matrix. The nose offset from the
      # eye midpoint, divided by eye distance, is a bounded surrogate for yaw.
      def yaw_proxy(kps)
        left_eye, right_eye, nose = kps[0], kps[1], kps[2]
        eye_mid = (left_eye[0] + right_eye[0]) / 2.0
        eye_distance = Math.hypot(right_eye[0] - left_eye[0], right_eye[1] - left_eye[1])
        return 0.0 if eye_distance.zero?

        Math.atan2(nose[0] - eye_mid, eye_distance) * 180.0 / Math::PI
      end

      def duplicates(rows)
        groups = []
        rows.reject { |row| row["dhash"].nil? }.each do |row|
          bits = row["dhash"].to_i(16)
          match = groups.find { |group| group.any? { |_, other| hamming(bits, other) <= MAX_HAMMING } }
          if match
            match << [row, bits]
          else
            groups << [[row, bits]]
          end
        end
        groups.select { |group| group.length > 1 }.map { |group| group.map { |row, _| File.basename(row["path"]) } }
      end

      def hamming(left, right)
        (left ^ right).to_s(2).count("1")
      end

      def coverage(rows)
        counts = { "face" => 0, "bust" => 0, "body" => 0, "no_face" => 0, "profile" => 0 }
        rows.each do |row|
          ratio = row["face_ratio"]
          if ratio.nil?
            counts["no_face"] += 1
          elsif ratio >= 0.5
            counts["face"] += 1
          elsif ratio >= 0.15
            counts["bust"] += 1
          else
            counts["body"] += 1
          end
          counts["profile"] += 1 if row["yaw"] && row["yaw"].abs > 30
        end
        counts
      end

      def caption_flags(root)
        Dir.glob(File.join(root, "*.txt")).sort.filter_map do |path|
          text = File.read(path)
          flags = CAPTION_FLAGS.select { |_, pattern| text.match?(pattern) }.keys
          next if flags.empty?

          { "caption" => File.basename(path), "flags" => flags }
        end
      end

      # SC-17: does each caption describe the photographic direction (pose,
      # expression, distance, optics, lighting, environment, composition)
      # while leaving identity to the trigger? Repetitive composition groups
      # captions that would teach the model one pose; leakage names the
      # subject inside a caption. The floor is a parameter so a small
      # authorized fixture can exercise the same rule as a full dataset.
      def direction_coverage(root, subject:, repetition_floor: REPETITION_FLOOR)
        captions = Dir.glob(File.join(root, "*.txt")).sort
        covered = DIRECTION_AXES.keys.to_h { |axis| [axis, []] }
        leakage = []
        values = Hash.new { |hash, axis| hash[axis] = Hash.new(0) }
        trigger = subject.to_s
        forms = [trigger, trigger.tr("_", " ")].uniq.reject(&:empty?)
        captions.each do |path|
          text = File.read(path)
          name = File.basename(path)
          leakage << name if forms.any? { |form| text.match?(/\b#{Regexp.escape(form)}\b/i) }
          DIRECTION_AXES.each do |axis, pattern|
            hit = text.to_s.scan(pattern).flatten.map(&:to_s).map(&:downcase).uniq
            hit.each { |word| values[axis][word] += 1 }
            covered[axis] << name unless hit.empty?
          end
        end
        repetitive = values.flat_map do |axis, counts|
          counts.select { |_, count| count >= repetition_floor }
                .map { |word, count| { "axis" => axis, "value" => word, "captions" => count } }
        end
        { "captions" => captions.length,
          "axis_coverage" => covered.transform_values(&:length),
          "repetitive_composition" => repetitive,
          "caption_leakage" => leakage }
      end
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  options = { subject: nil, directory: nil }
  OptionParser.new do |parser|
    parser.banner = "Usage: ruby STUDIO/photo/selfie/audit.rb --subject NAME [--directory DIR]"
    parser.on("--subject NAME", "subject directory under STUDIO/photo/selfie/lora") { |value| options[:subject] = value }
    parser.on("--directory DIR", "dataset directory (default STUDIO/photo/selfie/lora/NAME/dataset)") { |value| options[:directory] = value }
    parser.on("--json", "emit JSON (the only output format)") { nil }
  end.parse!
  raise ArgumentError, "--subject is required" unless options[:subject]

  puts JSON.pretty_generate(Studio::Lora::Audit.audit(subject: options[:subject], directory: options[:directory]))
end
