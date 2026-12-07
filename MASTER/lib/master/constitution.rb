# frozen_string_literal: true

require "yaml"
require "digest"
require "fileutils"
require "date"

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
      PRODUCTION_RESOURCE_STEWARDSHIP MAIN_PUBLICATION_AUTHORITY DMESG_TRANSCRIPT BRINGHURST RAMS NIELSEN REACH
    ].freeze
    # Keep a complete entry projection in MASTER and short native bootstraps.
    ENTRY_CRITICAL = %w[PRESERVE_FIRST NO_TRUNCATION TRUTHFUL_STATUS PRODUCTION_RESOURCE_STEWARDSHIP MAIN_PUBLICATION_AUTHORITY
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
    def law_ids = law_locations.keys.map { |location| location.split(".").last }.uniq

    def principle_names = law_ids

    # Compare by location, not just ID: moving a law between authority
    # groups is itself a change, even when the statement is identical.
    def law_locations
      groups = { "absolute" => data.fetch("absolute", {}), "method" => data.fetch("method", {}) }
      data.fetch("principles", {}).each do |name, group|
        groups["principles.#{name}"] = group if group.is_a?(Hash)
      end
      groups.flat_map do |location, group|
        group.filter_map do |id, statement|
          ["#{location}.#{id}", statement] if id.is_a?(String) && LAW_ID.match?(id)
        end
      end.to_h
    end

    def changes_from(base)
      before = base.law_locations
      after = law_locations
      (before.keys | after.keys).sort.filter_map do |location|
        next if before.key?(location) && after.key?(location) && before[location] == after[location]

        state = !before.key?(location) ? "added" : !after.key?(location) ? "removed" : "changed"
        { location: location, state: state }
      end
    end

    def laws_path
      LAWS_CANDIDATES.find do |p|
        File.file?(p) && File.read(p, 4096, encoding: "UTF-8").include?("statements:")
      end
    end

    def laws_text
      path = laws_path
      return "" unless path

      raw = reference_source
      "#{LAWS_BANNER}\n#{raw}"
    end

    # Index the historical statements by their actual YAML node ranges.
    # The full source bytes remain authoritative; historical metadata is not
    # a claim of current enforcement. Never silently omit an entry.
    def reference_entries
      return @reference_entries if @reference_entries

      source = reference_source
      statements = YAML.safe_load(source, permitted_classes: [Date]).fetch("statements")
      node = Psych.parse(source).root.children.each_slice(2).find { |key, _| key.value == "statements" }&.last
      raise ArgumentError, "invalid law statements mapping" unless node.is_a?(Psych::Nodes::Mapping)

      lines = source.lines
      entries = node.children.each_slice(2).to_h do |key, value|
        finish = value.end_line + (value.end_column.positive? ? 1 : 0)
        [key.value, lines[key.start_line...finish].join.freeze]
      end
      unless entries.keys.sort == statements.keys.sort && entries.size * 2 == node.children.size
        raise ArgumentError, "duplicate or missing reference law"
      end

      @reference_entries = entries.freeze
    rescue Psych::Exception, KeyError => e
      raise ArgumentError, "invalid law corpus: #{e.message}"
    end

    def reference_source
      @reference_source ||= begin
        path = laws_path or raise ArgumentError, "law corpus missing"
        File.read(path, encoding: "UTF-8").freeze
      end
    end

    def all_law_ids = (law_ids | reference_entries.keys).sort

    # Shared IDs establish lineage, not semantic equivalence. A detector
    # measures a narrow property, not compliance with the entire law.
    def law_audit
      current = law_ids
      historical = reference_entries.keys
      detectors = Law.all.group_by(&:principle)
      all_law_ids.to_h do |id|
        origin = current.include?(id) ? (historical.include?(id) ? "both" : "current") : "historical"
        [id, { origin: origin, detectors: Array(detectors[id]).map(&:id).sort }]
      end
    end

    def evidence_guide
      return @evidence_guide if @evidence_guide

      rows = YAML.safe_load_file(File.join(ROOT, "data", "law_evidence.yml"))
      unless rows.is_a?(Hash) && (rows.keys - law_ids).empty? && (law_ids - rows.keys).empty?
        raise ArgumentError, "law evidence guide does not match current IDs"
      end

      rows.each do |id, row|
        types = row.is_a?(Hash) && row["types"]
        criterion = row.is_a?(Hash) && row["criterion"]
        unless types.is_a?(Array) && !types.empty? && (types - %w[mechanical semantic perceptual human]).empty? &&
               criterion.is_a?(String) && !criterion.strip.empty?
          raise ArgumentError, "invalid evidence guide for #{id}"
        end
      end
      @evidence_guide = rows
    rescue Psych::Exception => e
      raise ArgumentError, "invalid law evidence guide: #{e.message}"
    end

    def evidence_prompt
      evidence_guide.map do |id, row|
        "#{id} (#{row.fetch('types').join(', ')}): #{row.fetch('criterion')}"
      end.join("\n")
    end

    def related_laws(id)
      raise ArgumentError, "unknown law #{id}" unless all_law_ids.include?(id)

      archive = YAML.safe_load(reference_source, permitted_classes: [Date]).fetch("statements")
      parent = archive[id].is_a?(Hash) ? archive[id]["parent"] : nil
      children = archive.filter_map { |key, entry| key if entry.is_a?(Hash) && entry["parent"] == id }
      { parent: parent, children: children.sort }
    end

    def lookup_law(id)
      current = law_ids.include?(id) ? law_excerpt(id) : nil
      historical = reference_entries[id]
      raise ArgumentError, "unknown law #{id}" unless current || historical

      [current && "# Current constitution\n#{current}\n",
       historical && "# #{File.basename(laws_path)}: historical statement and metadata\n#{historical}"].compact.join("\n")
    end

    def search_laws(term)
      raise ArgumentError, "law search needs a nonempty term" if term.strip.empty?

      needle = term.downcase
      all_law_ids.select { |id| id.downcase.include?(needle) || lookup_law(id).downcase.include?(needle) }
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

    # Bind evidence to both governing sources, not just the historical archive.
    def snapshot_digest
      @snapshot_digest ||= Digest::SHA256.hexdigest(
        Digest::SHA256.hexdigest(text) + Digest::SHA256.hexdigest(reference_source)
      ).freeze
    end

    def law_retrieval_ids(receipts)
      receipts.filter_map do |receipt|
        next unless receipt.tool == "law" && receipt.ok && receipt.before == snapshot_digest
        next unless all_law_ids.include?(receipt.target)

        content = lookup_law(receipt.target)
        receipt.target if receipt.output == content && receipt.after == Digest::SHA256.hexdigest(content)
      end.uniq.sort
    end

    # Positive review hints only. Artifact names cannot establish exclusions.
    def review_seeds(detector_laws)
      known = law_ids
      detector_laws.sort.to_h do |path, ids|
        names = review_groups(path).flat_map { |group| data.fetch("principles").fetch(group).keys }
        [path, ((ids + names.select { |id| review_hint?(path, id) }) & known).sort]
      end
    end

    def review_groups(path)
      extension = File.extname(path).downcase
      basename = File.basename(path)
      groups = []
      groups += %w[code robustness] if %w[.rb .gemspec .erb .js .ts .sh .zsh .ksh].include?(extension) ||
                                      %w[Rakefile Gemfile].include?(basename)
      groups << "robustness" if path.start_with?("OPENBSD/")
      groups << "prose" if %w[.md .txt .rst .adoc].include?(extension)
      groups += %w[prose typography design usability accessibility] if %w[.html .erb .css .scss .svg .js .ts].include?(extension)
      groups.uniq
    end

    def review_hint?(path, id)
      case id
      when /\ARAILS_/
        path.start_with?("RAILS/", "app/", "db/migrate/") || path.end_with?("/routes.rb", ".erb")
      when /\ARUBY_/
        path.match?(/\.(?:rb|gemspec|erb)\z/i) || %w[Gemfile Rakefile].include?(File.basename(path))
      when "OPENBSD"
        path.start_with?("OPENBSD/")
      else
        true
      end
    end

    # Inventory only. An unrequested law is not necessarily inapplicable.
    def indexed_coverage(retrieved:, returned:, seeds: {})
      ids = law_retrieval_ids(retrieved)
      returned_ids = law_retrieval_ids(returned) & ids
      {
        snapshot_sha256: snapshot_digest,
        spine_ids: law_ids.sort,
        retrieved_ids: ids,
        returned_ids: returned_ids,
        review_seeds: seeds,
        seed_historical_not_returned_ids: (seeds.values.flatten.uniq & reference_entries.keys).sort - returned_ids,
        historical_not_returned_ids: reference_entries.keys.sort - returned_ids,
        applicability: "unproved",
        adherence: "unproved"
      }
    end

    # The complete source remains available through exact, receipt-backed lookups.
    def indexed_prompt
      @indexed_prompt ||= "#{system_prompt}\n---\n" \
        "Historical governing corpus SHA-256: #{Digest::SHA256.hexdigest(reference_source)}. " \
        "Full statements are not embedded in this experimental projection. Use law with exact IDs " \
        "to consult complete applicable statements before deciding or changing source. " \
        "Report evidence gaps; retrieval is not proof of compliance.\n" \
        "Law IDs: #{all_law_ids.join(', ')}".freeze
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
