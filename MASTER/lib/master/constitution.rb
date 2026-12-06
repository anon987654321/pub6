# frozen_string_literal: true

require "yaml"
require "digest"
require "fileutils"

module Master
  # constitution.yml is the spine; laws.yml or REFERENCE.yml holds full statements.
  class Constitution
    PATH = File.join(ROOT, "constitution.yml")
    LAWS_CANDIDATES = [
      File.join(ROOT, "laws.yml"),
      File.join(ROOT, "REFERENCE.yml")
    ].freeze
    LAW_ID = /\A[A-Z][A-Z0-9_]*\z/

    ENTRY_PATHS = %w[
      AGENTS.md MASTER/AGENTS.md CLAUDE.md QWEN.md GEMINI.md GLM.md
      .cursorlaws .cursor/rules/master.mdc .github/copilot-instructions.md
    ].freeze
    ENTRY_LAWS = %w[
      CONSTITUTIONAL_PROPAGATION CONSTITUTIONAL_INTEGRITY ZERO_PROMPT_ADOPTION
      TRANSITIVE_ADHERENCE CONSTITUTIONAL_CONTINUITY CONSTITUTIONAL_PROOF
      CONSTITUTIONAL_ECONOMY SANDBOX_BOOTSTRAP LIBRESSL_FIRST VIPS_FIRST
      RUBY_FIRST STRICT_SHELL STRUNK_WHITE PROSE_COMPOSITION ENGLISH_FIRST ONE_OWNER
      SEAMLESS_INTEGRATION KISS DRY YAGNI SPARE_COMMENTS PRESERVE_FIRST NO_TRUNCATION TRUTHFUL_STATUS
      MAIN_PUBLICATION_AUTHORITY DMESG_TRANSCRIPT BRINGHURST RAMS NIELSEN REACH
    ].freeze
    # Keep a complete entry projection in MASTER and short native bootstraps.
    ENTRY_CRITICAL = %w[PRESERVE_FIRST NO_TRUNCATION TRUTHFUL_STATUS MAIN_PUBLICATION_AUTHORITY
                         TRANSITIVE_ADHERENCE CONSTITUTIONAL_CONTINUITY DMESG_TRANSCRIPT].freeze
    ENTRY_BEGIN = "<!-- MASTER generated: begin -->"
    ENTRY_END = "<!-- MASTER generated: end -->"
    CURSOR_HEADER = "---\ndescription: MASTER constitutional guidance\nalwaysApply: true\n---\n\n"
    ENTRY_HEADER = <<~MARKDOWN
      # MASTER constitutional entry

      Before any work, read `MASTER/constitution.yml` and the applicable full laws in
      `MASTER/REFERENCE.yml` (or `MASTER/laws.yml` when present), relative to the
      repository root. Apply them automatically to this session and its delegates.
      The excerpt below is generated from the constitution; the complete source wins.
      Follow relevant tree-local contracts. Keep repository content local unless
      explicitly authorized. Never run heavy repair or validation on vm23.
    MARKDOWN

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
      @text = text.dup.freeze
      @data = YAML.safe_load(@text)
      @lines = @text.lines.freeze
      @excerpts = {}
      @prompts = {}
    end

    def version = data.fetch("version")
    def digest = @digest ||= Digest::SHA256.hexdigest(text)[0, 12].freeze
    def source_blob = @source_blob ||= Digest::SHA1.hexdigest("blob #{text.bytesize}\0#{text}").freeze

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
      "#{LAWS_BANNER}\n#{raw}"
    end

    def agent_contract(path, existing: "")
      header = path == ".cursor/rules/master.mdc" ? CURSOR_HEADER : ""
      # Only the root card carries repository-specific recovery notes.
      suffix = if path == "AGENTS.md"
                 existing.include?(ENTRY_END) ? existing.split(ENTRY_END, 2).last.delete_prefix("\n") : "\n#{existing}"
               else
                 ""
               end
      ids = path == "MASTER/AGENTS.md" ? ENTRY_LAWS : ENTRY_CRITICAL
      excerpts = ids.map { |id| law_excerpt(id) }.join("\n\n")
      index = "Read MASTER/CORE.md from the repository root. Entry laws: #{ENTRY_LAWS.join(', ')}."
      "#{header}#{ENTRY_BEGIN}\n#{ENTRY_HEADER}\nSource: constitution v#{version}; Git blob #{source_blob}.\n\n#{index}\n\n```yaml\n#{excerpts}\n```\n\n" \
        "Regenerate: `ruby MASTER/bin/master agent-contracts --write`.\n" \
        "Verify: `ruby MASTER/bin/master agent-contracts --check`.\n#{ENTRY_END}\n#{suffix}"
    end

    def contract_errors(read:)
      ENTRY_PATHS.reject do |path|
        content = read.call(path)
        content && content == agent_contract(path, existing: content)
      end
    end

    def write_contracts(root)
      ENTRY_PATHS.each do |path|
        file = File.join(root, path)
        existing = File.file?(file) ? File.read(file, encoding: "UTF-8") : ""
        expected = agent_contract(path, existing: existing)
        next if existing == expected

        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, expected)
      end
    end

    def integration_review
      law_excerpt("SEAMLESS_INTEGRATION")
    end

    def law_excerpt(id)
      return @excerpts.fetch(id) if @excerpts.key?(id)

      lines = @lines
      start = lines.index { |line| line.match?(/\A +#{Regexp.escape(id)}:/) }
      raise KeyError, "missing entry law #{id}" unless start

      indent = lines[start][/ +/].size
      continuation = lines.drop(start + 1).take_while do |line|
        line.strip.empty? || line[/\A */].size > indent
      end
      @excerpts[id] = ([lines[start]] + continuation).join.rstrip.lines.map { |line| line.delete_prefix(" " * indent) }.join.freeze
    end

    # A narrow mechanical rule for new MASTER automation, not a language
    # migration or a claim to inspect arbitrary shell programs.
    def self.automation_violation(path, content)
      return unless path.start_with?("MASTER/")

      return "RUBY_FIRST: use Ruby for new automation" if path.match?(/\.(?:py|pyw)\z/i) ||
        content.lines.first.to_s.match?(/\A#!.*\bpython[0-9.]*\b/)
      return "STRICT_SHELL: use zsh for new shell automation" if path.end_with?(".bash") ||
        content.lines.first.to_s.match?(/\A#!.*\bbash\b/)
    end

    # A fresh Constitution instance is loaded at each agent turn. Within
    # that snapshot the complete governing prompt is byte-identical.
    def system_prompt(full: false)
      return @prompts.fetch(full) if @prompts.key?(full)

      body = if full
               laws = laws_text
               laws.empty? ? text : "#{text}\n---\n#{laws}"
             else
               text
             end
      @prompts[full] = "#{body}\n---\nConstitution revision: #{version} sha #{digest}. Apply it to every turn and delegate.\n#{RUNTIME_NOTE}".freeze
    end
  end
end
