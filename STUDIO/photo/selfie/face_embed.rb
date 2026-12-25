# frozen_string_literal: true

require_relative "../../repligen/subprocess"

module Studio
  module Lora
    # Ruby ONNX port of the buffalo_l SCRFD detector and ArcFace recognizer.
    # ffmpeg decodes and resizes pixels; no Python process is involved.
    module FaceEmbed
      MODELS = ENV.fetch("STUDIO_FACE_MODELS",
                         File.expand_path("~/.insightface/models/buffalo_l"))
      DETECTOR = "det_10g.onnx"
      RECOGNIZER = "w600k_r50.onnx"
      INPUT_SIZE = 640
      CROP_SIZE = 112
      STRIDES = [8, 16, 32].freeze
      SCORE_KEYS = %w[448 471 494].freeze
      BBOX_KEYS = %w[451 474 497].freeze
      KPS_KEYS = %w[454 477 500].freeze
      SCORE_FLOOR = 0.5
      NMS_IOU = 0.4
      # ArcFace's 112x112 five-point template.
      TARGET = [
        [38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366],
        [41.5493, 92.3655], [70.7299, 92.2041]
      ].freeze

      module_function

      def available?
        return @available unless @available.nil?

        @available =
          begin
            require "onnxruntime"
            require "numo/narray"
            File.file?(File.join(MODELS, DETECTOR)) && File.file?(File.join(MODELS, RECOGNIZER))
          rescue LoadError
            false
          end
      end

      def analyse(path)
        width, height, rgb = image(path)
        detections = detect(path, width:, height:)
        embedding = detections.first ? embed_crop(width, height, rgb, detections.first["kps"]) : nil
        { width:, height:, rgb:, faces: detections, embedding: }
      end

      def faces(path)
        analyse(path)[:faces]
      end

      def embedding(path)
        analyse(path)[:embedding]
      end

      def centroid(vectors)
        valid = vectors.compact
        return nil if valid.empty?

        mean = Array.new(valid.first.length, 0.0)
        valid.each { |vector| vector.each_with_index { |value, index| mean[index] += value } }
        norm = Math.sqrt(mean.sum { |value| value * value })
        norm.zero? ? nil : mean.map { |value| value / norm }
      end

      def similarity(left, right)
        left.zip(right).sum { |a, b| a * b }
      end

      def image(path)
        stdout, stderr, status = Studio::Subprocess.capture3(
          {}, "ffprobe", "-v", "error", "-select_streams", "v:0",
          "-show_entries", "stream=width,height", "-of", "csv=s=x:p=0", path, timeout: 30
        )
        raise ArgumentError, "ffprobe failed: #{stderr.to_s.lines.last.to_s.strip}" unless status.success?

        width, height = stdout.strip.split("x").map(&:to_i)
        unless width.to_i.positive? && height.to_i.positive?
          raise ArgumentError, "could not read image dimensions: #{path}"
        end

        rgb, stderr, status = Studio::Subprocess.capture3(
          {}, "ffmpeg", "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-", timeout: 30
        )
        raise ArgumentError, "ffmpeg failed: #{stderr.to_s.lines.last.to_s.strip}" unless status.success?

        [width, height, rgb]
      end

      def detect(path, width: nil, height: nil)
        require_runtime!
        width, height, = image(path) if width.nil? || height.nil?
        new_height, new_width = scaled_dimensions(width, height)
        scale = new_height.to_f / height
        output = raw_detections(path, new_width, new_height)
        nms(scaled_detections(output, scale)).sort_by { |detection| -area(detection["bbox"]) }
      end

      def scaled_dimensions(width, height)
        ratio = height.to_f / width
        if ratio > 1.0
          [INPUT_SIZE, (INPUT_SIZE / ratio).to_i]
        else
          [(INPUT_SIZE * ratio).to_i, INPUT_SIZE]
        end
      end
      private_class_method :scaled_dimensions

      # Downscale and pad one frame to the network's input size, then run the
      # SCRFD detector over it.
      def raw_detections(path, new_width, new_height)
        frame, stderr, status = Studio::Subprocess.capture3(
          {}, "ffmpeg", "-v", "error", "-i", path,
          "-vf", "scale=#{new_width}:#{new_height},pad=#{INPUT_SIZE}:#{INPUT_SIZE}:0:0:black",
          "-f", "rawvideo", "-pix_fmt", "rgb24", "-", timeout: 30
        )
        raise ArgumentError, "ffmpeg detection frame failed: #{stderr.to_s.lines.last.to_s.strip}" unless status.success?

        pixels = Numo::UInt8.from_string(frame).reshape(INPUT_SIZE, INPUT_SIZE, 3).cast_to(Numo::SFloat)
        input = Numo::SFloat.zeros(1, 3, INPUT_SIZE, INPUT_SIZE)
        3.times { |channel| input[0, channel, true, true] = (pixels[true, true, channel] - 127.5) / 128.0 }
        detector.predict({ "input.1" => input })
      end
      private_class_method :raw_detections

      def scaled_detections(output, scale)
        detections = []
        STRIDES.each_with_index do |stride, index|
          centers = anchor_centers(stride)
          output[SCORE_KEYS[index]].each_with_index do |row, position|
            score = row.first
            next if score < SCORE_FLOOR

            cx, cy = centers[position]
            dx1, dy1, dx2, dy2 = output[BBOX_KEYS[index]][position].map { |value| value * stride }
            kps = output[KPS_KEYS[index]][position].each_slice(2).map do |dx, dy|
              [(cx + dx * stride) / scale, (cy + dy * stride) / scale]
            end
            detections << {
              "score" => score,
              "bbox" => [cx - dx1, cy - dy1, cx + dx2, cy + dy2].map { |value| value / scale },
              "kps" => kps
            }
          end
        end
        detections
      end
      private_class_method :scaled_detections

      def anchor_centers(stride)
        side = INPUT_SIZE / stride
        centers = []
        side.times { |y| side.times { |x| 2.times { centers << [x * stride, y * stride] } } }
        centers
      end

      def nms(detections)
        keep = []
        detections.sort_by { |detection| -detection["score"] }.each do |detection|
          keep << detection if keep.none? { |kept| iou(detection["bbox"], kept["bbox"]) > NMS_IOU }
        end
        keep
      end

      def iou(left, right)
        x1 = [left[0], right[0]].max
        y1 = [left[1], right[1]].max
        x2 = [left[2], right[2]].min
        y2 = [left[3], right[3]].min
        intersection = [x2 - x1, 0].max * [y2 - y1, 0].max
        union = area(left) + area(right) - intersection
        union.positive? ? intersection / union : 0.0
      end

      def area(bbox)
        (bbox[2] - bbox[0]) * (bbox[3] - bbox[1])
      end

      def embed_crop(width, height, rgb, kps)
        require_runtime!
        a, b, tx, ty = similarity_transform(kps)
        determinant = a * a + b * b
        input = Numo::SFloat.zeros(1, 3, CROP_SIZE, CROP_SIZE)
        CROP_SIZE.times do |y|
          CROP_SIZE.times do |x|
            u = (a * (x - tx) + b * (y - ty)) / determinant
            v = (-b * (x - tx) + a * (y - ty)) / determinant
            3.times do |channel|
              value = sample(rgb, width, height, u, v, channel)
              input[0, channel, y, x] = (value - 127.5) / 127.5
            end
          end
        end
        vector = recognizer.predict({ "input.1" => input })["683"].flatten
        norm = Math.sqrt(vector.sum { |value| value * value })
        norm.zero? ? nil : vector.map { |value| value / norm }
      end

      def similarity_transform(kps)
        count = kps.length
        source_x = kps.sum { |point| point[0] } / count
        source_y = kps.sum { |point| point[1] } / count
        target_x = TARGET.sum { |point| point[0] } / count
        target_y = TARGET.sum { |point| point[1] } / count
        dot = 0.0
        cross = 0.0
        spread = 0.0
        kps.each_with_index do |point, index|
          sx = point[0] - source_x
          sy = point[1] - source_y
          dx = TARGET[index][0] - target_x
          dy = TARGET[index][1] - target_y
          dot += sx * dx + sy * dy
          cross += sx * dy - sy * dx
          spread += sx * sx + sy * sy
        end
        a = dot / spread
        b = cross / spread
        [a, b, target_x - (a * source_x - b * source_y), target_y - (b * source_x + a * source_y)]
      end

      def sample(rgb, width, height, u, v, channel)
        return 0.0 if u < 0 || v < 0 || u >= width - 1 || v >= height - 1

        x = u.floor
        y = v.floor
        dx = u - x
        dy = v - y
        at = ->(px, py) { rgb.getbyte((py * width + px) * 3 + channel).to_f }
        top = at.call(x, y) * (1 - dx) + at.call(x + 1, y) * dx
        bottom = at.call(x, y + 1) * (1 - dx) + at.call(x + 1, y + 1) * dx
        top * (1 - dy) + bottom * dy
      end

      def detector
        require_runtime!
        @detector ||= OnnxRuntime::Model.new(File.join(MODELS, DETECTOR))
      end

      def recognizer
        require_runtime!
        @recognizer ||= OnnxRuntime::Model.new(File.join(MODELS, RECOGNIZER))
      end

      def require_runtime!
        return if available?

        raise ArgumentError, "onnxruntime, numo-narray and buffalo_l models are required"
      end
    end
  end
