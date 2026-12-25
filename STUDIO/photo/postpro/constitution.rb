# frozen_string_literal: true

# Read the current constitutional spine, not deleted pub5 implementation files.
require "yaml"
require "fileutils"
require "digest"
require "json"
require_relative "../../repligen/output_paths"

module Postpro
  module Constitution
    # Renders of a photograph sit beside it (output_dir_for). This dated directory
    # is only for output with no source photograph, such as an exported LUT.
    OUTPUT_DIR = Studio::OutputPaths.render_directory.freeze
    LAW_PATH = File.expand_path("../../../MASTER/constitution.yml", __dir__).freeze
    REQUIRED_LAWS = %w[
      PRESERVE_FIRST DRY OPERATOR_RENDERED AVEDON PHOTOGRAPHIC_RESTRAINT
      EDITORIAL_SELECTION
    ].freeze

    DEFAULT_VARIATION_RANGE = (5..10).freeze

    module_function

    def verify_law_catalog!
      data = YAML.safe_load_file(LAW_PATH)
      ids = data.fetch("absolute").keys + data.fetch("method").keys
      data.fetch("principles").each_value do |group|
        ids.concat(group.keys) if group.is_a?(Hash)
      end
      missing = REQUIRED_LAWS - ids
      return true if missing.empty?

      raise ArgumentError, "MASTER constitution missing required law(s): #{missing.join(", ")}"
    end

    def verify_chain!(chain:, stage_rank:)
      verify_law_catalog!
      effects = chain.map(&:first).map(&:to_s)
      # An unchanged control or a single justified effect may be the best print.
      ranks = effects.filter_map { |effect| stage_rank[effect] }
      unless ranks.length == effects.length
        raise ArgumentError, "constitutional grade contains an effect with no physical stage"
      end

      # A repeat is a second pass placed later on purpose, so order is judged on
      # each effect's first appearance.
      first_passes = effects.uniq.map { |effect| stage_rank[effect] }
      ordered = first_passes.each_cons(2).all? { |left, right| left <= right }
      raise ArgumentError, "constitutional grade breaks physical transformation order" unless ordered

      true
    end

    def verify_batch!(variation_count:, explicit_count:)
      verify_law_catalog!
      return true if explicit_count || DEFAULT_VARIATION_RANGE.cover?(variation_count)

      raise ArgumentError, "constitutional batch must generate five to ten variations per source by default"
    end

    # A random take gets an identity that survives a byte-identical rerender.
    # It binds the source content, run seed, take position, look/lane, recipe and
    # renderer digest; a changed input or grade cannot masquerade as the same take.
    def take_identity(input_sha256:, seed:, take:, chain:, grade_version:)
      return nil unless take

      input_digest = input_sha256.to_s
      unless input_digest.match?(/\A[a-f0-9]{64}\z/)
        raise ArgumentError, "take identity needs a lowercase SHA-256 input digest"
      end

      number = Integer(take.number)
      raise ArgumentError, "take identity number must be positive" unless number.positive?
      raise ArgumentError, "take identity chain must be a non-empty Array" unless chain.is_a?(Array) && !chain.empty?

      version = grade_version.to_s
      raise ArgumentError, "take identity grade version is required" if version.empty?

      payload = {
        schema: "postpro.take.v1",
        input_sha256: input_digest,
        seed: Integer(seed || 0),
        number:,
        look: take.look&.to_s,
        lane: take.lane.to_s,
        grade_version: version,
        chain: canonical_take_value(chain),
      }
      Digest::SHA256.hexdigest(JSON.generate(payload))
    end

    def canonical_take_value(value)
      case value
      when Hash
        pairs = value.map { |key, item| [key.to_s, canonical_take_value(item)] }.sort_by(&:first)
        raise ArgumentError, "take recipe has duplicate normalized keys" unless pairs.map(&:first).uniq.length == pairs.length

        pairs.to_h
      when Array
        value.map { |item| canonical_take_value(item) }
      when Symbol
        value.to_s
      when Float
        raise ArgumentError, "take recipe contains a non-finite number" unless value.finite?

        value
      when String, Integer, TrueClass, FalseClass, NilClass
        value
      else
        raise ArgumentError, "take recipe contains unsupported value: #{value.class}"
      end
    end

    # A render sits beside its source, always: no environment variable and no
    # location redirects it. Inside the checkout the root .gitignore keeps
    # postpro_* renders out of git, so the tree stays clean without moving them.
    def output_dir_for(source)
      File.dirname(File.expand_path(source))
    end

    # Refuse an occupied destination rather than silently replacing a take or
    # its provenance sidecar. Batch outputs can call available_output_path first
    # when a timestamped sibling is the intended collision policy.
    def verify_unused_output!(output_path)
      output = File.expand_path(output_path)
      existing = existing_output(output)
      if existing
        raise ArgumentError, "constitutional output already exists: #{File.basename(existing)}"
      end

      true
    end

    # Creates the output folder and says once per folder where renders will land.
    def announce_output_dir!(directory = OUTPUT_DIR)
      @announced_output_dirs ||= []
      return if @announced_output_dirs.include?(directory)

      FileUtils.mkdir_p(directory)
      warn "postpro: renders go to #{directory}"
      @announced_output_dirs << directory
    end

    # Generated names are stable until they collide; a name still on disk keeps its
    # file and the new output takes a timestamped sibling.
    def available_output_path(output_path)
      output = File.expand_path(output_path)
      return output unless existing_output(output)

      extension = File.extname(output)
      basename = File.basename(output, extension)
      directory = File.dirname(output)
      stamp = Time.now.utc.strftime("%Y%m%dT%H%M%S%6NZ")
      index = 0
      loop do
        suffix = index.zero? ? stamp : "#{stamp}-#{index}"
        candidate = File.join(directory, "#{basename}_#{suffix}#{extension}")
        return candidate unless existing_output(candidate)

        index += 1
      end
    end

    def existing_output(path)
      [path, "#{path}.json"].find do |candidate|
        File.exist?(candidate) || File.symlink?(candidate)
      end
    end

    def verify_distinct_source!(input_path:, output_path:)
      verify_law_catalog!
      input = File.expand_path(input_path)
      output = File.expand_path(output_path)
      same_file = input == output
      if !same_file && File.exist?(input) && File.exist?(output)
        source_stat = File.stat(input)
        output_stat = File.stat(output)
        same_file = source_stat.dev == output_stat.dev && source_stat.ino == output_stat.ino
      end
      raise ArgumentError, "constitutional output would overwrite the source" if same_file

      true
    end

    def verify_output!(input_path:, output_path:)
      input = File.expand_path(input_path)
      output = File.expand_path(output_path)
      verify_distinct_source!(input_path: input, output_path: output)
      unless File.dirname(output) == output_dir_for(input)
        raise ArgumentError, "constitutional output must sit beside its source"
      end

      unless File.basename(output).start_with?("postpro_")
        raise ArgumentError, "constitutional output must use postpro_ prefix"
      end
      verify_unused_output!(output)

      announce_output_dir!(File.dirname(output))
      true
    end
  end
end
