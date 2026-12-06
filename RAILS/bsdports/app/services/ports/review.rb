# frozen_string_literal: true

require "pathname"

module Ports
  class Review
    Result = Data.define(:issues, :source_status, :source_path, :mismatches)

    # COMMENT shorter than this is a label, not a description.
    WEAK_COMMENT_LENGTH = 20

    # The indexed value of each field and its one owner on the port. MAINTAINER
    # is mirrored from the tree onto ports.maintainer by the importer; the
    # Maintainer record is a derived relation, not an independent statement, so
    # reading it here would compare the tree with itself.
    INDEXED_VALUE = {
      comment: ->(port) { port.comment },
      homepage: ->(port) { port.homepage },
      maintainer: ->(port) { port[:maintainer] },
      version: ->(port) { port.version },
    }.freeze

    def self.call(port:, tree_path: nil) = new(port:, tree_path:).call

    def initialize(port:, tree_path: nil)
      @port = port
      @tree_path = tree_path
    end

    def call
      issues = metadata_issues
      root = TreeLocator.resolve(platform: @port.platform, override: @tree_path)
      return result(issues, :unavailable, nil) unless root

      port_dir = port_directory(root)
      return result(issues << :missing_port_directory, :missing, port_dir.to_s) unless port_dir&.directory?

      makefile = port_dir.join("Makefile")
      return result(issues << :missing_makefile, :missing, makefile.to_s) unless makefile.file?

      source = Openbsd::MakefileParser.parse(makefile)
      return result(issues << :unreadable_makefile, :invalid, makefile.to_s) unless source

      mismatches = metadata_mismatches(source)
      issues.concat(mismatch_issue_keys(mismatches), empty_patch_issues(port_dir))
      result(issues.uniq, :available, makefile.to_s, mismatches)
    end

    private

    def result(issues, source_status, source_path, mismatches = [])
      Result.new(issues:, source_status:, source_path:, mismatches:)
    end

    def metadata_issues
      [
        (:missing_homepage if @port.homepage.blank?),
        (:weak_comment if @port.comment.to_s.strip.length < WEAK_COMMENT_LENGTH),
      ].compact
    end

    def port_directory(root)
      relative = @port.pkgpath.to_s.strip
      return nil if relative.blank?

      root_path = File.expand_path(root.to_s)
      candidate = File.expand_path(relative, root_path)
      return nil unless candidate.start_with?("#{root_path}/")
      return nil if candidate == root_path

      Pathname.new(candidate)
    end

    def metadata_mismatches(source)
      INDEXED_VALUE.each_with_object({}) do |(field, indexed_value), mismatches|
        indexed = normalized(indexed_value.call(@port))
        from_source = normalized(source[field])
        next unless indexed.present? && from_source.present? && indexed != from_source

        mismatches[field] = [ indexed, from_source ]
      end
    end

    def normalized(value) = value.to_s.strip

    def mismatch_issue_keys(mismatches)
      mismatches.keys.map { |field| :"source_#{field}_mismatch" }
    end

    def empty_patch_issues(port_dir)
      files = port_dir.join("files")
      return [] unless files.directory?

      empty = Dir.glob(files.join("patch-*").to_s).select { |path| File.file?(path) && File.zero?(path) }
      empty.empty? ? [] : [ :empty_patch ]
    end
  end
end
