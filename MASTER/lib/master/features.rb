# frozen_string_literal: true

require "yaml"

module Master
  # Goals and features from data/features.yml. /fix orders its chunks by feature
  # priority and hands the council each touched feature's goal and acceptance
  # check, so a critique judges whether the feature still works, not whether five
  # files look tidy. A path belongs to the first feature whose glob matches it.
  # This module reads and never edits.
  module Features
    MASTER_ROOT = File.expand_path("../..", __dir__).freeze
    DATA_PATH = File.join(MASTER_ROOT, "data/features.yml").freeze
    UNMAPPED_RANK = 99
    BRIEF_FEATURES = 6
    FIELD_LIMIT = 600

    Error = Class.new(StandardError)
    Feature = Struct.new(:id, :priority, :goal, :acceptance, :paths, keyword_init: true)

    module_function

    def load(path = DATA_PATH)
      data = YAML.safe_load_file(File.expand_path(path))
      validate!(data)
    end

    def validate!(data)
      raise Error, "features: expected a mapping" unless data.is_a?(Hash)
      raise Error, "features: unknown schema #{data["schema"].inspect}" unless data["schema"] == 1

      rows = data["features"]
      raise Error, "features: expected a nonempty list" unless rows.is_a?(Array) && rows.any?

      features = rows.map { |row| build(row) }
      duplicate = features.map(&:id).tally.find { |_, count| count > 1 }
      raise Error, "features: duplicate id #{duplicate.first}" if duplicate

      features
    end

    def build(row)
      raise Error, "features: each feature is a mapping" unless row.is_a?(Hash)

      id = row["id"].to_s
      raise Error, "features: id #{id.inspect} must be snake_case" unless id.match?(/\A[a-z][a-z0-9_]*\z/)

      priority = row["priority"]
      unless priority.is_a?(Integer) && priority.between?(0, UNMAPPED_RANK - 1)
        raise Error, "features #{id}: priority must be an integer from 0 to #{UNMAPPED_RANK - 1}"
      end

      %w[goal acceptance].each do |key|
        raise Error, "features #{id}: #{key} is required" unless row[key].is_a?(String) && !row[key].strip.empty?
        next unless row[key].strip.size > FIELD_LIMIT

        raise Error, "features #{id}: #{key} runs past #{FIELD_LIMIT} characters; shorten it, the council reads it whole"
      end
      paths = row["paths"]
      raise Error, "features #{id}: paths must be a nonempty list of globs" unless paths.is_a?(Array) && paths.any? && paths.all?(String)

      Feature.new(id: id, priority: priority, goal: row["goal"].strip, acceptance: row["acceptance"].strip, paths: paths.freeze)
    end

    def owner(path, features = load)
      features.find { |feature| feature.paths.any? { |glob| match?(glob, path) } }
    end

    def match?(glob, path)
      File.fnmatch?(glob, path, File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH)
    end

    # The best (lowest) priority among a chunk's paths; unclaimed paths rank last.
    def rank(paths, features = load)
      Array(paths).filter_map { |path| owner(path, features)&.priority }.min || UNMAPPED_RANK
    end

    # Features a set of paths touches, in priority order.
    def touched(paths, features = load)
      Array(paths).filter_map { |path| owner(path, features) }.uniq.sort_by { |feature| [feature.priority, feature.id] }
    end

    # How many of the paths each feature owns, in priority order.
    def tally(paths, features = load)
      touched(paths, features).to_h do |feature|
        [feature.id, Array(paths).count { |path| owner(path, features)&.id == feature.id }]
      end
    end

    # What the council reads beside the diff. Empty when no feature is touched.
    def brief(paths, features = load)
      hit = touched(paths, features)
      return "" if hit.empty?

      lines = hit.first(BRIEF_FEATURES).map do |feature|
        "- #{feature.id} (#{tally(paths, features).fetch(feature.id)} changed): goal: #{feature.goal} acceptance: #{feature.acceptance}"
      end
      more = hit.size > BRIEF_FEATURES ? "\n- #{hit.size - BRIEF_FEATURES} further features touched; see data/features.yml" : ""
      "Feature goals this diff touches. Judge each feature against its goal and acceptance check, not against file tidiness, " \
        "and say in your reason whether each goal still holds:\n#{lines.join("\n")}#{more}"
    end
  end
end
