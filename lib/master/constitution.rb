# frozen_string_literal: true

require "yaml"
require "digest"

module Master
  # Reads constitution.yml. The prompt is the file itself, verbatim, so the
  # runtime never holds a second copy of any rule.
  class Constitution
    PATH = File.join(ROOT, "constitution.yml")

    RUNTIME_NOTE = <<~NOTE
      You are running inside the MASTER runtime. Observe and change files only
      through the tools. The runtime records every tool call as a receipt and
      decides from those receipts whether a reported PASS is supported.
      End your final reply with one line: status: PASS, FAIL, INCONCLUSIVE or REFUSED.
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

    def system_prompt
      "#{text}\n---\n#{RUNTIME_NOTE}"
    end
  end
end
