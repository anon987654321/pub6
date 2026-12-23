# frozen_string_literal: true

require "yaml"
require "digest"
require "fileutils"
require "date"

module Master
  # One governing source, with derived compact and full reading views.
  class Constitution
    PATH = File.join(ROOT, "constitution.yml")
    LAW_ID = /\A[A-Z][A-Z0-9_]*\z/
    SPOKEN_NAMES = {
      "KISS" => "Keep it simple",
      "DRY" => "Do not repeat yourself",
      "YAGNI" => "You aren't going to need it",
      "POLA" => "Principle of least astonishment",
      "SOLID" => "Solid",
      "CQS" => "Command query separation",
      "STRUNK_WHITE" => "Strunk and White",
      "OPENBSD" => "Open B S D",
      "WCAG" => "Web Content Accessibility Guidelines",
      "CSS" => "C S S"
    }.freeze

    FOREIGN_ID_NAMESPACES = %w[UPPER_SNAKE OPENSSL_LIBRARY_VERSION].freeze

    ENTRY_PATHS = %w[
      MASTER/AGENTS.md MASTER/CLAUDE.md MASTER/QWEN.md MASTER/GLM.md
      .github/copilot-instructions.md
    ].freeze
    ENTRY_LAWS = %w[
      PRESERVE_FIRST PRODUCTION_RESOURCE_STEWARDSHIP MAIN_PUBLICATION_AUTHORITY
      CONSTITUTIONAL_PROPAGATION CONSTITUTIONAL_INTEGRITY ANTI_SIMULATION TRUTHFUL_STATUS
      NO_TRUNCATION REFUSE_RATHER_THAN_INVENT FOREIGN_WORK SHARED_MAIN ZERO_PROMPT_ADOPTION TRANSITIVE_ADHERENCE
      CONSTITUTIONAL_CONTINUITY CONSTITUTIONAL_PROOF MEASURED_REFINEMENT ONE_OWNER MINIMUM_EXPRESSION STRUCTURAL_ELEGANCE
      SEAMLESS_INTEGRATION KISS DRY YAGNI SANDBOX_BOOTSTRAP LIBRESSL_FIRST VIPS_FIRST
      RUBY_FIRST STRICT_SHELL STRUNK_WHITE PROSE_COMPOSITION ENGLISH_FIRST SPARE_COMMENTS
      DMESG_TRANSCRIPT BRINGHURST RAMS NIELSEN REACH
    ].freeze
    # Keep a complete entry projection in MASTER and short native bootstraps.
    ENTRY_CRITICAL = %w[
      PRESERVE_FIRST PRODUCTION_RESOURCE_STEWARDSHIP MAIN_PUBLICATION_AUTHORITY
      TRUTHFUL_STATUS NO_TRUNCATION FOREIGN_WORK SHARED_MAIN TRANSITIVE_ADHERENCE
      CONSTITUTIONAL_CONTINUITY MEASURED_REFINEMENT MINIMUM_EXPRESSION STRUCTURAL_ELEGANCE DMESG_TRANSCRIPT
    ].freeze
    ENTRY_BEGIN = "<!-- MASTER generated: begin -->"
    ENTRY_END = "<!-- MASTER generated: end -->"
    CURSOR_HEADER = "---\ndescription: MASTER constitutional guidance\nalwaysApply: true\n---\n\n"
    ENTRY_HEADER = <<~MARKDOWN
      # MASTER constitutional entry

      Before any work, read `MASTER/constitution.yml`, including applicable
      elaborations. Apply it automatically to this session and its delegates.
      The excerpt below is generated from the constitution; the complete source wins.
      Follow relevant tree-local contracts. Keep repository content local unless
      explicitly authorized. Never run heavy repair or validation on vm23.
      In a hosted agent sandbox, reuse the existing host model through the
      attended relay in MASTER/OPERATOR.md when explicitly authorized.
      Do not install an inference engine or obtain another API key for it.
    MARKDOWN

    RUNTIME_NOTE = <<~NOTE
      You are running inside the MASTER runtime. Observe and change files only
      through the tools. The runtime records every tool call as a receipt and
      decides from those receipts whether a reported PASS is supported.
      End your final reply with one line: status: PASS, FAIL, INCONCLUSIVE or REFUSED.
    NOTE

    attr_reader :text, :data

    @@last = nil
    @@reload_history = []

    def self.last = @@last

    def self.reload_history = @@reload_history

    def self.load(path = PATH)
      snapshot = new(File.read(path, encoding: "UTF-8"))
      @@last = snapshot
      snapshot.tap do
        raise ArgumentError, "missing constitutional elaborations" unless snapshot.data["elaborations"].is_a?(Hash)
        snapshot.validate_references!
      end
    end

    # Reload the constitution from a path and record why, where and what
    # changed since the previous load. Records before loading so the diagnosis
    # precedes any altered reload semantics.
    def self.reload(path, reason:)
      raise ArgumentError, "reload reason is required" if reason.to_s.strip.empty?
      resolved = File.realpath(path)
      previous = @@last
      before_paths = previous ? previous.law_locations.keys.sort : []
      snapshot = load(resolved)
      changed = previous ? previous.changes_from(snapshot) : []
      event = {
        at: Time.now.utc.iso8601,
        reason: reason.to_s.strip,
        root: resolved,
        changed_paths: changed
      }
      @@reload_history << event
      snapshot
    end

    def initialize(text)
      @text = text.dup.freeze
      @data = YAML.safe_load(@text)
      @document = Psych.parse(@text)
      validate_mapping_keys(@document)
      @law_locations = build_law_locations.freeze
      groups = @law_locations.keys.group_by { |location| location.split(".").last }
      duplicates = groups.select { |_, locations| locations.size > 1 }
      unless duplicates.empty?
        raise ArgumentError, "duplicate law IDs: #{duplicates.keys.join(", ")}"
      end
      @law_paths = groups.transform_values(&:first).freeze
      validate_clashes
      @excerpts = {}
      @prompts = {}
    end

    # A reading view of the canonical spine, not a second law or system prompt.
    def spoken_text(section = nil)
      body = data.reject { |key, _| %w[schema version].include?(key) }
      if section
        keys = section.split(".", -1)
        raise KeyError, section if keys.empty? || keys.any?(&:empty?) || keys.last == "url"

        value = keys.reduce(body) { |mapping, key| mapping.is_a?(Hash) ? mapping.fetch(key) : raise(KeyError, section) }
        body = { keys.last => value }
      end
      "MASTER constitution.\n\n#{spoken_value(body)}\n"
    end

    def spoken_value(value)
      case value
      when Hash
        value.filter_map do |name, child|
          next if name == "url"

          prose = spoken_value(child)
          name == "statement" ? prose : "#{spoken_label(name)}.\n#{prose}"
        end.join("\n\n")
      when Array
        value.map { |child| spoken_value(child) }.join("\n")
      else
        phrase = value.to_s.strip.gsub(%r{https?://\S+}) do |url|
          "the linked reference#{url[/[.,;:!?]+\z/]}"
        end
        phrase = phrase.gsub(%r{/fix\b}, "fix")
                       .gsub(/\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*\b/) { |word| spoken_word(word) }
        phrase.match?(/[.!?]\z/) ? phrase : "#{phrase}."
      end
    end

    def spoken_label(name)
      SPOKEN_NAMES.fetch(name) { name.tr("_", " ").downcase.capitalize }
    end

    def spoken_word(word)
      return SPOKEN_NAMES.fetch(word) if SPOKEN_NAMES.key?(word)
      return spoken_label(word) if word.include?("_") && law_ids.include?(word)

      word.gsub("_", " underscore ")
    end

    private :spoken_value, :spoken_label, :spoken_word

    def version = data.fetch("version")
    def digest = @digest ||= Digest::SHA256.hexdigest(text)[0, 12].freeze
    def source_blob = @source_blob ||= Digest::SHA1.hexdigest("blob #{text.bytesize}\0#{text}").freeze

    # All public law ids: absolutes, method, and principle index (UPPER_SNAKE).
    def law_ids = @law_paths.keys

    def principle_names = law_ids

    # Compare by location, not just ID: moving a law between authority
    # groups is itself a change, even when the statement is identical.
    def law_locations = @law_locations

    def build_law_locations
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

    def validate_mapping_keys(node)
      if node.is_a?(Psych::Nodes::Mapping)
        keys = node.children.each_slice(2).map(&:first)
        unless keys.all? { |key| key.is_a?(Psych::Nodes::Scalar) }
          raise ArgumentError, "constitution requires scalar mapping keys"
        end

        duplicate = keys.group_by(&:value).find { |_, matches| matches.size > 1 }
        raise ArgumentError, "duplicate YAML key: #{duplicate.first}" if duplicate
      end
      node.children&.each { |child| validate_mapping_keys(child) }
    end

    def validate_clashes
      return unless data.key?("clashes")

      section = data.fetch("clashes")
      unless section.is_a?(Hash) && section["rule"].is_a?(String) && !section["rule"].strip.empty? &&
             section["rulings"].is_a?(Hash) && !section["rulings"].empty?
        raise ArgumentError, "invalid clash section"
      end

      section.fetch("rulings").each do |name, ruling|
        unless name.is_a?(String) && name.match?(/\A[a-z][a-z0-9_]*\z/) && ruling.is_a?(Hash)
          raise ArgumentError, "invalid clash ruling: #{name}"
        end

        ids = ruling["between"]
        unless ids.is_a?(Array) && ids.size >= 2 && ids.uniq == ids && (ids - law_ids).empty?
          raise ArgumentError, "clash ruling #{name} needs distinct current laws"
        end
        unless ruling["ruling"].is_a?(String) && !ruling["ruling"].strip.empty?
          raise ArgumentError, "clash ruling #{name} needs a ruling"
        end
      end
    end

    private :validate_mapping_keys, :build_law_locations, :validate_clashes

    def changes_from(base)
      before = base.law_locations
      after = law_locations
      (before.keys | after.keys).sort.filter_map do |location|
        next if before.key?(location) && after.key?(location) && before[location] == after[location]

        state = !before.key?(location) ? "added" : !after.key?(location) ? "removed" : "changed"
        { location: location, state: state }
      end
    end

    # Polarity word pairs: negation first, affirmation second. The
    # affirmation side excludes the negation spelling so "must not" never
    # counts as a "must".
    POLARITY_PAIRS = [
      [/\bnever\b/i, /\balways\b/i],
      [/must not/i, /must(?! not)/i],
      [/\bcannot\b/i, /\bcan\b(?!not)/i],
      [/\brefuse\w*/i, /\brequire\w*/i],
      [/\bforbid\w*/i, /\brequire\w*/i],
      [/\bprohibit\w*/i, /\ballow\w*/i]
    ].freeze

    def elaboration_locations
      data.fetch("elaborations", {}).filter_map do |id, body|
        statement = body.is_a?(Hash) ? body["statement"] : nil
        ["elaborations.#{id}", statement] if id.is_a?(String) && statement.is_a?(String)
      end.to_h
    end

    # A law location's value is the whole law body; the statement carries the
    # governing words.
    def statement_text(value)
      body = value.is_a?(Hash) ? value["statement"] : value
      body.is_a?(String) ? body : ""
    end

    # An edit that flips a rule's polarity is how a governing statement turns
    # into its own contradiction. Report every changed law statement or
    # elaboration whose text swaps one polarity word pair, so the reviewer
    # reconciles the direction before the revision lands, not after.
    def contradiction_candidates(base)
      candidates = []
      { "law" => [base.law_locations, law_locations],
        "elaboration" => [base.elaboration_locations, elaboration_locations] }.each do |kind, (before, after)|
        (before.keys & after.keys).sort.each do |location|
          old = statement_text(before[location])
          new = statement_text(after[location])
          flips = POLARITY_PAIRS.filter_map do |negative, affirmative|
            if negative.match?(old) && !negative.match?(new) && affirmative.match?(new)
              "#{negative.inspect} became #{affirmative.inspect}"
            elsif affirmative.match?(old) && !affirmative.match?(new) && negative.match?(new)
              "#{affirmative.inspect} became #{negative.inspect}"
            end
          end
          candidates << { kind: kind, location: location, flip: flips.join("; ") } unless flips.empty?
        end
      end
      candidates
    end

    def spine_text
      range = elaboration_range
      return text unless range

      lines = text.lines
      lines.slice!(range)
      lines.join
    end

    def elaboration_range
      key, value = @document.root.children.each_slice(2).find { |entry, _| entry.value == "elaborations" }
      return unless key

      finish = value.end_line + (value.end_column.positive? ? 1 : 0)
      key.start_line...finish
    end
    private :elaboration_range

    # Index the corpus statements by their actual YAML node ranges.
    # The full source bytes remain authoritative. Never silently omit an entry.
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
      retired = entries.keys - law_ids
      raise ArgumentError, "law corpus names retired laws: #{retired.join(', ')}" unless retired.empty?

      @reference_parents = statements.transform_values { |entry| entry["parent"] if entry.is_a?(Hash) }.freeze
      unknown = @reference_parents.values.compact.uniq - law_ids
      raise ArgumentError, "unknown corpus parent: #{unknown.join(', ')}" unless unknown.empty?
      @reference_entries = entries.freeze
    rescue Psych::Exception, KeyError => e
      raise ArgumentError, "invalid law corpus: #{e.message}"
    end

    def reference_source
      @reference_source ||= begin
        range = elaboration_range
        body = range ? text.lines[range].join.sub(/\Aelaborations:/, "statements:") : "statements: {}\n"
        ("# Generated from constitution.yml. Do not edit; not a separate authority.\n" + body).freeze
      end
    end

    # Validate complete governing snapshots at load; .new also supports partial
    # documents for comparison and spoken projections.
    def validate_references!
      validate_applicability!
      sources = data.fetch("craft_sources", {}).fetch("references", {})
      ids = sources.values.flat_map { |entry| entry.fetch("laws", []) }
      ids += data.fetch("applicability", {}).fetch("cargo", [])
      unknown = ids.uniq - law_ids
      raise ArgumentError, "unknown law referenced: #{unknown.join(', ')}" unless unknown.empty?

      reference_entries
      allowed = law_ids | data.fetch("status", {}).fetch("values", []) |
                data.dig("principles", "transformations", "order").to_a | FOREIGN_ID_NAMESPACES
      stray = { "constitution.yml" => text }.flat_map do |label, source|
        source.lines.each_with_index.flat_map do |line, index|
          next [] if line.lstrip.start_with?("#")

          (line.scan(/\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b/) - allowed).uniq.map do |id|
            "#{label}:#{index + 1} #{id}"
          end
        end
      end
      raise ArgumentError, "unresolved UPPER_SNAKE references: #{stray.join('; ')}" unless stray.empty?
    end

    # How each law is enforced: narrow registered detectors, and the evidence
    # classes a reviewer must supply. A detector is not full-law proof.
    def law_audit
      detectors = Law.all.group_by(&:principle)
      law_ids.to_h do |id|
        [id, { depth: reference_entries.key?(id), detectors: Array(detectors[id]).map(&:id).sort,
               evidence: evidence_guide.fetch(id).fetch("types") }]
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
      # The constitution, not the storage order of its evidence map, orders review.
      @evidence_guide = law_ids.to_h { |id| [id, rows.fetch(id)] }
    rescue Psych::Exception => e
      raise ArgumentError, "invalid law evidence guide: #{e.message}"
    end

    def evidence_prompt
      @evidence_prompt ||= evidence_guide.map do |id, row|
        "#{id} (#{row.fetch('types').join(', ')}): #{row.fetch('criterion')}"
      end.join("\n").freeze
    end

    def related_laws(id)
      raise ArgumentError, "unknown law #{id}" unless law_ids.include?(id)

      reference_entries
      children = @reference_parents.filter_map { |key, parent| key if parent == id }
      { parent: @reference_parents[id], children: law_ids & children }
    end

    def lookup_law(id)
      raise ArgumentError, "unknown law #{id}" unless law_ids.include?(id)

      depth = reference_entries[id]
      ["# Constitution\n#{law_excerpt(id)}\n", depth && "# Constitution elaboration: full statement\n#{depth}"].compact.join("\n")
    end

    def search_laws(term)
      raise ArgumentError, "law search needs a nonempty term" if term.strip.empty?

      needle = term.downcase
      law_ids.select { |id| id.downcase.include?(needle) || lookup_law(id).downcase.include?(needle) }
    end

    def agent_contract(path, existing: "")
      header = path == ".cursor/rules/master.mdc" ? CURSOR_HEADER : ""
      # Preserve repository-specific recovery notes in the MASTER card.
      suffix = if %w[MASTER/AGENTS.md MASTER/GLM.md].include?(path)
                 existing.include?(ENTRY_END) ? existing.split(ENTRY_END, 2).last.delete_prefix("\n") : "\n#{existing}"
               else
                 ""
               end
      ids = path == "MASTER/AGENTS.md" ? ENTRY_LAWS : ENTRY_CRITICAL
      guidance = path == "MASTER/GLM.md" ? "Use yourself as primary LLM for /fix runs within your sandbox.\n" : ""
      excerpts = ids.map { |id| law_excerpt(id) }.join("\n\n")
      index = "Entry laws: #{ENTRY_LAWS.join(', ')}."
      "#{header}#{ENTRY_BEGIN}\n#{ENTRY_HEADER}#{guidance}\nSource: constitution v#{version}; Git blob #{source_blob}; governing SHA-256 #{snapshot_digest}.\n\n#{index}\n\n```yaml\n#{excerpts}\n```\n\n" \
        "Regenerate: `ruby MASTER/bin/master agent-contracts --write`.\n" \
        "Verify: `ruby MASTER/bin/master agent-contracts --check`.\n#{ENTRY_END}\n#{suffix}"
    end

    # Bounded index; the full source remains authoritative.
    def digest_text
      lines = law_locations.map do |location, statement|
        id = location.split(".").last
        prose = statement.is_a?(Hash) ? statement["statement"].to_s : statement.to_s
        first = prose.split(/(?<=\.)\s/, 2).first.to_s.gsub(/\s+/, " ").strip
        "- #{id}: #{first}"
      end
      <<~MARKDOWN
        # MASTER constitutional digest

        One line per current law, generated from the constitution; the complete
        source wins. This is a bounded view, not a system prompt. Consult the
        full text and `ruby MASTER/bin/master law <ID>` before deciding or
        changing anything.

        Source: constitution v#{version}; Git blob #{source_blob}; governing SHA-256 #{snapshot_digest}.

        #{lines.join("\n")}

      MARKDOWN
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

    def law_excerpt(id)
      return @excerpts.fetch(id) if @excerpts.key?(id)

      location = @law_paths[id]
      raise KeyError, "missing entry law #{id}" unless location

      keys = location.split(".")
      group = keys[0...-1].reduce(@document.root) do |mapping, name|
        mapping.children.each_slice(2).find { |key, _| key.value == name }.last
      end
      key, = group.children.each_slice(2).find { |entry, _| entry.value == id }
      if group.style == Psych::Nodes::Mapping::FLOW
        return @excerpts[id] = YAML.dump(id => law_locations.fetch(location)).delete_prefix("---\n").rstrip.freeze
      end

      lines = text.lines
      continuation = lines.drop(key.start_line + 1).take_while do |line|
        line.strip.empty? || line[/\A */].size > key.start_column
      end
      lines = [lines.fetch(key.start_line)] + continuation
      @excerpts[id] = lines.map { |line| line.delete_prefix(" " * key.start_column) }.join.rstrip.freeze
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

    # Bind every law receipt and projection to the sole governing source.
    def snapshot_digest = @snapshot_digest ||= Digest::SHA256.hexdigest(text).freeze

    def law_retrieval_ids(receipts)
      receipts.filter_map do |receipt|
        next unless receipt.tool == "law" && receipt.ok && receipt.before == snapshot_digest
        next unless law_ids.include?(receipt.target)

        content = lookup_law(receipt.target)
        receipt.target if receipt.output == content && receipt.after == Digest::SHA256.hexdigest(content)
      end.uniq.sort
    end

    # Positive review hints only. Artifact names cannot establish exclusions.
    def review_seeds(detector_laws)
      known = law_ids
      detector_laws.sort.to_h do |path, ids|
        names = review_groups(path).flat_map { |group| data.fetch("principles").fetch(group).keys }
        [path, known & (ids + names.select { |id| review_hint?(path, id) })]
      end
    end

    def validate_applicability!
      policy = data.fetch("applicability")
      groups = data.fetch("principles").keys - ["transformations"]
      declared = %w[core surface].flat_map do |kind|
        names = policy[kind]
        raise ArgumentError, "invalid applicability.#{kind}" unless names.is_a?(Array) && !names.empty?

        names
      end
      unless declared.uniq == declared && (declared - groups).empty? && (groups - declared).empty?
        raise ArgumentError, "applicability must list each principle group exactly once"
      end
    end
    private :validate_applicability!

    def review_groups(path)
      extension = File.extname(path).downcase
      basename = File.basename(path)
      policy = data.fetch("applicability")
      code = %w[.rb .gemspec .erb .js .ts .sh .zsh .ksh].include?(extension) ||
             %w[Rakefile Gemfile].include?(basename)
      groups = code ? policy.fetch("core").dup : []
      groups << "robustness" if path.start_with?("OPENBSD/")
      groups << "prose" if %w[.md .txt .rst .adoc .yml .yaml .json .toml .ini .conf].include?(extension)
      if %w[.html .erb .css .scss .svg .js .ts].include?(extension)
        groups << "prose"
        groups.concat(policy.fetch("surface"))
      end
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
        seed_corpus_not_returned_ids: (seeds.values.flatten.uniq & reference_entries.keys).sort - returned_ids,
        corpus_not_returned_ids: reference_entries.keys.sort - returned_ids,
        applicability: "unproved",
        adherence: "unproved"
      }
    end

    # The complete source remains available through exact, receipt-backed lookups.
    def indexed_prompt
      @indexed_prompt ||= "#{system_prompt}\n---\n" \
        "Law corpus SHA-256: #{Digest::SHA256.hexdigest(reference_source)}. " \
        "Full statements are not embedded in this experimental projection. Use law with exact IDs " \
        "to consult complete applicable statements before deciding or changing source. " \
        "Report evidence gaps; retrieval is not proof of compliance.\n" \
        "Law IDs: #{law_ids.join(', ')}".freeze
    end

    # A fresh Constitution instance is loaded at each agent turn. Within
    # that snapshot the complete governing prompt is byte-identical.
    def system_prompt(full: false, runtime: true)
      key = [full, runtime]
      return @prompts.fetch(key) if @prompts.key?(key)

      body = full ? text : spine_text
      revision = "#{body}\n---\nConstitution revision: #{version} sha #{digest}. Apply it to every turn and delegate.\n"
      @prompts[key] = (runtime ? revision + RUNTIME_NOTE : revision).freeze
    end

    # Specialists receive the same laws, but have no tools or terminal verdict.
    def reviewer_prompt(role)
      "#{system_prompt(full: true, runtime: false)}You are the #{role}. Work independently, read-only. " \
        "Use supplied evidence; never claim tests or renderings you did not observe. Return only the requested JSON."
    end
  end
end
