# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "time"
require "tmpdir"
require "rbconfig"
require_relative "../../repligen/subprocess"
require_relative "consent"
require_relative "judge"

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
        observations = selected.to_h { |path| [path.delete_prefix("#{@root}/"), Observation.read(path).to_h] }
        configured, missing = review_configured
        unless configured
          return inconclusive_without_vision(missing, selected, observations)
        end

        images = nil
        Dir.mktmpdir("studio-review-") do |directory|
          File.chmod(0o700, directory)
          images = prepare(selected, directory)
          return blocked("review needs at least two distinct images", selected) if images.length < 2

          stdout, stderr, status = @capture.call(RbConfig.ruby, @master, "photo-review", *images, env: @env)
          review = parse_review(stdout, stderr)
          return finish(review, selected, status, observations)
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

      # Unavailable vision is INCONCLUSIVE, not a blocked run: the local
      # observations stay real and hash-bound, and only the classes a vision
      # model owns go unproven.
      def inconclusive_without_vision(missing, assets, observations)
        receipt = receipt("INCONCLUSIVE", assets, { "reason" => missing }, nil)
        receipt["verdicts"] = verdicts(master_review: nil, status_ok: false, observations:)
        receipt["observations"] = observations
        write_receipt(receipt)
        receipt
      end

      # The five verdict classes separate: technical and consent are local,
      # artistic and likeness need their own evidence, release follows the
      # publication state. An artistic INCONCLUSIVE never claims technical
      # failure, and the reverse.
      def verdicts(master_review:, status_ok:, observations: {})
        {
          "technical" => technical_verdict(observations),
          "artistic" => artistic_verdict(master_review, status_ok),
          "likeness" => "INCONCLUSIVE",
          "consent" => "INCONCLUSIVE",
          "release" => "REVIEW_BLOCKED",
          "vision_required" => Observation::VISION_ONLY,
        }
      end

      # One calibrated, scale-stable floor decides locally: blown highlights
      # above the judge's clipping ceiling. The other measured dimensions stay
      # data in the receipt; their thresholds assume the vips-resolution grid.
      def technical_verdict(observations)
        measured = observations.values.select { |entry| entry["metrics"] }
        return "INCONCLUSIVE" if measured.empty?

        ceiling = Studio::Lora::Judge.load_thresholds.fetch("clipping")
        breaches = measured.flat_map do |entry|
          value = entry.dig("metrics", "clipping")
          next [] unless value && value > ceiling

          ["#{entry["format"]}: clipping=#{value}% above #{ceiling}%"]
        end
        breaches.empty? ? "PASS" : "FAIL"
      end

      def artistic_verdict(master_review, status_ok)
        recommended = status_ok && master_review.is_a?(Hash) &&
                      master_review["editorial_status"] == "RECOMMENDED"
        recommended ? "RECOMMENDED" : "INCONCLUSIVE"
      end

      def finish(review, assets, status, observations = {})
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
        receipt["observations"] = observations
        receipt["verdicts"] = verdicts(master_review: review, status_ok: status&.success?, observations:)
        receipt["verdicts"]["release"] = state == "REVIEWED" ? "RELEASED_EDITORIAL" : "REVIEW_BLOCKED"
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

# Local, dependency-free image observation for the editorial review path
# (SC-15). It inspects actual pixels for what pure Ruby can measure —
# hierarchy, negative space, framing, geometry, tone, texture and horizontal
# counterpoint — and names, never invents, the dimensions that need a vision
# model: gesture, gaze, lighting direction, optics and individuality.
#
# Every observation binds to the file bytes it measured with sha256, and the
# metric map carries its own digest, so a receipt can be re-verified against
# the exact image it read. Undecodable bytes and oversized frames yield an
# explicit unavailable result, never a guess.

require "digest"
require "json"
require "zlib"

