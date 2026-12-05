# frozen_string_literal: true

require "yaml"
require "digest"

module Master
  # constitution.yml is the spine; laws.yml or REFERENCE.yml holds full statements.
  class Constitution
    PATH = File.join(ROOT, "constitution.yml")
    LAWS_CANDIDATES = [
      File.join(ROOT, "laws.yml"),
      File.join(ROOT, "REFERENCE.yml")
    ].freeze
    LAW_ID = /\A[A-Z][A-Z0-9_]*\z/

    RUNTIME_NOTE = <<~NOTE
      You are running inside the MASTER runtime. Observe and change files only
      through the tools. The runtime records every tool call as a receipt and
      decides from those receipts whether a reported PASS is supported.
      End your final reply with one line: status: PASS, FAIL, INCONCLUSIVE or REFUSED.
    NOTE

    LAWS_BANNER = <<~NOTE
      # LAW CORPUS (governing)
      # Full statements from the pub5 law catalogue. Absolute rules in the constitution
      # win on conflict. Detector/ceiling fields are pub5 context, not required machinery.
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

    # All public law ids: absolutes, method, and principle index (UPPER_SNAKE).
    def law_ids
      ids = []
      data.fetch("absolute", {}).each_key { |k| ids << k if k.is_a?(String) && LAW_ID.match?(k) }
      data.fetch("method", {}).each_key { |k| ids << k if k.is_a?(String) && LAW_ID.match?(k) }
      data.fetch("principles", {}).each_value do |group|
        next unless group.is_a?(Hash)

        group.each_key { |k| ids << k if k.is_a?(String) && LAW_ID.match?(k) }
      end
      ids.uniq
    end

    def principle_names = law_ids

    def laws_path
      LAWS_CANDIDATES.find do |p|
        File.file?(p) && File.read(p, 4096, encoding: "UTF-8").include?("statements:")
      end
    end

    def laws_text
      path = laws_path
      return "" unless path

      raw = File.read(path, encoding: "UTF-8")
      raw.sub(/\A(?:#.*\n)+/) { LAWS_BANNER }
    end

    def system_prompt(full: false)
      body = if full
               laws = laws_text
               laws.empty? ? text : "#{text}\n---\n#{laws}"
             else
               text
             end
      "#{body}\n---\n#{RUNTIME_NOTE}"
    end
  end
end
