# frozen_string_literal: true

require "pathname"

module Ports
  class TreeLocator
    SKIP_ROOTS = %w[CVS distfiles packages templates .git].freeze

    def self.resolve(platform:, override: nil)
      candidate = override.presence || platform.tree_path.presence || ENV["BSDPORTS_TREE_PATH"]
      return nil if candidate.blank?

      path = Pathname.new(candidate)
      path.directory? ? path : nil
    end

    # Yields the port's path in the tree and its Makefile.
    def self.each_port(tree_root, &block)
      return enum_for(:each_port, tree_root) unless block

      root = Pathname.new(tree_root)
      root.children.select(&:directory?).sort.each do |category_path|
        next if SKIP_ROOTS.include?(category_path.basename.to_s)

        category_path.children.select(&:directory?).sort.each { |path| visit(root, path, &block) }
      end
    end

    # lang/python holds no port of its own: its Makefile lists the directories
    # that do (lang/python/3), and read as a port it was one without a version.
    def self.visit(root, path, &block)
      makefile = path.join("Makefile")
      return unless makefile.file?
      return yield(path.relative_path_from(root).to_s, makefile) unless makefile.read.scrub.match?(/^\s*SUBDIR\s*\+?=/)

      path.children.select(&:directory?).sort.each { |child| visit(root, child, &block) }
    end
    private_class_method :visit
  end
end