end

module Studio
  module Lora
    # ArcFace cosine similarity between a reference photograph and a candidate.
    # Ruby ONNX only; texture metrics stay in Judge so the identity gate can run
    # on a host without libvips. When the runtime is absent the result is
    # INCONCLUSIVE, never PASS.
    module Likeness
      THRESHOLD = 0.55

      module_function

      def likeness(reference:, candidate:, threshold: THRESHOLD)
        return inconclusive("no reference photograph") if reference.nil? || !File.file?(reference)
        return inconclusive("candidate is missing") unless candidate && File.file?(candidate)
        return inconclusive("onnxruntime or buffalo_l models unavailable") unless FaceEmbed.available?

        reference_vector = FaceEmbed.embedding(reference)
        candidate_vector = FaceEmbed.embedding(candidate)
        return inconclusive("no face detected") if reference_vector.nil? || candidate_vector.nil?

        similarity = FaceEmbed.similarity(reference_vector, candidate_vector)
        {
          "state" => similarity >= threshold ? "PASS" : "FAIL",
          "metric" => "arcface_cosine",
          "similarity" => similarity.round(4),
          "threshold" => threshold,
          "reference" => File.basename(reference)
        }
      rescue StandardError => error
        inconclusive("#{error.class}: #{error.message[0, 120]}")
      end

      def available?
        FaceEmbed.available?
      end

      def inconclusive(reason)
        { "state" => "INCONCLUSIVE", "metric" => "arcface_cosine", "reason" => reason }
      end
    end
  end
end
