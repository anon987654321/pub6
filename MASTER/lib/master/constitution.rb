# frozen_string_literal: true

require "ripper"
require_relative "log"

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
      PRESERVE_FIRST MAIN_PUBLICATION_AUTHORITY
      CONSTITUTIONAL_PROPAGATION CONSTITUTIONAL_INTEGRITY ANTI_SIMULATION TRUTHFUL_STATUS
      NO_TRUNCATION REFUSE_RATHER_THAN_INVENT FOREIGN_WORK SHARED_MAIN ZERO_PROMPT_ADOPTION TRANSITIVE_ADHERENCE
      CONSTITUTIONAL_CONTINUITY CONSTITUTIONAL_PROOF MEASURED_REFINEMENT ONE_OWNER MINIMUM_EXPRESSION STRUCTURAL_ELEGANCE
      SEAMLESS_INTEGRATION KISS DRY YAGNI SANDBOX_BOOTSTRAP LIBRESSL_FIRST VIPS_FIRST
      RUBY_FIRST STRICT_SHELL STRUNK_WHITE PROSE_COMPOSITION ENGLISH_FIRST SPARE_COMMENTS
      DMESG_TRANSCRIPT BRINGHURST RAMS NIELSEN REACH
    ].freeze
    # Keep a complete entry projection in MASTER and short native bootstraps.
    ENTRY_CRITICAL = %w[
      PRESERVE_FIRST MAIN_PUBLICATION_AUTHORITY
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

      rows = YAML.safe_load_file(File.join(ROOT, "data", "evidence.yml")).fetch("law_evidence")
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

  Law.define("ruby_silent_rescue", principle: "NO_SILENT_RESCUE", files: ["*.rb", "Rakefile"]) do |text|
    next [] unless text.valid_encoding? && text.include?("rescue")

    # Tokenize only candidate sources: strings, comments and regexes are not code.
    begin
      tokens = Ripper.lex(text).reject { |_, kind, _, _| kind == :on_sp }
    rescue ArgumentError => error
      next [[1, "cannot establish rescue safety: #{error.message}"]]
    end
    separators = %i[on_nl on_semicolon on_comment]
    tokens.each_with_index.filter_map do |(position, kind, word, state), i|
      next unless kind == :on_kw && word == "rescue"

      line = position.first
      following = tokens[i + 1]
      boundary = tokens[i + 2]
      if state.to_i & Ripper::EXPR_LABEL != 0
        next unless following && following[1] == :on_kw && %w[nil next].include?(following[2])
        next unless boundary.nil? || %i[on_nl on_ignored_nl on_comment on_semicolon on_rbrace on_rparen on_rbracket].include?(boundary[1]) ||
                    (boundary[1] == :on_kw && %w[end if unless].include?(boundary[2]))

        [line, "rescue #{following[2]} swallows every error"]
      else
        # A clause header ends at its separator. An ignored newline may
        # continue the exception expression rather than begin the body.
        body = i + 1
        body += 1 while body < tokens.size && !separators.include?(tokens[body][1])
        body += 1 while body < tokens.size && (separators + [:on_ignored_nl]).include?(tokens[body][1])
        terminator = tokens[body]
        if terminator && terminator[1] == :on_kw && %w[end ensure else rescue].include?(terminator[2])
          [line, "empty rescue block swallows the error"]
        end
      end
    end
  end


  # Kernel.eval is the unsafe call even written with a receiver; a document's
  # own eval method is not.
  def self.kernel_receiver?(tokens, period)
    return false unless period && tokens[period][1] == :on_period

    before = period.pred.downto(0).find { |j| tokens[j][1] != :on_sp }
    return false unless before

    if tokens[before][1] == :on_op && tokens[before][2] == "::"
      before = (before + 1...tokens.size).find { |j| tokens[j][1] != :on_sp }
      return false unless before
    end
    tokens[before][1] == :on_const && tokens[before][2] == "Kernel"
  end

  # Shell sinks the unsafe call law inspects. The candidate guard and the
  # token walk read one list, so a new sink cannot reach one and miss the other.
  SHELL_SINKS = %w[system exec spawn capture2 capture2e capture3 popen2 popen2e popen3 popen].freeze
  SHELL_SINK_GUARD = /\b(?:#{SHELL_SINKS.join("|")})\b/

  Law.define("ruby_unsafe_call", principle: "UNSAFE_CALLS", files: ["*.rb", "Rakefile"]) do |text|
    next [] unless text.valid_encoding?
    next [] unless text.match?(/\beval\b|#{SHELL_SINK_GUARD}|`|%x/)

    # Token-based: strings, comments and regexes are never code. Catches
    # eval(...), system/exec/spawn with an interpolated string argument,
    # and backtick / %x commands that embed interpolation.
    begin
      tokens = Ripper.lex(text)
    rescue ArgumentError => error
      next [[1, "cannot establish call safety: #{error.message}"]]
    end

    findings = []
    i = 0
    while i < tokens.size
      pos, kind, word, = tokens[i]
      line = pos.first

      if kind == :on_ident && word == "eval"
        # Method call form: eval( or eval <arg>. A receiver field (obj.eval,
        # obj&.eval) and a symbol literal (:eval) are not Kernel#eval.
        prev = i.pred.downto(0).find { |j| tokens[j][1] != :on_sp }
        receiver = prev && (tokens[prev][1] == :on_period ||
                            (tokens[prev][1] == :on_op && tokens[prev][2] == "&."))
        symbol = prev && tokens[prev][1] == :on_symbeg
        if prev.nil? || !(receiver || symbol) || kernel_receiver?(tokens, prev)
          findings << [line, "eval or a shell command built from interpolated input"]
        end
      elsif kind == :on_ident && SHELL_SINKS.include?(word)
        # Shell sinks: Kernel system/exec/spawn, Open3 capture/popen, IO.popen.
        # Flag only when the first string argument is double-quoted with
        # interpolation. Multi-arg literal form stays clean.
        j = i + 1
        j += 1 while j < tokens.size && tokens[j][1] == :on_sp
        if j < tokens.size && tokens[j][1] == :on_lparen
          j += 1
          j += 1 while j < tokens.size && tokens[j][1] == :on_sp
        end
        if j < tokens.size && tokens[j][1] == :on_tstring_beg && tokens[j][2].start_with?('"')
          k = j + 1
          interpolated = false
          while k < tokens.size && tokens[k][1] != :on_tstring_end
            interpolated = true if tokens[k][1] == :on_embexpr_beg
            k += 1
          end
          findings << [line, "eval or a shell command built from interpolated input"] if interpolated
        end
      elsif kind == :on_backtick || (kind == :on_ident && word == "x" && i > 0 && tokens[i - 1][1] == :on_op && tokens[i - 1][2] == "%")
        # Backtick command or %x(...) — flag when the body contains embexpr.
        k = i + 1
        interpolated = false
        closer = kind == :on_backtick ? :on_tstring_end : :on_rparen
        # %x may use ( { [ delimiters; Ripper still emits embexpr inside.
        while k < tokens.size
          interpolated = true if tokens[k][1] == :on_embexpr_beg
          break if tokens[k][1] == closer || tokens[k][1] == :on_tstring_end
          k += 1
        end
        findings << [line, "eval or a shell command built from interpolated input"] if interpolated
      end
      i += 1
    end
    findings.uniq
  end

  Law.define("ruby_sql_string", principle: "UNSAFE_CALLS", files: ["*.rb"]) do |text|
    # Method list follows common ActiveRecord sinks that accept raw SQL
    # fragments (Airbnb RiskyActiverecordInvocation / Semgrep family).
    pattern = /(?<!I18n)\.(where|order|reorder|group|having|joins|select|from|find_by_sql|pluck|exists\?|update_all|delete_all|destroy_all)\s*\(\s*"[^"]*#\{/
    Law.matching(text, pattern, "SQL built by string interpolation; use bound parameters")
  end

  Law.define("ruby_debugger", principle: "LINT_BEAUTIFY", files: ["*.rb", "*.erb"]) do |text|
    Law.matching(text, /^\s*(binding\.(pry|irb)|byebug|debugger)\b/, "debugger call left in source")
  end

  # Yield each method's first line and its count of code lines. A signature may
  # span lines; an endless method has no body to measure.
  method_lengths = lambda do |lines, &found|
    lines.each_with_index do |line, i|
      indent = line[/\A(\s*)def\s+[\w.?!=\[\]<>+-]+(\(.*)?\s*(#.*)?\z/, 1]
      next unless indent

      last = i
      signature = line.dup
      while signature.count("(") > signature.count(")") && last + 1 < lines.size
        last += 1
        signature << lines[last]
      end
      next unless signature.match?(/\A\s*def\s+[\w.?!=\[\]<>+-]+(\(.*\))?\s*(#[^\n]*)?\s*\z/m)
      # An endless definition owns no end-matched body: "def f(x) = g(x)"
      # closes its argument list before the expression, so a body expression
      # carrying balanced parens can complete the signature above, and
      # measuring from here would absorb the following methods until their
      # next end at this indent. Skip only when the argument parens balance,
      # a bare " = " assignment follows and the expression itself balances;
      # the scan stays string-blind like the signature match, so a default
      # argument whose quoted text mimics the shape still measures.
      depth = 0
      endless = false
      signature.chars.each_with_index do |char, index|
        if char == "("
          depth += 1
        elsif char == ")"
          depth -= 1
          if depth.zero?
            rest = signature[(index + 1)..].to_s
            expression = rest.sub(/\A\s*=[^=]/m, "")
            endless = expression != rest && expression.count("(") == expression.count(")")
            break
          end
        end
      end
      next if endless

      closing = /\A#{indent}end\b/
      length = lines.drop(last + 1).take_while { |body| !closing.match?(body) }
      next if last + 1 + length.size >= lines.size

      found.call(i, length.count { |body| !body.strip.empty? && !body.lstrip.start_with?("#") })
    end
  end

  # A migration is applied history: it is never re-read as logic, and rewriting
  # one that has run changes nothing but its diff.
  Law.define("ruby_long_method", principle: "BOUNDED_LOAD", files: ["*.rb"]) do |text, path|
    next [] if %r{(\A|/)db/migrate/}.match?(path.to_s)

    limit = 25
    findings = []
    method_lengths.call(text.lines) do |i, length|
      findings << [i + 1, "method has #{length} body lines (review threshold #{limit}); inspect cognitive load"] if length > limit
    end
    findings
  end

  # Threshold extraction is only a repair while it removes cognitive load.
  # An extraction that leaves a marked helper under half the budget split
  # one cohesive phase into fragments; fold it back instead of keeping it.
  Law.define("ruby_over_eager_split", principle: "BOUNDED_LOAD", files: ["*.rb"]) do |text, path|
    next [] if %r{(\A|/)db/migrate/}.match?(path.to_s)

    limit = 25
    lines = text.lines
    findings = []
    method_lengths.call(lines) do |i, length|
      provenance = lines[[i - 3, 0].max...i].join
      next unless provenance.include?("under the review threshold") && length.positive? && length < limit / 2

      findings << [i + 1, "marked extraction has only #{length} body lines (under half the review threshold #{limit}); consider folding the split back"]
    end
    findings
  end

  # File size alone does not establish mixed responsibility. BOUNDED_LOAD
  # still requires semantic review; retain the old fixtures as counterexamples.

  Law.define("shell_strict_mode", principle: "STRICT_SHELL", files: ["*.{sh,zsh}"],
                                  shebang: /\b(ba|z|k)?sh\b/) do |text, path|
    # rc.subr owns status handling; changing its native ksh contract is not repair.
    native = %r{\AOPENBSD/mirror/etc/rc\.d/[^/]+\z}.match?(path.to_s) &&
             text.start_with?("#!/bin/ksh\n") && text.match?(%r{^\s*\.\s+/etc/rc\.d/rc\.subr\s*$})
    next [] if native

    # An explicit status capture must reach its failure report even on nonzero exit.
    header = text.lines.take_while { |line| line.strip.empty? || line.lstrip.start_with?("#") }.join
    receipt = header.match?(/^# scan: intentional - STRICT_SHELL: \S[^\n]*$/)
    captures = text.match?(/^status=\$\?\s*$/) && text.include?('if [ "$status" -ne 0 ]')
    next [] if receipt && captures

    # A file of functions alone is sourced; its options would leak into the caller's shell.
    code = text.lines.reject { |line| line.strip.empty? || line.lstrip.start_with?("#") }.join
    next [] if code.match?(/\A(?:\w+\(\) \{\n(?:[ \t]+[^\n]*\n)*\}\n)+\z/)

    # This sourced platform runtime has a top-level body; strict options belong
    # to its callers. A guarded exit alone does not exempt an executable script.
    selector = path.to_s == "OPENBSD/lib/ruby_select.sh" &&
               header.include?("sourced by sh, ksh and zsh") &&
               code.match?(/^\w+\(\)\s*\{/) &&
               code.match?(/\breturn\s+1\s+2>\/dev\/null\s*\|\|\s*exit\s+1/)
    next [] if selector

    # Strict mode must precede the first command, however long the header comment.
    head = text.each_line.reject { |line| line.strip.empty? || line.lstrip.start_with?("#") }.first(15).join
    strict = /set\s+-[a-z]*e|set\s+-o\s+errexit|setopt\s+(err_exit|errexit)/
    [[1, "script does not fail fast (set -eu or setopt err_exit)"]] unless strict.match?(head)
  end

  Law.define("shell_batch_delete", principle: "NEVER_BATCH_DELETE",
                                   files: ["*.{sh,zsh,rb,yml}", "Rakefile", "Makefile"],
                                   shebang: /\b(ba|z|k)?sh\b/) do |text|
    Law.matching(text, /\brm\s+-[a-zA-Z]*(rf|fr|Rf|fR)\b[^\n]*[*$]/,
                 "recursive forced delete of a glob or variable")
  end

  # Key-shaped values are secrets anywhere. A named assignment in a test file or
  # shared test examples is a test credential, and in a locale file it is a
  # field label. Seeds can run in production, so they get no exemption.
  Law.define("secret_in_source", principle: "SECRETS_STAY_OUT", files: ["*"]) do |text, path|
    keys = [
      /-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----/,
      /\bAKIA[0-9A-Z]{16}\b/,
      /\b(sk-ant-[\w-]{20,}|sk-(proj-)?[A-Za-z0-9]{32,}|ghp_[A-Za-z0-9]{36}|github_pat_\w{40,}|xox[abp]-[\w-]{10,})/
    ]
    # The name carries its own prefix or suffix in real code: client_secret,
    # AWS_SECRET_ACCESS_KEY, DB_PASSWORD. The keyword must be a whole segment,
    # so `tokenize`, `tokens` and `token_prefix` are not credential names.
    name = /(?<![\w-])(?:[\w-]*[_-])?(?:password|passwd|secret|token|api[_-]?key|apikey|access[_-]?key|private[_-]?key)(?:[_-][\w-]*)*(?![\w-])\s*[:=]\s*/i
    # A literal, quoted or bare, without spaces or path separators: `params[:password]`,
    # `Rails.application.credentials.api_key` and `/oauth2/token` are references.
    assignment = /#{name}(?:"([A-Za-z0-9_+=-]{8,})"|'([A-Za-z0-9_+=-]{8,})'|([A-Za-z0-9_+=-]{8,})(?=\s|\z))/
    # A prefix (`ad-organ`), an identifier (`access_token`) or a name (`password`)
    # has no entropy. A secret carries a digit, or is long and mixed case.
    literal = ->(value) { value.match?(/\d/) || (value.length >= 20 && value.match?(/[a-z]/) && value.match?(/[A-Z]/)) }
    message = "credential in source; read it from the environment or a secret store"
    local = File.basename(path.to_s).match?(/(_test|_spec|_test_case|_examples)\.rb\z|\Atest_\w*\.rb\z/) ||
            %r{(\A|/)config/locales/}.match?(path.to_s)
    text.each_line.with_index(1).filter_map do |line, number|
      next unless line.valid_encoding?
      next [ number, message ] if keys.any? { |key| key.match?(line) }

      candidates = line.scan(assignment).filter_map { |captures| captures.flatten.compact.first }
      [ number, message ] if !local && candidates.any? { |candidate| literal.call(candidate) }
    end
  end

  # ERB tags are code, not markup: blank them, keeping newlines, before reading HTML.
  erb_markup = ->(text) { text.gsub(/<%.*?%>/m) { |tag| tag.gsub(/[^\n]/, " ") } }

  Law.define("html_img_alt", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(erb_markup.call(text),/<img\b(?![^>]*\balt\s*=)[^>]*>/i, "image without alt text (use alt=\"\" if decorative)")
  end

  Law.define("html_lang", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(erb_markup.call(text),/<html\b(?![^>]*\blang\s*=)/i, "document does not declare its language")
  end

  # Vendored and built sheets are not authored here. Reduced-motion and print
  # blocks are global guarantees that must beat every component, so they may
  # use !important; a comment that names it is prose.
  Law.define("css_important", principle: "CSS", files: ["*.{css,scss}"]) do |text, path|
    next [] if %r{(\A|/)(public|app/assets/builds)/|\.min\.css\z}.match?(path.to_s)

    guarantee = nil
    depth = 0
    comment = false
    text.each_line.with_index(1).filter_map do |line, n|
      code = line.sub(%r{//.*}, "")
      code = code.gsub(%r{/\*.*?\*/}, "")
      if comment
        comment = !code.include?("*/")
        code = comment ? "" : code.sub(%r{\A.*?\*/}, "")
      end
      if (open = code.index("/*"))
        comment = true
        code = code[0...open]
      end
      guarantee ||= depth if code.match?(/@media[^{]*(prefers-reduced-motion|\bprint\b)/)
      receipt = line.match?(%r{//\s*scan: intentional - css_important: \S[^\n]*$})
      flagged = guarantee.nil? && code.include?("!important") && !receipt
      depth += code.count("{") - code.count("}")
      guarantee = nil if guarantee && depth <= guarantee
      [n, "!important overrides the cascade layers"] if flagged
    end
  end

  # Node programs and JavaScript test harnesses speak through stdout; browser code does not.
  Law.define("js_debug", principle: "LINT_BEAUTIFY", files: ["*.{js,mjs,cjs,ts}"]) do |text, path|
    node = %r{(\A|/)test/javascript/}.match?(path.to_s) ||
           text.match?(/^\s*import\b[^\n]*\bfrom\s+["']node:/) ||
           text.match?(/^\s*(?:const|let|var)\s+[^\n=]+=\s*require\(\s*["']node:/)
    pattern = node ? /^\s*(console\.debug\(|debugger;?\s*$)/ : /^\s*(console\.(log|debug)\(|debugger;?\s*$)/
    Law.matching(text, pattern, "debug output left in source")
  end

  # The Rails products default to Norwegian, so their templates are Norwegian
  # copy: the text a reader sees and the string literals ERB prints. Comments
  # and code are blanked, keeping line numbers.
  norwegian_template = %r{(\A|/)RAILS/(?!master/)[^/]+/}
  # Named apart from the secret-literal test above; the two never share a value.
  erb_literal = /"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/
  erb_copy = lambda do |text|
    blank = ->(span) { span.gsub(/[^\n]/, " ") }
    text.gsub(/<%#.*?%>|<!--.*?-->|<(script|style)\b[^>]*>.*?<\/\1\s*>/mi) { blank.(Regexp.last_match[0]) }
        .gsub(/<%.*?%>/m) { |tag| tag.gsub(/#{erb_literal}|[^\n]/) { |piece| piece.size > 1 ? piece : " " } }
  end

  # The brgen seed and prose corpus is Norwegian copy as well: the demo data,
  # the per-city content and the plausible-content pools the seeders store and
  # the feeds render. Ruby lexes it, so the extractor is exact where a regex
  # would guess: string literal contents are the copy, comments and the code
  # between literals are blanked, line numbers kept. Heredoc bodies and word
  # lists lex as string content and are read. Lexing is best effort: a source
  # that cannot lex is reported for review instead of being skipped silently.
  brgen_seed_corpus = %r{(\A|/)RAILS/brgen/lib/brgen/.*\.rb\z}
  ruby_copy = lambda do |text|
    next [] unless text.valid_encoding?

    begin
      tokens = Ripper.lex(text)
    rescue ArgumentError => error
      next [[1, "cannot lex seed source: #{error.message}"]]
    end
    lines = text.gsub(/[^\n]/, " ").split("\n", -1)
    tokens.each do |(line, col), kind, word, _|
      next unless kind == :on_tstring_content

      word.split("\n", -1).each_with_index do |piece, i|
        target = lines[line - 1 + i]
        next unless target

        at = i.zero? ? col : 0
        target[at, piece.length] = piece
      end
    end
    lines.join("\n")
  end

  Law.define("norwegian_em_dash", principle: "DASHES", files: ["*{nb,no}.yml", "*.{nb,no}.*", "*.erb", "*.rb"]) do |text, path|
    if path.to_s.end_with?(".erb")
      next [] unless norwegian_template.match?(path.to_s)

      text = erb_copy.(text)
    elsif path.to_s.end_with?(".rb")
      next [] unless brgen_seed_corpus.match?(path.to_s)

      extracted = ruby_copy.(text)
      next extracted if extracted.is_a?(Array)

      text = extracted
    end
    Law.matching(text, /—/, "em dash in Norwegian copy; use a spaced en dash")
  end

  # Inspect literal attributes only. Dynamic ERB values and raw-text elements
  # require rendered review; a static finding is not a DOM verdict.
  static_attributes = lambda do |text|
    clean = text.gsub(/<!--.*?-->|<%.*?%>/m) { |tag| tag.gsub(/[^\n]/, tag.start_with?("<%") ? "~" : " ") }
    clean = clean.gsub(/<(script|style|textarea|title)\b[^>]*>.*?<\/\1\s*>/mi) { |tag| tag.gsub(/[^\n]/, " ") }
    line = 1
    offset = 0
    clean.to_enum(:scan, /<[a-z][\w:-]*(?:[^<>"']|"[^"]*"|'[^']*')*>/im).flat_map do
      match = Regexp.last_match
      line += clean[offset...match.begin(0)].count("\n")
      offset = match.begin(0)
      tag = match[0]
      tag.scan(/\s+([^\s=\/<>]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>\x60]+))/).filter_map do |name, double, single, bare|
        value = double || single || bare
        [line, name.downcase, value] unless value.include?("~")
      end
    end
  end

  authored_markup = ->(path) { !%r{(\A|/)(public|vendor)/|app/assets/builds/|\.min\.html\z}.match?(path.to_s) }

  Law.define("html_duplicate_id", principle: "MARKUP", files: ["*.{html,erb}"]) do |text, path|
    next [] unless authored_markup.call(path)

    seen = {}
    static_attributes.call(text).filter_map do |line, name, id|
      next unless name == "id" && !id.empty? && !id.match?(/\s/)
      next [line, "literal id #{id} repeats; verify rendered uniqueness"] if seen.key?(id)

      seen[id] = line
      nil
    end
  end

  Law.define("markup_class_names", principle: "MARKUP", files: ["*.{html,erb}"]) do |text, path|
    next [] unless authored_markup.call(path)

    static_attributes.call(text).flat_map do |line, name, value|
      next [] unless name == "class"

      value.split.uniq.filter_map do |word|
        next unless word.include?("-")
        # Exact Swiper API classes are library contracts, not authored names.
        next if %w[swiper-wrapper swiper-slide swiper-button-next swiper-button-prev swiper-pagination
                   swiper-scrollbar swiper-no-mousewheel].include?(word)

        [line, "class #{word} uses dashes; review authored names, preserve library contracts"]
      end
    end
  end

  # A Ruby chain may continue on the next line, and a scope written there
  # binds the whole query. The tenant law reads the statement, not the line.
  def self.line_statements(text)
    statements = []
    start = nil
    buffer = +""
    text.each_line.with_index(1) do |line, n|
      stripped = line.lstrip
      continues = start && (stripped.start_with?(".", "&.") || buffer.rstrip.end_with?(".", ",", "("))
      if continues
        buffer << " " << stripped.strip
      else
        statements << [start, buffer] if start
        start, buffer = n, line.dup
      end
    end
    statements << [start, buffer] if start
    statements
  end

  # Lines that hold only literal text. A JavaScript heredoc can contain
  # Promise.all(...) that Ruby never runs.
  def self.literal_text_lines(text)
    kinds = Hash.new { |hash, key| hash[key] = [] }
    Ripper.lex(text).each { |(pos, kind, _, _)| kinds[pos.first] << kind unless kind == :on_sp }
    kinds.select do |_, seen|
      seen.all? { |kind| %i[on_tstring_content on_tstring_beg on_tstring_end on_heredoc_beg
                            on_heredoc_end on_embdoc on_embdoc_beg on_embdoc_end
                            on_ignored_sp].include?(kind) }
    end.keys
  rescue ArgumentError
    []
  end

  # Rails multi-tenant surfaces: prefer a named city scope (in_current_city) or
  # an explicit city_id / Current.city constraint when enumerating records that
  # look tenant-owned. acts_as_tenant default_scope is real but invisible at the
  # call site — the same reason CityScoped exists in RAILS.
  Law.define("rails_tenant_scoping", principle: "RAILS_QUERY_ECONOMY", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    # Law fixtures live under test/fixtures/laws and must still fire.
    # The law governs Rails application code: an ActiveRecord relation with a
    # city column. MASTER tooling holds plain enumerables and constant lookups,
    # so it is out of scope. Skip app tests, specs, and schema history too.
    in_rails = !path.to_s[%r{(?:\A|/)RAILS/}].nil?
    next [] unless in_rails || path.to_s.include?("fixtures/laws/")

    # Scan paths arrive with or without a leading "./" and sometimes without
    # the tree prefix, so strip the prefix in either position before the skip.
    rel = path.to_s.sub(%r{\A\./}, "").sub(%r{\A(?:MASTER|RAILS)/}, "").sub(%r{\A.*?/(?:MASTER|RAILS)/}, "")
    next [] if rel.match?(%r{(?:\A|/)(?:test|spec)/}) && !rel.include?("fixtures/laws/")
    next [] if rel.match?(%r{db/(migrate|schema)})
    # City tenancy (CityScoped / acts_as_tenant :city) lives in Brgen and the
    # shared engine it loads. Amber wardrobe and BSDPorts package index are
    # not city-partitioned; flagging their global enumerations is noise.
    next [] if rel.match?(%r{\A(?:amber|bsdports)/})
    next [] unless text.match?(/\.(all|find_each|find_in_batches|in_batches)\b|\bwhere\s*\(/)

    # Explicit scoping tokens that satisfy the law for this line.
    # A record bound to one owner is not a tenant-wide read: erasure, billing
    # and inbox jobs key on the person and must cross every city.
    # A row bound by its primary key, its natural key, a foreign key to a
    # variable, an association to an object, a time window or a scalar read is
    # not a tenant-wide enumeration. A literal foreign key such as
    # category_id: 3 still fires: it names a cross-cutting dimension, not one
    # row.
    scoped = Regexp.union(/in_current_city|for_city\b|city_id\s*:|city:\s*Current|ActsAsTenant|current_tenant|unscoped\b/,
                          /\bfind_by\w*/,
                          /\b(?:id|slug|record|token|handle)\s*:/,
                          /\b\w+_id\s*:\s*[@$A-Za-z_.]/,
                          /\b\w+_at\s*:\s*[@$A-Za-z_.]/,
                          /\b(?:user|sender|recipient|owner|account)_id\s*:/,
                          /\b(?:user|owner|sender|recipient|follower|followed|blocker|blocked|actor|target)\s*:\s*[@$A-Za-z_]/,
                          /\b(?:count|sum|exists\?|pluck|pick|first|take|last|size|minimum|maximum|average|distinct)\b/,
                          /\bfind\b/,
                          /\b\w+\s*:\s*@\w+/,
                          /\b(?:email|domain)\s*:/)

    message = "tenanted enumeration without a visible city scope; prefer in_current_city or an explicit city_id constraint"
    literal_lines = literal_text_lines(text)
    findings = []
    line_statements(text).each do |first_line, statement|
      next if literal_lines.include?(first_line)
      next if statement.lstrip.start_with?("#")
      next if scoped.match?(statement)

      # Constant.relation enumeration without a visible city constraint.
      if statement.match?(/\b[A-Z][\w:]*(?:::[A-Z][\w:]*)*\.(all|find_each|find_in_batches|in_batches)\b/)
        findings << [first_line, message]
        next
      end

      # Model.where(...) that neither binds city_id nor chains a city scope.
      if statement.match?(/\b[A-Z][\w:]*(?:::[A-Z][\w:]*)*\.where\s*\(/) && !statement.match?(/city_id|city:\s/)
        findings << [first_line, message]
      end
    end
    findings
  end

  # Rails request boundary: GET-shaped actions must not mutate state.
  # Conventionally GET methods are index/show/new/edit. Flag mutator calls
  # inside those method bodies. Principle: RAILS_REQUEST_BOUNDARY.
  Law.define("rails_get_mutation", principle: "RAILS_REQUEST_BOUNDARY", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    rel = path.to_s.sub(%r{\A.*?/(MASTER|RAILS)/}, "")
    fixture = rel.include?("fixtures/laws/")
    next [] unless fixture || path.to_s.match?(/_controller\.rb\z/)
    next [] if rel.match?(%r{\A(test|spec)/}) && !fixture

    get_actions = %w[index show new edit]
    mutators = /\.(save!?|update!?|destroy!?|delete|create!?|update_attribute|update_columns?|increment!?|decrement!?|touch|delete_all|update_all|insert_all|upsert)\b|\bupdate_attribute\b|\bupdate_columns?\b/
    # Navigation may append an analytics event or stamp a read receipt. Those
    # record that the page was reached, not state the page reads back. The event
    # class ends in Event; the receipt clears read_at. An unguarded
    # Tracking.create! or increment! still fires.
    blessed = /\b(?:\w*Event|\w+_events?)\.create!?(?:\(|\b)|\bupdate_all\([^)]*\bread_at\b/

    findings = []
    lines = text.each_line.to_a
    i = 0
    while i < lines.size
      line = lines[i]
      # Match "def index" / "def show" etc. at method definition depth.
      if (m = line.match(/\A(\s*)def\s+(#{Regexp.union(get_actions)})\b/))
        indent = m[1]
        action = m[2]
        i += 1
        while i < lines.size
          body = lines[i]
          # Method ends at next def/class/module at same or lower indent, or "end" at same indent.
          break if body.match?(/\A#{Regexp.escape(indent)}(def|class|module|end)\b/)
          if !body.lstrip.start_with?("#") && mutators.match?(body) && !blessed.match?(body)
            findings << [i + 1, "GET-shaped action ##{action} mutates state; use POST/PATCH/DELETE (RAILS_REQUEST_BOUNDARY)"]
            # One finding per action is enough signal.
            break
          end
          i += 1
        end
      else
        i += 1
      end
    end
    findings
  end

  # Rails persistence: external I/O belongs after_commit (or in a job enqueued
  # from after_commit). Flag before/after_save/create/update/destroy callbacks
  # whose body looks like mail, HTTP, or perform_later. Principle: RAILS_PERSISTENCE.
  Law.define("rails_after_commit_io", principle: "RAILS_PERSISTENCE", files: ["*.rb"]) do |text, path|
    next [] unless text.valid_encoding?
    rel = path.to_s.sub(%r{\A.*?/(MASTER|RAILS)/}, "")
    fixture = rel.include?("fixtures/laws/")
    next [] if rel.match?(%r{\A(test|spec)/}) && !fixture
    next [] if rel.match?(%r{db/(migrate|schema)})
    next [] unless text.match?(/after_(?:save|create|update|destroy|commit)|before_(?:save|create|update|destroy)/)

    # Callback macros that run inside the transaction (not after_commit).
    unsafe_cb = /\A\s*(before_validation|after_validation|before_save|after_save|before_create|after_create|before_update|after_update|before_destroy|after_destroy)\b/
    # after_commit is the safe home for side effects.
    safe_cb = /\A\s*after_commit\b/
    io_call = /\b(deliver(?:_now|_later)?|perform_later|perform_now|Net::HTTP|HTTParty|Faraday|RestClient|open_uri|URI\.open|HTTP\.(?:get|post|put|patch|delete)|request\(|Faraday\.|Excon\.|Typhoeus\.)\b|\.deliver\b/

    findings = []
    lines = text.each_line.to_a
    i = 0
    while i < lines.size
      line = lines[i]
      if safe_cb.match?(line)
        # Skip the after_commit block entirely (brace/do...end rough scan).
        i += 1
        if line.include?(" do") || line.rstrip.end_with?(" do") || lines[i]&.match?(/\A\s*(do|{)/)
          depth = 1
          while i < lines.size && depth > 0
            depth += lines[i].scan(/\bdo\b|\{/).size
            depth -= lines[i].scan(/\bend\b|\}/).size
            i += 1
          end
        end
        next
      end

      if (m = unsafe_cb.match?(line)) && (line.include?(" do") || line.rstrip.end_with?(" do") || (i + 1 < lines.size && lines[i + 1].match?(/\A\s*(do|{)/)))
        # Block form: scan body for I/O
        cb_name = line[/\b(before_\w+|after_\w+)/, 1]
        i += 1
        depth = 1
        while i < lines.size && depth > 0
          body = lines[i]
          if !body.lstrip.start_with?("#") && io_call.match?(body)
            findings << [i + 1, "#{cb_name} performs external I/O inside the transaction; move to after_commit or a job (RAILS_PERSISTENCE)"]
            # Continue scanning but only one finding per callback is enough
            # Mark and drain the block
            while i < lines.size && depth > 0
              depth += lines[i].scan(/\bdo\b|\{/).size
              depth -= lines[i].scan(/\bend\b|\}/).size
              i += 1
            end
            break
          end
          depth += body.scan(/\bdo\b|\{/).size
          depth -= body.scan(/\bend\b|\}/).size
          i += 1
        end
        next
      elsif unsafe_cb.match?(line) && line.include?(":")
        # Symbol form: after_create :send_mail — flag the registration line when
        # the method name looks like delivery/notification.
        if line.match?(/:\s*(send_|deliver_|notify_|mail_|email_|push_|webhook_|http_|request_)/) ||
           line.match?(/:\s*\w+(mail|email|notify|deliver|webhook)\w*/i)
          findings << [i + 1, "callback registers a side-effect method during the transaction; prefer after_commit (RAILS_PERSISTENCE)"]
        end
      end
      i += 1
    end
    findings.uniq
  end
end
