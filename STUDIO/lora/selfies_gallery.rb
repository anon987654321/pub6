#!/usr/bin/env ruby
# frozen_string_literal: true

# selfies_gallery — build the manifest the selfies page reads.
#
# The gallery (STUDIO/lora/selfies/selfies.html) shows a subject's stills and films over the
# dilla bed. The renders live in STUDIO/lora/ and are not tracked; this tool
# scans them and writes STUDIO/lora/selfies/manifest.js, the one generated file the
# page needs, so the page stays static and the media stays private and out of
# git.
#
#   ruby STUDIO/lora/selfies_gallery.rb
#   ruby STUDIO/lora/selfies_gallery.rb --subject ragnhild --soundtrack lora/selfies/dilla.mp3
#   ruby STUDIO/lora/selfies_gallery.rb api '{"action":"build"}'
#
# It reads only; it never renders, uploads or deletes. Each included subject
# must separately approve publication and source rights. A film is a still that
# has an animation beside it: the animate step writes <stem>.mp4 and, when a
# soundtrack is laid under it, <stem>_audio.mp4. The scored cut is preferred.

require "json"
require "optparse"
require "fileutils"
require "tempfile"
require_relative "../replicate/api"
require_relative "consent"

module Studio
  module Visual
    class SelfiesGallery
      ROOT = File.expand_path("..", __dir__).freeze
      LORA = File.join(ROOT, "lora").freeze
      DEFAULT_OUT = File.join(ROOT, "lora", "selfies", "manifest.js").freeze
      DEFAULT_SOUNDTRACK = "lora/selfies/dilla.mp3".freeze

      STILL_EXTENSIONS = %w[jpg jpeg png webp].freeze
      FILM_EXTENSIONS = %w[mp4 webm mov].freeze
      # A render's stem: <subject>_selfie_NN or <subject>_film_STAMP. postpro
      # prefixes its graded still, so the leading token is what names the subject.
      SUBJECT = /\A(?:(?:postpro_)?(?<subject>[a-zA-Z0-9_-]+?))_(?:selfie|film)_/i.freeze

      def initialize(root: LORA, out: DEFAULT_OUT, subject: nil, soundtrack: DEFAULT_SOUNDTRACK, consent_root: nil)
        @root = File.expand_path(root)
        @out = File.expand_path(out)
        @subject = subject&.to_s
        @soundtrack = soundtrack&.to_s
        @consent_root = File.expand_path(consent_root || root)
      end

      def build
        raise ArgumentError, "lora directory is not readable: #{@root}" unless File.directory?(@root)

        stills = files(STILL_EXTENSIONS)
        films = files(FILM_EXTENSIONS)
        publication_subjects = (stills + films).filter_map { |path| subject_of(path) }.uniq
        publication_subjects.select! { |name| name == @subject } if @subject
        approved_subjects = publication_subjects.each_with_object([]) do |name, approved|
          begin
            Studio::Lora::Consent.require!(
              subject: name, subject_directory: File.join(@consent_root, name), action: :publication
            )
            approved << name
          rescue Studio::Lora::Consent::Error
            # Consent withdrawal must not leave a previous manifest exposing
            # the subject. Rebuild without that subject rather than aborting
            # before the new, restricted manifest replaces the old one.
            next
          end
        end
        blocked_subjects = publication_subjects.length - approved_subjects.length
        scored = films.select { |path| File.basename(path, ".*").end_with?("_audio") }

        items = []
        stills.each do |path|
          subject = subject_of(path) or next
          next unless approved_subjects.include?(subject)

          clip = film_for(path, films, scored)
          items << {
            "kind" => "still",
            "subject" => subject,
            "src" => relative(path),
            "caption" => caption(subject, path)
          }
          if clip
            items << {
              "kind" => "film",
              "subject" => subject,
              "src" => relative(clip),
              "poster" => relative(path),
              "caption" => "#{caption(subject, path)} (film)"
            }
          end
        end

        # A film with no still beside it still belongs in the gallery. The
        # scored cut is checked first so it is the one listed when both exist.
        (scored + films).uniq.each do |path|
          next if items.any? { |item| item["src"] == relative(path) }

          subject = subject_of(path) or next
          next unless approved_subjects.include?(subject)

          items << {
            "kind" => "film",
            "subject" => subject,
            "src" => relative(path),
            "caption" => "#{subject} film"
          }
        end

        blank = items.reject { |item| item["caption"].to_s.strip != "" }
        unless blank.empty?
          raise ArgumentError,
                "gallery items require non-empty captions; blank for: "                 "#{blank.map { |item| item["src"] }.join(", ")}"
        end

        manifest = {
          "generated_by" => "STUDIO/lora/selfies_gallery.rb",
          "publication_state" => blocked_subjects.zero? ? "READY" : "PARTIAL",
          "excluded_subject_count" => blocked_subjects,
          "subjects" => items.map { |item| item["subject"] }.uniq.sort,
          "count" => items.count { |item| item["kind"] == "still" },
          "soundtrack" => soundtrack_path,
          "items" => items
        }
        write(manifest)
        manifest
      end

      private

      def files(extensions)
        paths = Dir[File.join(@root, "**", "*")].select do |path|
          File.file?(path) && !File.symlink?(path) &&
            extensions.include?(File.extname(path).delete_prefix(".").downcase)
        end
        return paths.sort unless extensions == STILL_EXTENSIONS

        # Keep raw provider originals on disk, but show the graded take when
        # its postpro_ counterpart exists. This preserves the historical
        # gallery presentation without throwing away the ungraded source.
        graded_stems = paths.filter_map do |path|
          name = File.basename(path, File.extname(path))
          name.delete_prefix("postpro_") if name.start_with?("postpro_")
        end
        paths.reject do |path|
          name = File.basename(path, File.extname(path))
          !name.start_with?("postpro_") && graded_stems.any? { |stem| stem.start_with?("#{name}_") }
        end.sort
      end

      def subject_of(path)
        match = SUBJECT.match(File.basename(path))
        match && match[:subject]
      end

      # The animation of a still shares its stem; the scored cut wins over the
      # silent original when both exist.
      def film_for(still, films, scored)
        stem = File.basename(still, ".*")
        directory = File.dirname(still)
        candidates = scored + films
        candidates.find do |path|
          File.dirname(path) == directory && File.basename(path, ".*").start_with?(stem)
        end
      end

      def caption(subject, path)
        raise ArgumentError, "gallery caption subject must be present" if subject.to_s.strip.empty?

        index = File.basename(path)[/_selfie_(\d+)/, 1]
        text = index ? "#{subject} selfie #{index}" : "#{subject} still"
        raise ArgumentError, "gallery caption must be non-empty for #{path}" if text.strip.empty?
        text
      end

      def relative(path)
        path.delete_prefix("#{ROOT}/")
      end

      # Only record a soundtrack that exists; a missing bed is not an error, the
      # page simply omits the control.
      def soundtrack_path
        return nil if @soundtrack.nil? || @soundtrack.empty?

        candidate = File.expand_path(@soundtrack, ROOT)
        File.file?(candidate) ? relative(candidate) : @soundtrack
      end

      def write(manifest)
        directory = File.dirname(@out)
        FileUtils.mkdir_p(directory)
        raise ArgumentError, "gallery manifest destination is a symlink" if File.symlink?(@out)
        if File.exist?(@out) && !File.file?(@out)
          raise ArgumentError, "gallery manifest destination is not a regular file"
        end

        body = "// Generated by STUDIO/lora/selfies_gallery.rb — do not edit.\n" \
               "window.STUDIO_SELFIES = #{JSON.pretty_generate(manifest)};\n"
        Tempfile.create([".selfies-manifest-", ".tmp"], directory, mode: 0o600) do |file|
          file.write(body)
          file.flush
          file.fsync
          file.chmod(0o600)
          file.close
          File.rename(file.path, @out)
        end
        File.chmod(0o600, @out)
        manifest
      end
    end

    # The CLI: build the manifest, optionally scoped to one subject.
    module SelfiesGalleryCLI
      module_function

      def run(argv)
        if Studio::Api.requested?(argv)
          return Studio::Api.respond(actions, argv:)
        end

        options = { subject: nil, out: SelfiesGallery::DEFAULT_OUT, soundtrack: SelfiesGallery::DEFAULT_SOUNDTRACK }
        OptionParser.new do |parser|
          parser.banner = "usage: ruby STUDIO/lora/selfies_gallery.rb [options]"
          parser.on("--subject NAME", "limit to one subject") { |value| options[:subject] = value }
          parser.on("--out PATH", "manifest path") { |value| options[:out] = value }
          parser.on("--soundtrack PATH", "recorded bed, relative to STUDIO/") { |value| options[:soundtrack] = value }
        end.parse!(argv)

        manifest = SelfiesGallery.new(out: options[:out], subject: options[:subject],
                                      soundtrack: options[:soundtrack]).build
        puts JSON.generate(manifest)
      end

      def actions
        {
          "build" => lambda do |request|
            SelfiesGallery.new(
              out: request.fetch("out", SelfiesGallery::DEFAULT_OUT),
              subject: request["subject"],
              soundtrack: request.fetch("soundtrack", SelfiesGallery::DEFAULT_SOUNDTRACK)
            ).build
          end
        }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Studio::Visual::SelfiesGalleryCLI.run(ARGV)
end
