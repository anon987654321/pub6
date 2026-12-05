# frozen_string_literal: true

require "yaml"
require "digest"

module Master
  # constitution.yml is the spine; laws.yml or REFERENCE.yml holds full statements.
  # system_prompt concatenates both so the model receives dense governing text.
  class Constitution
    PATH = File.join(ROOT, "constitution.yml")
    LAWS_CANDIDATES = [
      File.join(ROOT, "laws.yml"),
      File.join(ROOT, "REFERENCE.yml")
    ].freeze

    RUNTIME_NOTE = <<~NOTE
      You are running inside the MASTER runtime. Observe and change files only
      through the tools. The runtime records every tool call as a receipt and
      decides from those receipts whether a reported PASS is supported.
      End your final reply with one line: status: PASS, FAIL, INCONCLUSIVE or REFUSED.
    NOTE

    LAWS_BANNER = <<~NOTE
      # LAW CORPUS (governing)
      # Full statements from the pub5 law catalogue. They govern craft and review
      # together with constitution.yml. Absolute rules in the constitution win on
      # conflict. Detector, ceiling and coverage fields in this file describe pub5
      # machinery; they are context, not a requirement to run that machinery.
    NOTE

    attr_reader :text, :data

    def self.load(path = PATH)
      new(File.read(path, encoding: "UTF-8"))
    end

    def initialize(text)
      @text = text
      @data = YAML.safe_load(text)
    end

    def version = data.fetch("version")
    def digest = Digest::SHA256.hexdigest(text)[0, 12]

    def principle_names
      data.fetch("principles").flat_map { |_group, entries| entries.keys.grep(/\A[A-Z][A-Z0-9_]*\z/) }
    end

    def laws_path
      LAWS_CANDIDATES.find { |p| File.file?(p) }
    end

    def laws_text
      path = laws_path
      return "" unless path

      raw = File.read(path, encoding: "UTF-8")
      raw.sub(/\A(?:#.*\n)+/) { LAWS_BANNER }
    end

    def system_prompt
      laws = laws_text
      if laws.empty?
        "#{text}\n---\n#{RUNTIME_NOTE}"
      else
        "#{text}\n---\n#{laws}\n---\n#{RUNTIME_NOTE}"
      end
    end
  end
end
