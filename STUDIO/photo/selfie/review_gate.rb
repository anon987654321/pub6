# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "time"
require "tmpdir"
require "rbconfig"
require_relative "../../repligen/subprocess"

module Studio
  module Visual
    # Automatic editorial-review stage for delivered selfie stills and promos.
    # Private subject material never reaches this gate: only final SELFIE/PROMO
    # assets or paths returned by the renderer are admitted.
    class ReviewGate
      Error = Class.new(StandardError)
      FINAL = /\A(?:SELFIE|PROMO)_.+\.(?:jpe?g|png|mp4)\z/i
      RENDER = /\A(?:postpro_)?[a-z0-9_-]+_selfie_\d+.*\.(?:jpe?g|png)\z/i
      PRIVATE = %r{/(?:sources|references|dataset(?:_.*)?|evidence|weights|out|retouched|\.cache)(?:/|\z)}i
      IMAGE_EXT = /\.(?:jpe?g|png)\z/i

      def initialize(root: File.expand_path(__dir__), master: nil, env: ENV, capture: nil,
                     ffmpeg: "ffmpeg", ffprobe: "ffprobe", timeout: 900)
        @root = File.expand_path(root)
        @master = master || File.expand_path("../../../MASTER/bin/master", __dir__)
        @env = env.to_h
        @capture = capture || lambda do |*command, env:|
          Subprocess.capture3(*command, timeout: timeout, env: env)
        end
        @ffmpeg = ffmpeg
        @ffprobe = ffprobe
        @receipts = File.join(@root, "receipts")
      end

      def run(paths: nil)
        selected = paths.nil? ? final_assets : Array(paths).map { |path| File.expand_path(path, @root) }.uniq
        return blocked("no final SELFIE_* or PROMO_* assets", selected) if selected.empty?

        selected.each { |path| ensure_allowed!(path) }
        configured, missing = review_configured
        return blocked(missing, selected) unless configured

        images = nil
        Dir.mktmpdir("studio-review-") do |directory|
          File.chmod(0o700, directory)
          images = prepare(selected, directory)
          return blocked("review needs at least two distinct images", selected) if images.length < 2

          stdout, stderr, status = @capture.call(RbConfig.ruby, @master, "photo-review", *images, env: @env)
          review = parse_review(stdout, stderr)
          return finish(review, selected, status)
        end
      rescue Error, SystemCallError, IOError, JSON::ParserError => e
        blocked("#{e.class}: #{e.message}", selected || [])
      end

      def final_assets
        (Dir.glob(File.join(@root, "SELFIE_*.{jpg,jpeg,png}"), File::FNM_CASEFOLD) +
          Dir.glob(File.join(@root, "PROMO_*.mp4"), File::FNM_CASEFOLD)).select { |path| File.file?(path) }.sort
      end

      private

      def review_configured
        vision = @env["MASTER_VISION_MODEL"].to_s.strip
        council = @env["MASTER_COUNCIL_MODELS"].to_s.split(",").map(&:strip).reject(&:empty?)
        return [false, "set MASTER_VISION_MODEL for editorial review"] if vision.empty?
        return [false, "set three distinct MASTER_COUNCIL_MODELS"] unless council.length == 3 && council.uniq.length == 3
        if !vision.start_with?("ollama:") && @env["MASTER_ALLOW_EXTERNAL_REVIEW"] != "1"
          return [false, "external vision requires MASTER_ALLOW_EXTERNAL_REVIEW=1"]
        end

        [true, nil]
      end

      def ensure_allowed!(path)
        root = "#{@root}/"
        raise Error, "review path is outside #{@root}" unless path.start_with?(root)
        raise Error, "private subject material cannot be reviewed" if path.match?(PRIVATE)
        raise Error, "review path must be a regular file" unless File.file?(path) && !File.symlink?(path)

        name = File.basename(path)
        return if FINAL.match?(name) || RENDER.match?(name)

        raise Error, "review path is not a final or rendered selfie asset: #{name}"
      end

      def prepare(paths, directory)
        paths.each_with_index.flat_map do |path, index|
          if path.match?(/\.mp4\z/i)
            promo_frames(path, directory, index)
          else
            [convert_image(path, directory, index)]
          end
        end
      end

      def convert_image(path, directory, index)
        output = File.join(directory, format("image-%03d.png", index))
        capture_media!(@ffmpeg, "-y", "-loglevel", "error", "-i", path, "-frames:v", "1", output)
        output
      end

      def promo_frames(path, directory, index)
        duration = promo_duration(path)
        [0.15, 0.5, 0.85].each_with_index.map do |fraction, frame|
          output = File.join(directory, format("promo-%03d-%02d.png", index, frame))
          timestamp = format("%.3f", duration * fraction)
          capture_media!(@ffmpeg, "-y", "-loglevel", "error", "-ss", timestamp, "-i", path, "-frames:v", "1", output)
          output
        end
      end

      def promo_duration(path)
        stdout, _stderr, status = @capture.call(
          @ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1:nk=1", path, env: @env
        )
        duration = Float(stdout.to_s.strip, exception: false)
        status.success? && duration&.positive? ? duration : 1.0
      end

      def capture_media!(*command)
        _stdout, stderr, status = @capture.call(*command, env: @env)
        output = command.last
        unless status.success? && File.file?(output)
          raise Error, "media preparation failed: #{stderr.to_s.strip[0, 300]}"
        end

        output
      end

      def parse_review(stdout, stderr)
        JSON.parse(stdout)
      rescue JSON::ParserError
        {
          "status" => "INCONCLUSIVE",
          "reason" => "MASTER did not return review JSON",
          "stderr" => stderr.to_s.strip[0, 500],
        }
      end

      def finish(review, assets, status)
        review = { "status" => "INCONCLUSIVE", "reason" => "review process failed" } unless review.is_a?(Hash)
        selection = review["selected"]
        shortlist = review["shortlist"]
        recommended = status&.success? &&
                      review["editorial_status"] == "RECOMMENDED" &&
                      selection.is_a?(Hash) &&
                      shortlist.is_a?(Array) &&
                      selection["selected"].is_a?(String) &&
                      shortlist.include?(selection["selected"]) &&
                      selection["reason"].is_a?(String) &&
                      !selection["reason"].strip.empty?
        state = if recommended
                  "REVIEWED"
                elsif !status&.success?
                  "REVIEW_BLOCKED"
                else
                  "INCONCLUSIVE"
                end
        receipt = receipt(state, assets, review, status)
        write_receipt(receipt)
        receipt
      end

      def blocked(reason, assets)
        receipt = receipt("REVIEW_BLOCKED", assets, { "reason" => reason }, nil)
        write_receipt(receipt)
        receipt
      end

      def receipt(state, assets, master, status)
        {
          "schema" => "studio.selfie.review.v1",
          "generated_at" => Time.now.utc.iso8601,
          "status" => state,
          "publication_state" => state == "REVIEWED" ? "REVIEWED_EDITORIAL" : "REVIEW_BLOCKED",
          "provider" => {
            "vision" => @env["MASTER_VISION_MODEL"].to_s,
            "council" => @env["MASTER_COUNCIL_MODELS"].to_s,
            "external_review" => @env["MASTER_ALLOW_EXTERNAL_REVIEW"] == "1",
          },
          "reason" => master.is_a?(Hash) ? master["reason"] : nil,
          "assets" => assets.map do |path|
            { "path" => path.delete_prefix("#{@root}/"), "sha256" => Digest::SHA256.file(path).hexdigest }
          end,
          "master" => master,
          "process_status" => status&.exitstatus,
        }
      end

      def write_receipt(receipt)
        FileUtils.mkdir_p(@receipts)
        File.chmod(0o700, @receipts)
        name = "review-#{Time.now.utc.strftime("%Y%m%dT%H%M%S")}-#{SecureRandom.hex(4)}.json"
        path = File.join(@receipts, name)
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
          file.write(JSON.pretty_generate(receipt))
        end
        receipt["receipt"] = path.delete_prefix("#{@root}/")
        receipt
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  result = Studio::Visual::ReviewGate.new.run(paths: ARGV.empty? ? nil : ARGV)
  puts JSON.pretty_generate(result)
  exit(result["status"] == "REVIEW_BLOCKED" ? 3 : 0)
end
