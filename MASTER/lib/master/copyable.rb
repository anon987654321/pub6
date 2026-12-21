# frozen_string_literal: true

module Master
  # UX055: a diagnostic that names a path prints it so a paste into a shell
  # or editor survives — forward slashes, `path:line` for a known location,
  # quoted only when the path itself needs quoting.
  module Copyable
    UNSAFE = %r{[^A-Za-z0-9_@%+=:,./-]}.freeze

    module_function

    def path(path, line: nil)
      shown = path.to_s.tr("\\", "/")
      shown = shown.gsub("'", "'\\\\''").then { |escaped| "'#{escaped}'" } if UNSAFE.match?(shown)
      line ? "#{shown}:#{line}" : shown
    end

    # Paths inside the checkout print root-relative, as every other command
    # names them; anything outside keeps the path it was given with.
    def relative(root, path)
      top = File.realpath(root.to_s)
      expanded = File.expand_path(path.to_s)
      expanded.start_with?("#{top}/") ? expanded.delete_prefix("#{top}/") : path.to_s
    rescue SystemCallError
      path.to_s
    end
  end
end
