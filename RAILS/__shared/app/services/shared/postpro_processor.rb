# frozen_string_literal: true

require "shared/contracts"
Shared::Contracts.require_contract("studio")
require "rbconfig"
require "fileutils"

module Shared
  # Runs STUDIO/photo/postpro/postpro.rb on Active Storage blobs (seeds, jobs, newsletters).
  module PostproProcessor
    VALID_PRESETS = %w[portrait landscape street blockbuster cinematic magic_hour indie polaroid].freeze

    module_function

    def script
      ::Contracts::Studio.postpro_script
    end

    def available?
      path = script
      !path.to_s.empty? && File.file?(path) && runnable?
    end

    # The tool loads libvips and numo at start-up, before it reads a flag, so
    # `--help` under the Ruby that will run it says whether it can start here.
    # A box without those gems then skips the photo, as it does with no script,
    # instead of marking every upload "failed".
    def runnable?
      return @runnable unless @runnable.nil?

      @runnable = system(RbConfig.ruby, script.to_s, "--help", out: File::NULL, err: File::NULL) ? true : false
    end

    def skip?
      !ENV.fetch("SKIP_DEMO_POSTPRO", "").to_s.empty? || !available?
    end

    def apply_to_record!(record, attachment_name, preset:, replace: true)
      attached = record.public_send(attachment_name)
      return false unless attached.attached?

      many = attached.is_a?(ActiveStorage::Attached::Many)
      return grade_each_in_place!(record, attachment_name, preset:) if many && replace

      apply_blob!(record, attached, many ? attached.blobs.first : attached.blob, preset:)
    end

    # Each photo of the set swaps its blob for the graded one and keeps its place
    # and its attachment. A graded blob says so, so a later run grades only what
    # is new. False when no photo was graded, and then nothing was touched.
    def grade_each_in_place!(record, attachment_name, preset:)
      photos = ActiveStorage::Attachment.where(record:, name: attachment_name.to_s).includes(:blob).order(:id)
      graded = photos.reject { |photo| photo.blob.metadata["graded"] }.count do |photo|
        original = photo.blob
        grade(original, preset:) do |io, filename|
          copy = ActiveStorage::Blob.create_and_upload!(io:, filename:, content_type: "image/jpeg",
                                                        metadata: { "graded" => preset.to_s })
          photo.update!(blob: copy)
          original.purge_later
        end
      end
      record.public_send("#{attachment_name}_attachments").reset if graded.positive?
      graded.positive?
    rescue StandardError => error
      log("postpro failed for #{record.class.name}##{record.id}: #{error.class}: #{error.message}")
      false
    end

    def apply_blob!(record, attached, blob, preset:)
      return false unless blob

      grade(blob, preset:) { |io, filename| attached.attach(io:, filename:, content_type: "image/jpeg") }
    rescue StandardError => error
      log("postpro failed for #{record.class.name}##{record.id}: #{error.class}: #{error.message}")
      false
    end

    # Yields the graded file and its name; false when there is none.
    def grade(blob, preset:)
      preset = preset.to_s
      return false unless VALID_PRESETS.include?(preset)
      return false if skip?

      Dir.mktmpdir("postpro") do |dir|
        ext = File.extname(blob.filename.to_s).downcase.presence || ".jpg"
        input = File.join(dir, "input#{ext}")
        output = File.join(dir, "output.jpg")

        File.open(input, "wb") { |file| blob.download { |chunk| file.write(chunk) } }
        return false unless run_script(input, output, preset)
        return false unless File.exist?(output) && File.size?(output).positive?

        base = File.basename(blob.filename.to_s, ".*")
        File.open(output, "rb") { |io| yield io, "#{base}_#{preset}.jpg" }
        true
      end
    end

    def run_script(input, output, preset)
      system(
        RbConfig.ruby, script.to_s,
        "--input", input, "--output", output, "--preset", preset.to_s,
        out: File::NULL, err: File::NULL
      )
    end

    def log(message)
      return unless defined?(Rails)

      Rails.logger.warn(message)
    end
  end
end
