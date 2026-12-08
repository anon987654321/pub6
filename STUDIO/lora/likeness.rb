# frozen_string_literal: true

require_relative "face_embed"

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
