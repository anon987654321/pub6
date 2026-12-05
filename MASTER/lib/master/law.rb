# frozen_string_literal: true

module Master
  # A detector for a principle that models reliably miss. Each one names its
  # principle in constitution.yml and proves itself on two fixture files,
  # test/fixtures/laws/<id>/bad.* and good.*.
  class Law
    Finding = Struct.new(:law, :principle, :path, :line, :message) do
      def to_s = "#{path}:#{line}: #{law} (#{principle}) #{message}"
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

      !@shebang.nil? && text.lines.first.to_s.start_with?("#!") && @shebang.match?(text.lines.first)
    end

    def check(path, text)
      return [] unless applies?(path, text)

      Array(@detect.call(text, path)).map { |line, message| Finding.new(id, principle, path, line, message) }
    end

    # [bad_path, good_path], both of which must exist.
    def fixtures
      %w[bad good].map do |kind|
        Dir.glob(File.join(FIXTURES, id, "#{kind}{,.*}")).first
      end
    end

    # Each line matching the pattern, as [line_number, message].
    def self.matching(text, pattern, message)
      text.each_line.with_index(1).filter_map { |line, n| [n, message] if line.valid_encoding? && pattern.match?(line) }
    end
  end
end

Dir[File.join(__dir__, "laws", "*.rb")].sort.each { |file| require file }
