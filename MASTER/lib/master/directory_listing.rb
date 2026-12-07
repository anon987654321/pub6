# frozen_string_literal: true

module Master
  # Bounded directory presentation; never used as completeness evidence.
  module DirectoryListing
    MAX_LIST_ENTRIES = 200
    DEFAULT_LIST_DEPTH = 4
    MAX_LIST_DEPTH = 8

    def tool_list(args)
      base = resolve(args.fetch("path", "."))
      receipt("list", base)
      pattern = args["pattern"]
      if pattern && !pattern.strip.empty? && pattern != "**/*"
        return list_flat(base, pattern)
      end

      depth = args.fetch("depth", DEFAULT_LIST_DEPTH.to_s).to_i
      depth = DEFAULT_LIST_DEPTH if depth < 1
      depth = MAX_LIST_DEPTH if depth > MAX_LIST_DEPTH
      list_tree(base, depth)
    end

    private

    def list_flat(base, pattern)
      files = Dir.glob(File.join(base, pattern)).reject { |f| f.include?("/.git/") || !within_root?(File.expand_path(f)) }
      shown = files.sort.first(MAX_LIST_ENTRIES).map { |f| relative(f) }
      extra = files.size - shown.size
      (shown + (extra.positive? ? ["… #{extra} more"] : [])).join("\n")
    end

    def list_tree(base, max_depth)
      label = relative(base)
      label = "." if label.empty?
      lines = ["#{label}/"]
      count = { n: 0 }
      walk_tree(base, "", max_depth, 1, lines, count)
      lines << "… truncated at #{MAX_LIST_ENTRIES} entries" if count[:n] >= MAX_LIST_ENTRIES
      lines.join("\n")
    end

    def walk_tree(dir, prefix, max_depth, depth, lines, count)
      return if count[:n] >= MAX_LIST_ENTRIES
      return if depth > max_depth

      entries = Dir.children(dir).reject { |name| name.start_with?(".") && name != ".gitignore" }
      entries = entries.sort_by { |name| [File.directory?(File.join(dir, name)) ? 0 : 1, name.downcase] }

      entries.each_with_index do |name, i|
        break if count[:n] >= MAX_LIST_ENTRIES

        path = File.join(dir, name)
        last = i == entries.size - 1
        branch = last ? "└── " : "├── "
        cont = last ? "    " : "│   "
        if File.directory?(path) && !within_root?(path)
          lines << "#{prefix}#{branch}#{name}/ (outside root)"
          count[:n] += 1
        elsif File.directory?(path)
          lines << "#{prefix}#{branch}#{name}/"
          count[:n] += 1
          walk_tree(path, "#{prefix}#{cont}", max_depth, depth + 1, lines, count)
        else
          lines << "#{prefix}#{branch}#{name}"
          count[:n] += 1
        end
      end
    end
  end
end