module Studio
  module Visual
    module Observation
      MAX_DECODE_PIXELS = 4096 * 4096
      MAX_DECODE_EDGE = 8192
      MAX_EDGE = 1024
      SPECULAR_FLOOR = 0.80
      CLIPPING_FLOOR = 0.99
      # The dimensions a local reading cannot decide; a vision model owns them.
      VISION_ONLY = %w[gesture gaze lighting optics individuality].freeze

      Result = Struct.new(:sha256, :format, :width, :height, :metrics, :reason, keyword_init: true) do
        def measurable? = metrics.is_a?(Hash)

        def to_h
          base = { "sha256" => sha256, "format" => format, "width" => width, "height" => height }
          measurable? ? base.merge("metrics" => metrics, "metrics_sha256" => Digest::SHA256.hexdigest(JSON.generate(metrics))) :
            base.merge("metrics" => nil, "unavailable" => reason)
        end
      end

      PNG_SIGNATURE = "\x89PNG\r\n\x1a\n".b.freeze
      JPEG_SIGNATURE = "\xFF\xD8\xFF".b.freeze

      module_function

      def read(path)
        bytes = File.binread(path)
        sha256 = Digest::SHA256.hexdigest(bytes)
        case identify(bytes)
        when :png then png(sha256, bytes)
        when :jpeg
          width, height = jpeg_size(bytes)
          Result.new(sha256:, format: "jpeg", width: width, height: height, metrics: nil,
                     reason: "jpeg pixel decode unavailable locally; dimensions only")
        else Result.new(sha256:, format: "unknown", width: nil, height: nil, metrics: nil,
                        reason: "not a decodable PNG or JPEG")
        end
      rescue SystemCallError, IOError => e
        Result.new(sha256: nil, format: "unreadable", width: nil, height: nil, metrics: nil,
                   reason: "#{e.class}: #{e.message}")
      end

      def identify(bytes)
        return :png if bytes.bytesize > 8 && bytes.byteslice(0, 8) == PNG_SIGNATURE
        return :jpeg if bytes.bytesize > 3 && bytes.byteslice(0, 3) == JPEG_SIGNATURE

        :unknown
      end

      # PNG: signature, IHDR dimensions, then inflate the IDAT stream and
      # unfilter scanlines. Only 8-bit depth and the RGB/RGBA/greyscale/
      # greyscale+alpha colour types are decoded; anything else is unavailable.
      def png(sha256, bytes)
        width, height, depth, colour = png_header(bytes)
        return header_only(sha256) unless width && height
        unless depth == 8 && [0, 2, 4, 6].include?(colour)
          return Result.new(sha256:, format: "png", width: width, height: height, metrics: nil,
                            reason: "unsupported PNG depth or colour type (depth #{depth}, colour #{colour})")
        end
        return Result.new(sha256:, format: "png", width: width, height: height, metrics: nil,
                          reason: "frame exceeds the bounded decode budget (#{MAX_DECODE_PIXELS} pixels, #{MAX_DECODE_EDGE} on a side)") if
          width * height > MAX_DECODE_PIXELS || [width, height].max > MAX_DECODE_EDGE

        channels = { 0 => 1, 2 => 3, 4 => 2, 6 => 4 }.fetch(colour)
        luma = decode_png_luma(bytes, width, height, channels)
        Result.new(sha256:, format: "png", width: width, height: height,
                   metrics: measure(luma, width, height))
      rescue Zlib::Error, ArgumentError, IndexError => e
        Result.new(sha256:, format: "png", width: width, height: height, metrics: nil,
                   reason: "PNG stream failed to decode (#{e.class})")
      end

      def header_only(sha256)
        Result.new(sha256:, format: "png", width: nil, height: nil, metrics: nil,
                   reason: "PNG header unreadable; dimensions unavailable")
      end

      # Chunk layout after the signature: 4-byte length, "IHDR", then 13 data
      # bytes: width, height, bit depth, colour type, and three reserved bytes.
      def png_header(bytes)
        return [nil, nil, nil, nil] if bytes.bytesize < 29

        length = bytes.byteslice(8, 4).unpack1("N")
        type = bytes.byteslice(12, 4)
        return [nil, nil, nil, nil] unless length >= 13 && type == "IHDR"

        width = bytes.byteslice(16, 4).unpack1("N")
        height = bytes.byteslice(20, 4).unpack1("N")
        depth = bytes.getbyte(24)
        colour = bytes.getbyte(25)
        [width, height, depth, colour]
      end

      def decode_png_luma(bytes, width, height, channels)
        idat = png_idat(bytes)
        raw = Zlib::Inflate.inflate(idat)
        stride = width * channels
        expected = (stride + 1) * height
        raw = raw.byteslice(0, expected) if raw.bytesize > expected
        rows = []
        previous = Array.new(stride, 0)
        offset = 0
        height.times do
          filter = raw.getbyte(offset)
          line = raw.byteslice(offset + 1, stride).unpack("C#{stride}")
          offset += stride + 1
          unfilter_row!(line, filter, previous, channels)
          previous = line
          rows << line
        end
        downscale(rows, width, height, channels)
      end

      def png_idat(bytes)
        chunks = +""
        offset = 8
        while offset + 8 <= bytes.bytesize
          length = bytes.byteslice(offset, 4).unpack1("N")
          type = bytes.byteslice(offset + 4, 4)
          chunks << bytes.byteslice(offset + 8, length) if type == "IDAT"
          offset += 12 + length
        end
        raise ArgumentError, "PNG carries no IDAT" if chunks.empty?

        chunks
      end

      def unfilter_row!(line, filter, previous, channels)
        case filter
        when 0 then line
        when 1 then recon_sub!(line, channels)
        when 2 then line.each_index { |i| line[i] = (line[i] + previous[i]) & 0xFF }
        when 3 then recon_average!(line, previous, channels)
        when 4 then recon_paeth!(line, previous, channels)
        else raise ArgumentError, "unknown PNG filter #{filter}"
        end
      end

      def recon_sub!(line, channels)
        line.each_index do |i|
          line[i] = (line[i] + (i >= channels ? line[i - channels] : 0)) & 0xFF
        end
      end

      def recon_average!(line, previous, channels)
        line.each_index do |i|
          left = i >= channels ? line[i - channels] : 0
          line[i] = (line[i] + ((left + previous[i]) / 2)) & 0xFF
        end
      end

      def recon_paeth!(line, previous, channels)
        line.each_index do |i|
          a = i >= channels ? line[i - channels] : 0
          b = previous[i]
          c = i >= channels ? previous[i - channels] : 0
          line[i] = (line[i] + paeth_predictor(a, b, c)) & 0xFF
        end
      end

      def paeth_predictor(a, b, c)
        p = a + b - c
        pa = (p - a).abs
        pb = (p - b).abs
        pc = (p - c).abs
        pa <= pb && pa <= pc ? a : (pb <= pc ? b : c)
      end

      # Bounded: average the grid down to at most MAX_EDGE on the long side
      # before any measurement runs.
      def downscale(rows, width, height, channels)
        factor = [width, height].max > MAX_EDGE ? ([width, height].max.to_f / MAX_EDGE).ceil : 1
        return rows.map { |line| line.each_slice(channels).map { |px| luminance(px) } } if factor == 1

        out_width = (width.to_f / factor).ceil
        out_height = (height.to_f / factor).ceil
        out_height.times.map do |row|
          out_width.times.map do |column|
            red = green = blue = count = 0
            (row * factor...[(row + 1) * factor, height].min).each do |source_row|
              (column * factor...[(column + 1) * factor, width].min).each do |source_column|
                pixel = rows[source_row][source_column * channels, channels]
                red += pixel[0]
                green += pixel[1] || pixel[0]
                blue += pixel[2] || pixel[0]
                count += 1
              end
            end
            luminance([red / count, green / count, blue / count])
          end
        end
      end

      # Rec. 709 luma, normalized 0..1 — the same quantity the vips path reads.
      def luminance(pixel)
        r = pixel[0].to_f / 255
        g = (pixel[1] || pixel[0]).to_f / 255
        b = (pixel[2] || pixel[0]).to_f / 255
        0.2126 * r + 0.7152 * g + 0.0722 * b
      end

      # The measurable dimensions, named for the laws they serve. Texture is
      # the 3x3 Laplacian energy the postpro path uses, so both paths agree.
      def measure(grid, width, height)
        values = grid.flatten
        metrics = {
          "texture" => texture_energy(grid).round(6),
          "tonal_range" => deviation(values).round(6),
          "clipping" => (100.0 * values.count { |v| v >= CLIPPING_FLOOR } / values.size).round(6),
          "hierarchy" => hierarchy(values).round(6),
          "framing_offset" => framing_offset(grid, width, height)&.round(6),
          "counterpoint" => counterpoint(grid, width, height)&.round(6),
        }
        specular = specular_spread(values)
        metrics["specular_spread"] = specular if specular
        space = negative_space(grid, width, height)
        metrics["negative_space"] = space if space
        metrics.compact
      end

      def texture_energy(grid)
        height = grid.size
        width = grid.first.size
        energy = 0.0
        count = 0
        (1...height - 1).each do |row|
          (1...width - 1).each do |column|
            centre = grid[row][column]
            laplacian = 4 * centre - grid[row - 1][column] - grid[row + 1][column] -
                        grid[row][column - 1] - grid[row][column + 1]
            energy += laplacian * laplacian
            count += 1
          end
        end
        count.positive? ? Math.sqrt(energy / count) : 0.0
      end

      def deviation(values)
        mean = values.sum / values.size
        Math.sqrt(values.sum { |v| (v - mean)**2 } / values.size)
      end

      def specular_spread(grid)
        highlights = grid.select { |v| v >= SPECULAR_FLOOR }
        return nil if highlights.empty?

        deviation(highlights).round(6)
      end

      # Tonal hierarchy proxy: the spread between the 90th and 10th percentile
      # luminance. A flat frame reads near zero; a modelled one separates.
      def hierarchy(grid)
        sorted = grid.sort
        low = sorted[(0.1 * (sorted.size - 1)).round]
        high = sorted[(0.9 * (sorted.size - 1)).round]
        (high - low).clamp(0.0, 1.0)
      end

      # Share of the border band that sits near the border's own median
      # luminance: quiet ground around a subject, the ma of the frame.
      def negative_space(grid, width, height)
        border = border_values(grid, width, height)
        return nil if border.empty?

        sorted = border.sort
        median = sorted[sorted.size / 2]
        quiet = border.count { |v| (v - median).abs <= 0.05 }
        (quiet.to_f / border.size).round(6)
      end

      def border_values(grid, width, height)
        band = [(height / 20.0).ceil, 1].max
        values = []
        grid.first(band).each { |line| values.concat(line) }
        grid.last(band).each { |line| values.concat(line) }
        grid.each { |line| values.concat(line.first(band)) }
        grid.each { |line| values.concat(line.last(band)) }
        values
      end

      # Distance of the luminance-gradient centroid from frame centre,
      # normalized so 0.0 is centred and ~0.7 is a corner. Composition lead.
      def framing_offset(grid, width, height)
        total = 0.0
        x = y = 0.0
        grid.each_with_index do |line, row|
          line.each_with_index do |value, column|
            weight = gradient(grid, row, column)
            total += weight
            x += weight * column
            y += weight * row
          end
        end
        return nil if total.zero?

        dx = (x / total) / width - 0.5
        dy = (y / total) / height - 0.5
        Math.sqrt(dx * dx + dy * dy)
      end

      def gradient(grid, row, column)
        return 0.0 if row.zero? || column.zero? || row == grid.size - 1 || column == grid.first.size - 1

        (grid[row][column] - grid[row - 1][column]).abs +
          (grid[row][column] - grid[row][column - 1]).abs
      end

      # Horizontal mass asymmetry: |left - right| luminance share. A composed
      # counterpoint rarely sits at zero; a mirror-flat frame does.
      def counterpoint(grid, width, _height)
        left = right = 0.0
        grid.each do |line|
          half = line.size / 2
          left += line.first(half).sum
          right += line.last(half).sum
        end
        total = left + right
        return nil if total.zero?

        ((left - right).abs / total).round(6)
      end

      def jpeg_size(bytes)
        offset = 2
        while offset + 9 < bytes.bytesize
          return [nil, nil] if bytes.getbyte(offset) != 0xFF

          marker = bytes.getbyte(offset + 1)
          length = bytes.byteslice(offset + 2, 2).unpack1("n")
          if marker >= 0xC0 && marker <= 0xCF && ![0xC4, 0xC8, 0xCC].include?(marker)
            height = bytes.byteslice(offset + 5, 2).unpack1("n")
            width = bytes.byteslice(offset + 7, 2).unpack1("n")
            return [width, height]
          end

          offset += 2 + length
        end
        [nil, nil]
      end
    end
  end
end
