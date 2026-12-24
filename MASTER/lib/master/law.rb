# frozen_string_literal: true

require "digest"
require_relative "copyable"

module Master
  class Law
    Finding = Struct.new(:law, :principle, :path, :line, :message) do
      # Severity mirrors Convergence::HIGH / HIGH_LAW / LOW_LAW so a finding
      # carries its weight without reparsing to_s. 3 = safety, 2 = default, 1 = craft.
      def severity
        return 3 if Convergence::HIGH.include?(principle.to_s)
        return 3 if Convergence::HIGH_LAW.match?("#{law} #{message}")
        return 1 if Convergence::LOW_LAW.match?("#{law} #{message}")

        2
      end

      # Stable id for receipt linkage: detector + path + line + message.
      # A later check proves closure when this fingerprint is absent from the
      # new scan. Line is included so two findings on the same path differ.
      def fingerprint
        Digest::SHA256.hexdigest([law, path, line, message].join("|"))[0, 16]
      end

      def to_h
        { law: law, principle: principle, path: path, line: line, message: message,
          severity: severity, fingerprint: fingerprint }
      end

      def to_s = "#{Copyable.path(path, line:)}: #{law} (#{principle}) #{message}"
    end

    FIXTURES = File.join(ROOT, "test", "fixtures", "laws")
    REGISTRY = {}

    attr_reader :id, :principle

    def self.define(id, principle:, files:, shebang: nil, &detect)
      REGISTRY[id] = new(id, principle, files, shebang, detect)
    end

    def self.all = REGISTRY.values

    def initialize(id, principle, files, shebang, detect)
      @id = id
      @principle = principle
      @files = Array(files)
      @shebang = shebang
      @detect = detect
    end

    def applies?(path, text)
      name = File.basename(path)
      return true if @files.any? { |glob| File.fnmatch?(glob, name, File::FNM_EXTGLOB) }

      !@shebang.nil? && text.start_with?("#!") && @shebang.match?(text.each_line.first)
    end

    def check(path, text)
      return [] unless applies?(path, text)

      Array(@detect.call(text, path)).map { |line, message| Finding.new(id, principle, path, line, message) }
    end

    def fixtures
      %w[bad good].map do |kind|
        Dir.glob(File.join(FIXTURES, id, "#{kind}{,.*}")).first
      end
    end

    def self.matching(text, pattern, message)
      text.each_line.with_index(1).filter_map { |line, n| [n, message] if line.valid_encoding? && pattern.match?(line) }
    end
  end
end

require_relative "detectors"
