#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "fileutils"
require "find"
require_relative "../../../MASTER/lib/master/production_host"
require "json"
require_relative "../../repligen/subprocess"
require "optparse"
require "pathname"
require_relative "consent"
require_relative "validate"

module Studio
  module Lora
    # Copies approved local subject material from a read-only pub4 checkout.
    # Dry-run is the default. It never copies datasets, loose weights, renders,
    # credentials, or consent records; consent remains local and subject-owned.
    class LocalMigration
      REPO_ROOT = File.expand_path("../../..", __dir__).freeze
      DESTINATION_ROOT = File.join(REPO_ROOT, "STUDIO", "photo", "selfie", "lora").freeze
      SOURCE_ROOTS = %w[
        STUDIO/repligen/lora
        STUDIO/photo/selfie/lora
        STUDIO/replicate/lora
        STUDIO/lora
        studio/lora
        studio/selfie/training
      ].freeze
      SUBJECTS = Validator::BATCH_SUBJECTS
      IMAGE_EXTENSIONS = %w[.jpg .jpeg .png .webp].freeze
      MAX_FILE_BYTES = 50 * 1024 * 1024

      JOHANN_HISTORY_COMMIT = "4c0211c821954003998593d147629e8716c09ded".freeze
      JOHANN_HISTORY_FILES = {
        "20240627_000251.jpg" => "08cf030b763a919a71bd4dc19aa1da48313faa89",
        "20240705_161331.jpg" => "1db28036f6397d1a2f30da8d38385e1ab85e976b",
        "20260725_015451.jpg" => "cac622e9a061181a99738074909f4ef639ee35d2",
      }.freeze

      class Error < StandardError; end

      # Git preserves executable bits, not privacy modes. Restore them only
      # on an explicit local request; validation itself remains read-only.
      def self.restore_private_modes!(root: DESTINATION_ROOT, env: ENV)
        raise Error, "private mode repair prohibited on production" if Master::ProductionHost.detected?(env: env)

        root = File.expand_path(root)
        unless File.directory?(root) && File.realpath(root) == root && File.stat(root).uid == Process.uid
          raise Error, "LoRA root must be a real current-user-owned directory"
        end

        names = Validator.subject_names(root: root)
        raise Error, "no private subject trees found" if names.empty?

        entries = names.flat_map do |name|
          Find.find(File.join(root, name)).map { |path| [path, private_entry!(path)] }
        end
        entries.each { |path, stat| restore_entry_mode!(path, stat) }
        names
      end

      def self.private_entry!(path)
        stat = File.lstat(path)
        unless stat.uid == Process.uid && (stat.directory? || (stat.file? && stat.nlink == 1))
          raise Error, "refusing linked, foreign-owned or nonregular private entry: #{path}"
        end
        stat
      end

      def self.restore_entry_mode!(path, original)
        raise Error, "private entry path changed: #{path}" unless File.realpath(path) == path

        File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
          current = file.stat
          unless [current.dev, current.ino, current.uid, current.ftype, current.nlink] ==
                 [original.dev, original.ino, original.uid, original.ftype, original.nlink]
            raise Error, "private entry identity changed: #{path}"
          end
          mode = current.directory? || (current.mode & 0o100).positive? ? 0o700 : 0o600
          file.chmod(mode) unless (current.mode & 0o7777) == mode
        end
      end
      private_class_method :private_entry!, :restore_entry_mode!

      def self.run(argv)
        options = {
          source: File.expand_path("../../../../pub4", __dir__),
          subject: nil, apply: false, include_sources: false,
          restore_johann_history: false
        }
        OptionParser.new do |parser|
          parser.banner = "Usage: ruby STUDIO/photo/selfie/migrate_local.rb [options]"
          parser.on("--from PATH", "read-only local pub4 checkout (default: ../pub4)") { |value| options[:source] = File.expand_path(value) }
          parser.on("--subject NAME", "migrate one subject only") { |value| options[:subject] = value }
          parser.on("--include-sources", "include existing sources/ and references/ after rights preflight") { options[:include_sources] = true }
          parser.on("--restore-johann-history", "include three hash-verified Johann originals from Git history") { options[:restore_johann_history] = true }
          parser.on("--apply", "copy approved local files; default is read-only dry-run") { options[:apply] = true }
          parser.on("-h", "--help", "show this help") { puts parser; return { "status" => "help" } }
        end.parse!(argv)

        raise Error, "unexpected arguments: #{argv.join(" ")}" unless argv.empty?
        raise Error, "invalid subject name" if options[:subject] && !SUBJECTS.include?(options[:subject])
        raise Error, "--restore-johann-history applies only to Johann" if options[:restore_johann_history] && options[:subject] && options[:subject] != "johann"

        source = File.expand_path(options[:source])
        raise Error, "source checkout does not exist: #{source}" unless File.directory?(source)
        raise Error, "source checkout must contain .git" unless File.exist?(File.join(source, ".git"))

        migration_summary(source, options)
      end

      def self.migration_summary(source, options)
        names = options[:subject] ? [options[:subject]] : SUBJECTS
        reports = names.map { |name| new(source_checkout: source, **options.reject { |key, _| key == :source || key == :subject }).migrate(name) }
        {
          "schema" => "studio.lora.local_migration.v1",
          "status" => reports.any? { |report| report["status"] == "BLOCKED" } ? "BLOCKED" : "REVIEW",
          "mode" => options[:apply] ? "apply" : "dry_run",
          "source_checkout" => source,
          "source_read_only" => true,
          "provider_calls" => 0,
          "subjects" => reports
        }
      end
      private_class_method :migration_summary

      def initialize(source_checkout:, destination_root: DESTINATION_ROOT, apply: false, include_sources: false, restore_johann_history: false)
        @source_checkout = File.expand_path(source_checkout)
        @destination_root = File.expand_path(destination_root)
        @apply = apply
        @include_sources = include_sources
        @restore_johann_history = restore_johann_history
      end

      def migrate(subject)
        destination = File.join(@destination_root, subject)
        candidates = migration_candidates(subject)
        entries = candidates.flat_map { |root| planned_entries(root) }
        entries.concat(johann_history_entries) if subject == "johann" && @restore_johann_history
        entries = deduplicate(entries)

        return { "subject" => subject, "status" => "NO_SOURCE", "copied" => [] } if entries.empty?

        conflicts = migration_conflicts(destination, entries)
        unless conflicts.empty?
          return {
            "subject" => subject, "status" => "BLOCKED",
            "reason" => "destination already contains files; refusing to overwrite",
            "conflicts" => conflicts
          }
        end

        required_sources = required_source_sets(entries)
        if @apply
          apply_migration(destination, subject, candidates, entries, required_sources)
        else
          review_migration(subject, candidates, entries, required_sources)
        end
      rescue Error, SystemCallError, IOError => error
        { "subject" => subject, "status" => "BLOCKED", "reason" => "#{error.class}: #{error.message}" }
      end

      private

      def migration_candidates(subject)
        SOURCE_ROOTS.filter_map do |root|
          path = File.join(@source_checkout, root, subject)
          next unless File.exist?(path) || File.symlink?(path)

          reject_symlink_components!(@source_checkout, path)
          next unless File.directory?(path)

          path
        end
      end

      def migration_conflicts(destination, entries)
        entries.filter_map do |entry|
          target = File.join(destination, entry.fetch(:relative))
          entry.fetch(:relative) if File.exist?(target) || File.symlink?(target)
        end
      end

      def apply_migration(destination, subject, candidates, entries, required_sources)
        consent = require_migration_consent!(destination, subject, required_sources)
        unless consent.fetch("valid")
          return {
            "subject" => subject, "status" => "BLOCKED",
            "reason" => "private generation consent and source-rights evidence are incomplete",
            "errors" => consent.fetch("errors")
          }
        end
        copied = apply_entries(destination, entries)
        {
          "subject" => subject, "status" => "COPIED",
          "legacy_directories" => candidates.map { |path| path.delete_prefix("#{@source_checkout}/") },
          "required_source_sets" => required_sources,
          "copied" => copied
        }
      end

      def require_migration_consent!(destination, subject, required_sources)
        raise Error, "destination subject directory is a symlink" if File.symlink?(destination)
        raise Error, "destination subject directory must already exist with its private consent record" unless File.directory?(destination)
        File.chmod(0o700, destination)
        Consent.validate(
          subject:, subject_directory: destination,
          required_sources: (Consent.required_source_sets(subject:, subject_directory: destination) + required_sources).uniq,
          action: :generation
        )
      end

      def review_migration(subject, candidates, entries, required_sources)
        {
          "subject" => subject, "status" => "REVIEW",
          "legacy_directories" => candidates.map { |path| path.delete_prefix("#{@source_checkout}/") },
          "required_source_sets" => required_sources,
          "planned" => entries.map { |entry| { "path" => entry.fetch(:relative), "bytes" => entry.fetch(:bytes), "sha256" => entry.fetch(:sha256) } },
          "note" => "No files copied. Apply requires a valid private consent.yml and separate rights evidence."
        }
      end

      def planned_entries(root)
        entries = []
        env = File.join(root, "subject.env")
        env = File.join(root, "ai_toolkit", "subject.env") unless File.file?(env)
        reject_symlink_components!(root, env) if File.exist?(env) || File.symlink?(env)
        entries << entry(env, "subject.env") if File.file?(env)

        entries.concat(planned_weight_manifests(root))

        if @include_sources
          %w[sources references].each do |name|
            directory = File.join(root, name)
            walk_files(directory).each do |path|
              relative = Pathname.new(path).relative_path_from(Pathname.new(directory)).to_s
              entries << entry(path, File.join(name, relative))
            end
          end
        end
        entries
      end

      def planned_weight_manifests(root)
        weights_root = File.join(root, "weights")
        raise Error, "refusing symlink weights directory: #{weights_root}" if File.symlink?(weights_root)
        return [] unless File.directory?(weights_root)

        Dir.children(weights_root).sort.flat_map { |model| planned_model_manifest(root, weights_root, model) }
      end

      def planned_model_manifest(root, weights_root, model)
        model_root = File.join(weights_root, model)
        raise Error, "refusing symlink model directory: #{model_root}" if File.symlink?(model_root)
        return [] unless File.directory?(model_root)

        manifest = File.join(model_root, "replicate_training.json")
        reject_symlink_components!(root, manifest) if File.exist?(manifest) || File.symlink?(manifest)
        File.file?(manifest) ? [entry(manifest, File.join("weights", model, "replicate_training.json"))] : []
      end

      def walk_files(directory)
        raise Error, "refusing symlink source directory: #{directory}" if File.symlink?(directory)
        return [] unless File.directory?(directory)

        Dir.glob(File.join(directory, "**", "*"), File::FNM_DOTMATCH).sort.filter_map do |path|
          next if %w[. ..].include?(File.basename(path))

          stat = File.lstat(path)
          raise Error, "refusing symlink in local source tree: #{path}" if stat.symlink?
          if stat.directory?
            raise Error, "nested source directory must be owned by the current user: #{path}" unless stat.uid == Process.uid
            next
          end
          raise Error, "unsupported source entry: #{path}" unless stat.file?
          raise Error, "source file exceeds #{MAX_FILE_BYTES} bytes: #{path}" if stat.size > MAX_FILE_BYTES
          raise Error, "source file is not owned by the current user: #{path}" unless stat.uid == Process.uid
          raise Error, "source file is hard-linked: #{path}" unless stat.nlink == 1
          extension = File.extname(path).downcase
          raise Error, "unsupported file in source tree: #{path}" unless IMAGE_EXTENSIONS.include?(extension) || extension == ".txt"

          path
        end
      end

      def reject_symlink_components!(root, path)
        base = File.expand_path(root)
        expanded = File.expand_path(path)
        raise Error, "source path escapes the subject directory: #{path}" unless expanded.start_with?("#{base}#{File::SEPARATOR}")

        cursor = base
        expanded.delete_prefix("#{base}#{File::SEPARATOR}").split(File::SEPARATOR).each do |part|
          cursor = File.join(cursor, part)
          raise Error, "refusing symlink in source path: #{cursor}" if File.symlink?(cursor)
        end
      end

      def entry(source, relative)
        stat = File.lstat(source)
        raise Error, "legacy input is not a regular file: #{source}" unless stat.file? && !stat.symlink?
        raise Error, "legacy input is not owned by the current user: #{source}" unless stat.uid == Process.uid
        raise Error, "legacy input exceeds #{MAX_FILE_BYTES} bytes: #{source}" if stat.size > MAX_FILE_BYTES
        raise Error, "legacy input is hard-linked: #{source}" unless stat.nlink == 1

        { source:, relative:, bytes: stat.size, sha256: Digest::SHA256.file(source).hexdigest }
      end

      def johann_history_entries
        JOHANN_HISTORY_FILES.map do |filename, expected_sha|
          source_path = "STUDIO/selfie/lora/johann/sources/#{filename}"
          revision = "#{JOHANN_HISTORY_COMMIT}:#{source_path}"
          bytes, error, status = Studio::Subprocess.capture3(
            "git", "-C", @source_checkout, "show", revision, timeout: 120, binmode: true
          )
          raise Error, "cannot recover #{source_path} from read-only Git history: #{error.strip}" unless status.success?

          actual = Digest::SHA1.hexdigest("blob #{bytes.bytesize}\0".b + bytes)
          raise Error, "historical Git blob hash mismatch for #{filename}" unless actual == expected_sha

          {
            bytes:, sha256: Digest::SHA256.hexdigest(bytes),
            relative: File.join("sources", "archive", filename),
            history_bytes: bytes
          }
        end
      end

      def deduplicate(entries)
        indexed = {}
        entries.each do |item|
          path = item.fetch(:relative)
          if indexed.key?(path)
            raise Error, "legacy sources disagree at #{path}; compare them locally before migration" unless indexed.fetch(path).fetch(:sha256) == item.fetch(:sha256)
          else
            indexed[path] = item
          end
        end
        indexed.values
      end

      def required_source_sets(entries)
        sets = []
        entries.each do |entry|
          path = entry.fetch(:relative)
          if path.start_with?("references/")
            sets << "reference_photographs"
          elsif path.start_with?("sources/")
            sets << "subject_sources"
          end
        end
        sets.uniq
      end

      def prepare_destination_parent!(parent, destination)
        root = File.realpath(destination)
        expanded = File.expand_path(parent)
        return if expanded == root
        raise Error, "destination path escapes the subject directory" unless expanded.start_with?("#{root}#{File::SEPARATOR}")

        cursor = root
        expanded.delete_prefix("#{root}#{File::SEPARATOR}").split(File::SEPARATOR).each do |part|
          cursor = File.join(cursor, part)
          raise Error, "refusing symlink in destination path: #{cursor}" if File.symlink?(cursor)
          if File.exist?(cursor)
            raise Error, "destination parent is not a directory: #{cursor}" unless File.directory?(cursor)
          else
            Dir.mkdir(cursor, 0o700)
          end
          File.chmod(0o700, cursor)
        end
      end

      def apply_entries(destination, entries)
        created = []
        begin
          entries.each { |item| copy_entry!(destination, item, created) }
        rescue StandardError => error
          retained = created.map { |path| path.delete_prefix("#{destination}/") }
          detail = retained.empty? ? "no destination files were created" :
            "retained #{retained.length} destination path(s): #{retained.join(", ")}"
          raise Error,
                "migration interrupted; #{detail}; no files were deleted: #{error.class}: #{error.message}"
        end
        created.map do |path|
          { "path" => path.delete_prefix("#{destination}/"), "bytes" => File.size(path), "mode" => "0600" }
        end
      end

      def copy_entry!(destination, item, created)
        target = File.join(destination, item.fetch(:relative))
        raise Error, "destination already exists: #{item.fetch(:relative)}" if File.exist?(target) || File.symlink?(target)

        parent = File.dirname(target)
        prepare_destination_parent!(parent, destination)
        # Register the exclusive destination before writing so an
        # interrupted copy can report every retained path. Never roll back
        # by deleting subject material already written to the destination.
        File.open(target, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
          created << target
          digest = Digest::SHA256.new

          copied = item[:history_bytes] ? write_history_bytes!(output, item, digest) : copy_source_stream!(output, item, digest)

          raise Error, "legacy source changed after preflight: #{item.fetch(:source)}" if !item[:history_bytes] && copied != item.fetch(:bytes)
          raise Error, "legacy source SHA-256 changed after preflight: #{item.fetch(:relative)}" unless digest.hexdigest == item.fetch(:sha256)
          output.flush
          output.fsync
        end
        File.chmod(0o600, target)
        target
      end

      def write_history_bytes!(output, item, digest)
        bytes = item.fetch(:history_bytes)
        copied = bytes.bytesize
        raise Error, "historical source exceeds #{MAX_FILE_BYTES} bytes" if copied > MAX_FILE_BYTES
        digest.update(bytes)
        output.write(bytes)
        copied
      end

      def copy_source_stream!(output, item, digest)
        source = item.fetch(:source)
        before = File.lstat(source)
        raise Error, "legacy source changed or became a symlink: #{source}" unless before.file? && !before.symlink?
        raise Error, "legacy source became hard-linked: #{source}" unless before.nlink == 1

        copied = 0
        File.open(source, "rb") do |input|
          opened = input.stat
          current = File.lstat(source)
          same_file = opened.dev == current.dev && opened.ino == current.ino
          unless same_file && opened.file? && opened.uid == Process.uid &&
                 opened.nlink == 1 && opened.size == item.fetch(:bytes)
            raise Error, "legacy source changed after preflight: #{source}"
          end

          while (chunk = input.read(1024 * 1024))
            copied += chunk.bytesize
            raise Error, "legacy source grew beyond #{MAX_FILE_BYTES} bytes: #{source}" if copied > MAX_FILE_BYTES
            digest.update(chunk)
            output.write(chunk)
          end
        end
        copied
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    puts JSON.pretty_generate(Studio::Lora::LocalMigration.run(ARGV))
  rescue Studio::Lora::LocalMigration::Error, OptionParser::ParseError, SystemCallError => error
    warn "BLOCKED: #{error.class}: #{error.message}"
    exit 2
  end
end
