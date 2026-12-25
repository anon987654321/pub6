# frozen_string_literal: true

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
