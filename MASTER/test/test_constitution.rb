# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require_relative "../lib/master"

class TestConstitution < Minitest::Test
  def setup
    @path = File.expand_path("../constitution.yml", __dir__)
    @c = YAML.load_file(@path)
    @text = File.read(@path, encoding: "UTF-8")
  end

  def test_digest_is_a_complete_index_not_a_second_constitution
    constitution = Master::Constitution.load
    digest = constitution.digest_text
    assert_equal constitution.law_ids, digest.scan(/^- ([A-Z][A-Z0-9_]+): /).flatten
    assert_includes digest, "bounded view, not a system prompt"
    assert_includes digest, constitution.snapshot_digest
    assert_includes digest, constitution.source_blob
    assert_empty constitution.law_ids & Master::Constitution::FOREIGN_ID_NAMESPACES
  end

  def test_evidence_review_order_follows_governing_law_order
    constitution = Master::Constitution.load
    assert_equal constitution.law_ids, constitution.evidence_guide.keys
    assert_equal constitution.data.fetch("identity").fetch("golden_law"), constitution.data.fetch("absolute").keys.first
  end

  def test_brevity_and_clarity_apply_to_every_medium
    constitution = Master::Constitution.load
    assert_includes constitution.data.fetch("method").fetch("MINIMUM_EXPRESSION"), "Brevity and clarity govern every artifact."
    assert_includes Master::Fix::EXHAUSTIVE, "brevity and clarity"
    assert_includes Master::Fix::COSMETIC, "brevity and clarity"
    assert_includes constitution.data.fetch("principles").fetch("prose").keys, "STRUNK_WHITE"
  end

  def test_header_version_matches_the_version_field
    assert_equal(
      "# MASTER Constitution v#{@c.fetch("version")}",
      @text.lines.first.chomp,
      "the header comment and the version field must move together"
    )
  end

  def test_structural_elegance_is_governing_and_propagated
    constitution = Master::Constitution.load
    assert_includes constitution.law_ids, "STRUCTURAL_ELEGANCE"
    assert_equal %w[mechanical semantic], constitution.evidence_guide.fetch("STRUCTURAL_ELEGANCE").fetch("types")
    Master::Constitution::ENTRY_PATHS.each do |path|
      assert_includes constitution.agent_contract(path), "Every file, directory, namespace"
    end
  end

  def test_editorial_review_and_spoken_view
    constitution = Master::Constitution.load
    assert_equal "STRUNK_WHITE", @c.dig("principles", "prose").keys.first
    assert_equal "BRINGHURST", @c.dig("principles", "typography").keys.first
    assert_operator @c.dig("principles", "code").keys.index("SOLID"), :<,
                    @c.dig("principles", "code").keys.index("RUBY_IDIOMS")
    %w[settings.yml source.rb README.md].each do |path|
      assert_includes constitution.review_seeds(path => []).fetch(path), "STRUNK_WHITE"
    end
    assert_includes Master::Fix::EXHAUSTIVE, "even without detector findings"
    assert_includes Master::Fix::EXHAUSTIVE, "natural"
    assert @c.fetch("fix").fetch("loop").any? { |step| step.include?("finish with a cosmetic review") }
    assert_includes Master::Fix::COSMETIC, "evidence-gap: LAW_ID missing proof"
    spoken = constitution.spoken_text
    assert_spoken_text(spoken)
    assert_spoken_cli(constitution, spoken)
  end

  def assert_spoken_text(spoken)
    assert_includes spoken, "Preserve behaviour, data, contracts and operator intent."
    assert_includes spoken, "Strunk and White."
    assert_includes spoken, "Give each unit one reason to change."
    assert_includes spoken, "Never run repairs, repository scans, tests, dependency installation, compilation, AI inference or creative processing on vm23."
    refute_match(%r{https?://}, spoken)
    refute_match(/\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b/, spoken)
    refute_includes spoken, "require_evidence:"
    refute_includes spoken, "LAW CORPUS (governing)"
  end

  def assert_spoken_cli(constitution, spoken)
    output = StringIO.new
    cli = Master::CLI.new(io: output, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(["prompt", "--spoken"])
    assert_equal spoken, output.string
    assert_equal 2, cli.dispatch(["prompt", "--spoken", "--full"])
    output.truncate(0)
    output.rewind
    assert_equal 0, cli.dispatch(["prompt", "--spoken", "principles.prose"])
    assert_equal constitution.spoken_text("principles.prose"), output.string
    assert_includes output.string, "Strunk and White."
    refute_includes output.string, "Production resource stewardship."
    assert_operator output.string.bytesize, :<, Master::Voice::MAX_SPEECH_BYTES
    assert_equal 2, cli.dispatch(["prompt", "--spoken", "nonexistent"])
  end

  def test_spoken_projection_preserves_qualifications_and_reference_boundaries
    source = spoken_fixture
    constitution = Master::Constitution.new(source)
    spoken = constitution.spoken_text
    assert_includes spoken, "Do not repeat yourself and Keep it simple."
    assert_includes spoken, "Preserve not just the outcome, but the evidence."
    assert_includes spoken, "OpenSSL::OPENSSL underscore LIBRARY underscore VERSION."
    assert_includes spoken, "See the linked reference. Follow the next rule."
    assert_includes spoken, "Test.\nCheck the complete source."
    refute_includes spoken, "Statement.\n"
    refute_match(%r{https?://}, spoken)
    assert_equal source, constitution.text
    assert_includes constitution.spoken_text("absolute.SAMPLE"), "Check the complete source."
    assert_raises(KeyError) { constitution.spoken_text("") }
    assert_raises(KeyError) { constitution.spoken_text("absolute.") }
    assert_raises(KeyError) { constitution.spoken_text("craft_sources.references.example.url") }
  end

  def spoken_fixture
    <<~YAML
      absolute:
        SAMPLE:
          statement: >-
            Prefer DRY and KISS. Preserve not just the outcome, but the evidence.
            Verify OpenSSL::OPENSSL_LIBRARY_VERSION. See https://example.org/guide.
            Follow the next rule.
          test: Check the complete source.
      craft_sources:
        references:
          example:
            work: Example reference
            url: https://example.org/guide
    YAML
  end

  def test_particle_identity_is_governing_and_requires_rendered_evidence
    constitution = Master::Constitution.load
    id = "PARTICLE_IDENTITY"
    assert_includes constitution.lookup_law(id), "pixel-aligned stipple"
    assert_includes constitution.lookup_law(id), "Actual system activity takes precedence"
    assert_includes constitution.system_prompt, id
    assert_includes constitution.review_seeds("RAILS/master/particles.js" => []).fetch("RAILS/master/particles.js"), id
    assert_includes constitution.evidence_guide.fetch(id).fetch("types"), "perceptual"
    assert_includes @c.dig("craft_sources", "references", "reinisch", "laws"), id
  end

  def test_review_groups_follow_the_constitution
    constitution = Master::Constitution.load
    assert_equal %w[prose typography design usability accessibility], constitution.review_groups("site.html")
    assert_equal %w[code robustness prose], constitution.review_groups("lib/example.rb")

    changed = @text.sub("    - typography\n    - design", "    - design\n    - typography")
    assert_equal %w[prose design typography usability accessibility],
                 Master::Constitution.new(changed).review_groups("site.html")
  end

  def test_applicability_rejects_folded_unknown_duplicate_and_missing_groups
    ["      - design", "    - unknown", "    - typography", ""].each do |replacement|
      source = @text.sub("    - design\n", "#{replacement}\n")
      error = assert_raises(ArgumentError) { Master::Constitution.new(source).validate_references! }
      assert_includes error.message, "applicability"
    end
  end

  def test_review_seeds_use_canonical_groups_and_keep_unknown_artifacts_open
    constitution = Master::Constitution.load
    seeds = constitution.review_seeds("a.rb" => [], "site.html" => [], "README.md" => [],
                                      "OPENBSD/mirror/etc/pf.conf" => [], "unknown" => ["PRESERVE_FIRST"])
    assert_includes seeds.fetch("a.rb"), "RUBY_IDIOMS"
    refute_includes seeds.fetch("a.rb"), "RAILS_REQUEST_BOUNDARY"
    refute_includes seeds.fetch("a.rb"), "OPENBSD"
    assert_includes seeds.fetch("site.html"), "REACH"
    assert_includes seeds.fetch("site.html"), "BRINGHURST"
    assert_includes seeds.fetch("README.md"), "STRUNK_WHITE"
    assert_includes seeds.fetch("OPENBSD/mirror/etc/pf.conf"), "OPENBSD"
    assert_equal ["PRESERVE_FIRST"], seeds.fetch("unknown")
    assert_empty seeds.values.flatten.uniq - constitution.law_ids
  end

  def test_indexed_inventory_rejects_stale_or_incomplete_retrieval_receipts
    constitution = Master::Constitution.load
    id = "PRESERVE_FIRST"
    content = constitution.lookup_law(id)
    valid = Master::Receipt.new(tool: "law", target: id, ok: true, output: content,
                                before: constitution.snapshot_digest, after: Digest::SHA256.hexdigest(content))
    stale = valid.dup
    stale.before = Master::Constitution.new(constitution.text + "\n# changed spine").snapshot_digest
    corrupt = valid.dup
    corrupt.output = "incomplete"
    invalid = [stale, corrupt]
    assert_empty constitution.law_retrieval_ids(invalid)
    assert_equal [id], constitution.law_retrieval_ids(invalid + [valid, valid])
    assert_empty constitution.indexed_coverage(retrieved: invalid, returned: [valid]).fetch(:returned_ids)
  end

  def test_law_changes_track_authority_moves_and_changed_statements
    before = Master::Constitution.new(<<~YAML)
      absolute: {A: same, B: old, D: removed}
      method: {}
      principles: {}
    YAML
    after = Master::Constitution.new(<<~YAML)
      absolute: {B: new, C: added}
      method: {A: same}
      principles: {}
    YAML
    assert_equal [
      { location: "absolute.A", state: "removed" },
      { location: "absolute.B", state: "changed" },
      { location: "absolute.C", state: "added" },
      { location: "absolute.D", state: "removed" },
      { location: "method.A", state: "added" }
    ], after.changes_from(before)
    assert_empty before.changes_from(before)
    assert_empty Master::Constitution.new(before.text + "\n# comment\n").changes_from(before)
  end

  def test_prompt_and_excerpt_are_immutable_snapshot_values
    constitution = Master::Constitution.load
    full = constitution.system_prompt(full: true)
    assert_same full, constitution.system_prompt(full: true)
    assert full.frozen?
    excerpt = constitution.law_excerpt("SEAMLESS_INTEGRATION")
    assert_same excerpt, constitution.law_excerpt("SEAMLESS_INTEGRATION")
    assert excerpt.frozen?
    refute_same full, constitution.system_prompt(full: false)
    fresh = Master::Constitution.load
    assert_equal full, fresh.system_prompt(full: true)
    refute_same full, fresh.system_prompt(full: true)
  end

  def test_native_agent_contracts_match_the_canonical_source
    constitution = Master::Constitution.load
    root = File.expand_path("../..", __dir__)
    errors = constitution.contract_errors(read: ->(path) do
      file = File.join(root, path)
      File.file?(file) ? File.read(file, encoding: "UTF-8") : nil
    end)
    assert_empty errors
    Master::Constitution::ENTRY_PATHS.each do |path|
      text = File.read(File.join(root, path))
      %w[RUBY_FIRST STRICT_SHELL STRUNK_WHITE MAIN_PUBLICATION_AUTHORITY TRANSITIVE_ADHERENCE MEASURED_REFINEMENT].each do |law|
        assert_includes text, law, path
      end
      assert_includes text, constitution.source_blob
      assert_includes text, constitution.snapshot_digest
      %w[SANDBOX_BOOTSTRAP LIBRESSL_FIRST VIPS_FIRST SEAMLESS_INTEGRATION].each { |law| assert_includes text, law }
      refute_includes text, "MASTER/data/soul.yml"
    end
  end

  def test_unpadded_diagnostics_are_governing_at_every_entry
    constitution = Master::Constitution.load
    rule = constitution.law_excerpt("DMESG_TRANSCRIPT")
    assert_includes rule, "colon, one space"
    assert_includes rule, "Never pad labels or values into columns"
    assert_includes rule, "verbatim command output"
    Master::Constitution::ENTRY_PATHS.each do |path|
      assert_includes constitution.agent_contract(path), rule
    end
  end

  def test_every_absolute_law_is_named_at_entry
    constitution = Master::Constitution.load
    assert_empty constitution.data.fetch("absolute").keys - Master::Constitution::ENTRY_LAWS
  end

  def test_contract_drift_is_detected
    constitution = Master::Constitution.load
    errors = constitution.contract_errors(read: ->(path) { constitution.agent_contract(path) + "drift" })
    assert_includes errors, "MASTER/QWEN.md"
    assert_includes errors, "MASTER/CLAUDE.md"
  end

  def test_glm_card_preserves_operator_recovery_notes
    constitution = Master::Constitution.load
    with_note = constitution.agent_contract(
      "MASTER/GLM.md",
      existing: "oldprefix\n<!-- MASTER generated: end -->\n\n# Sandbox toolchain rebuilds\n"
    )
    assert_includes with_note, "# Sandbox toolchain rebuilds"
    refute_includes with_note, "oldprefix"
  end

  def test_non_excerpt_source_changes_invalidate_projections
    current = Master::Constitution.load
    newer = Master::Constitution.new(current.text + "\n# source revision changed\n")
    errors = newer.contract_errors(read: ->(path) { current.agent_contract(path) })
    assert_equal Master::Constitution::ENTRY_PATHS, errors
  end

  def test_photographic_and_motion_lineages_are_active
    constitution = Master::Constitution.load
    %w[AVEDON PHOTOGRAPHIC_RESTRAINT EDITORIAL_SELECTION REINISCH PARTICLE_IDENTITY PHOTOGRAPHIC_OBSERVATION].each do |id|
      assert_includes constitution.law_ids, id
    end
    %w[avedon reinisch penn lindbergh leiter cartier_bresson karsh cameron moriyama parks].each do |source|
      assert @c.fetch("craft_sources").fetch("references").key?(source)
    end
  end

  def test_reference_audit_rejects_unknown_citation_and_prose_reference
    citation = @text.sub("laws: [STRUNK_WHITE, PROSE_USAGE, PROSE_COMPOSITION]",
                         "laws: [STRUNK_WHITE, PROSE_USAGE, PROSE_COMPOSITION, NOT_A_LAW]")
    error = assert_raises(ArgumentError) { Master::Constitution.new(citation).validate_references! }
    assert_includes error.message, "unknown law referenced: NOT_A_LAW"

    prose = @text + "\n# comment with NOT_A_LAW\n"
    Master::Constitution.new(prose).validate_references!
    prose = @text.sub("under SEAMLESS_INTEGRATION", "under SEAMLESS_INTEGRATIONX")
    error = assert_raises(ArgumentError) { Master::Constitution.new(prose).validate_references! }
    assert_includes error.message, "SEAMLESS_INTEGRATIONX"
  end

  def test_reference_audit_rejects_unknown_corpus_parent
    constitution = Master::Constitution.new(@text)
    source = constitution.reference_source
    broken = source.sub(/parent: [A-Z][A-Z0-9_]*/, "parent: NOT_A_LAW")
    refute_equal source, broken
    constitution.define_singleton_method(:reference_source) { broken }
    error = assert_raises(ArgumentError) { constitution.validate_references! }
    assert_includes error.message, "unknown corpus parent: NOT_A_LAW"
  end

  def test_main_publication_authority_allows_eight_families_and_kilo_route_on_all_tiers
    statement = Master::Constitution.load.data.fetch("absolute").fetch("MAIN_PUBLICATION_AUTHORITY").fetch("statement")
    assert_includes statement, "Work in the existing checkout and publish to main only."
    assert_includes statement, "Do not create feature branches"
    assert_includes statement, "eight model families and the explicit gateway route"
    assert_includes statement, "The exact Kilo gateway route kilo-auto/free is also authorized to publish"
    assert_includes statement, "when its route identity is authenticated"
    assert_includes statement, "does not authorize other Kilo routes"
    assert_includes statement, "GPT (OpenAI), Claude (Anthropic), Grok (xAI), GLM (Zhipu),"
    assert_includes statement, "Nemotron (NVIDIA), DeepSeek, Kimi (Moonshot) and Qwen (Alibaba)."
    assert_includes statement, "All eight may publish on free or paid tiers"
    refute_includes statement, "non-free"
    assert_includes statement, "Every other unlisted or unidentified family must stop and report"
    assert_includes statement, "Verify every model's identity"
    assert_includes statement, "trusted runtime or authenticated integration metadata"
    assert_includes statement, "No force pushes."
  end

  def test_golden_law_is_preserve_first
    assert_equal "PRESERVE_FIRST", @c.dig("identity", "golden_law")
  end

  def test_status_vocabulary_is_closed
    values = @c.dig("status", "values")
    assert_equal %w[PASS FAIL INCONCLUSIVE REFUSED], values
  end

  def test_absolute_section_contains_core_constraints
    absolute = @c.fetch("absolute")
    %w[PRESERVE_FIRST TRUTHFUL_STATUS ANTI_SIMULATION REFUSE_RATHER_THAN_INVENT NO_TRUNCATION PRODUCTION_RESOURCE_STEWARDSHIP].each do |key|
      assert absolute.key?(key), "missing absolute.#{key}"
    end
  end

  def test_method_section_contains_core_practices
    method = @c.fetch("method")
    %w[DO_THE_WORK_NOW ONE_OWNER SHARED_MAIN FOREIGN_WORK SCOPE_IS_CONTRACT].each do |key|
      assert method.key?(key), "missing method.#{key}"
    end
  end

  def test_law_ids_preserve_order_and_ignore_metadata
    constitution = Master::Constitution.new(<<~YAML)
      absolute:
        A: first
        lower: metadata
        42: numeric
      method:
        B_2: second
      principles:
        order: [C]
        craft:
          C: third
    YAML
    assert_equal %w[A B_2 C], constitution.law_ids
  end

  def test_duplicate_mapping_keys_and_law_ids_are_rejected
    duplicate_key = assert_raises(ArgumentError) do
      Master::Constitution.new("absolute: {A: first, 'A': second}")
    end
    assert_includes duplicate_key.message, "duplicate YAML key: A"

    duplicate_id = assert_raises(ArgumentError) do
      Master::Constitution.new("absolute: {A: first}\nprinciples: {craft: {A: second}}")
    end
    assert_includes duplicate_id.message, "duplicate law IDs: A"
  end

  def test_lookup_uses_the_governing_definition_and_preserves_the_excerpt
    constitution = Master::Constitution.new(<<~YAML)
      metadata:
        A: incidental
      absolute:
        A:
          statement: governs
        B: next
    YAML
    assert_equal "A:\n  statement: governs", constitution.law_excerpt("A")
  end

  def test_corpus_only_changes_invalidate_projections
    current = Master::Constitution.load
    newer = Master::Constitution.new(current.text + "\n# elaboration revision changed\n")
    refute_equal current.source_blob, newer.source_blob
    errors = newer.contract_errors(read: ->(path) { current.agent_contract(path) })
    assert_equal Master::Constitution::ENTRY_PATHS, errors
  end

  def test_law_ids_are_upper_snake
    @c.fetch("absolute").each_key { |k| assert_match(/\A[A-Z][A-Z0-9_]*\z/, k) }
    @c.fetch("method").each_key { |k| assert_match(/\A[A-Z][A-Z0-9_]*\z/, k) }
    @c.fetch("principles").each_value do |group|
      next unless group.is_a?(Hash)

      group.each_key do |k|
        next unless k.is_a?(String) && k.match?(/\A[A-Z]/)

        assert_match(/\A[A-Z][A-Z0-9_]*\z/, k)
      end
    end
  end

  def test_constitution_size_is_advisory
    assert_includes @c.fetch("method").fetch("SEAMLESS_INTEGRATION"), "advisory"
    warn "craft0: constitution #{@text.lines.count} lines (advisory)"
  end

  def test_no_machinery_leakage
    refute_match(/detector_ids|law_catalogue|mechanical:|autofix:|LifecycleJournal|hash-chained/, @text)
  end

  def test_identity_name
    assert_equal "MASTER", @c.dig("identity", "name")
  end

  def test_no_truncation_distinguishes_evidence_from_views
    statement = @c.dig("absolute", "NO_TRUNCATION", "statement").to_s
    assert_match(/evidence/i, statement)
    assert_match(/view|list|bound|explicit/i, statement)
  end

  def test_default_system_prompt_is_constitution_only
    prompt = Master::Constitution.load.system_prompt
    assert prompt.start_with?(Master::Constitution.load.spine_text)
    refute_includes prompt, "\nelaborations:\n"
  end

  def test_full_system_prompt_includes_law_corpus_when_present
    prompt = Master::Constitution.load.system_prompt(full: true)
    assert prompt.start_with?(Master::Constitution.load.text)
    assert_includes prompt, "\nelaborations:\n"
    refute_includes prompt, "# Generated from constitution.yml."
    assert_equal 1, prompt.scan(/^elaborations:$/).size
  end

  def test_craft_sources_reference_existing_laws
    constitution = Master::Constitution.load
    sources = @c.fetch("craft_sources")
    assert_match(/thematic/, sources.fetch("coverage"))
    assert_equal "thematic_synthesis", sources.fetch("evidence_class")
    output = StringIO.new
    cli = Master::CLI.new(io: output, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(%w[law --sources])
    assert JSON.parse(output.string).values.all? { |entry| entry["evidence_class"] == "thematic_synthesis" }
    references = sources.fetch("references")
    %w[ruby_style rails_style rails_guides clean_code refactoring elements_style
       elements_typographic_style poodr grid_systems everyday_things wcag].each do |key|
      assert references.key?(key), "missing craft source #{key}"
    end
    references.each do |key, entry|
      refute_empty entry.fetch("work"), key
      refute_empty entry.fetch("laws"), key
      entry.fetch("laws").each { |law| assert_includes constitution.law_ids, law, key }
    end
  end

  def test_repair_prompt_includes_craft_review_and_evidence
    assert_includes Master::Fix::EXHAUSTIVE, "craft_sources"
    assert_includes Master::Fix::EXHAUSTIVE, "stylistic preference"
    %w[ABSORB COLLAPSE INLINE GENERALIZE SPECIALIZE DISTILL RECOMPOSE].each do |name|
      assert_includes @c.dig("principles", "transformations", "order"), name
    end
    prompt = Master::Constitution.load.system_prompt(full: true)
    %w[RUBY_IDIOMS RAILS_REQUEST_BOUNDARY REFACTORING_PROOF OPTICAL_TYPESETTING
       INTERACTION_MODEL RESPONSIBLE_DESIGN].each { |law| assert_includes prompt, law }
  end

  def test_load_records_last_snapshot
    Master::Constitution.reload_history.clear
    snapshot = Master::Constitution.load
    assert_equal snapshot, Master::Constitution.last
    assert_equal snapshot.digest, Master::Constitution.last.digest
  end

  def test_reload_records_reason_root_and_changed_paths
    Master::Constitution.reload_history.clear
    path = File.expand_path("../constitution.yml", __dir__)
    reloaded = Master::Constitution.reload(path, reason: "diagnostic test")
    event = Master::Constitution.reload_history.last
    assert_equal "diagnostic test", event[:reason]
    assert_equal File.realpath(path), event[:root]
    assert event[:changed_paths].is_a?(Array)
    assert_equal reloaded, Master::Constitution.last
  end

  def test_reload_requires_a_reason
    Master::Constitution.reload_history.clear
    path = File.expand_path("../constitution.yml", __dir__)
    assert_raises(ArgumentError) { Master::Constitution.reload(path, reason: "") }
    assert_empty Master::Constitution.reload_history
  end

  def test_reload_changes_detect_altered_locations
    Master::Constitution.reload_history.clear
    path = File.expand_path("../constitution.yml", __dir__)
    first = Master::Constitution.load(path)
    # Reloading the same file yields no changed paths
    Master::Constitution.reload(path, reason: "same file")
    assert_empty Master::Constitution.reload_history.last[:changed_paths]
  end

  def test_contradiction_candidates_flag_polarity_flips_in_laws_and_elaborations
    base = Master::Constitution.new(polarity_fixture)
    after = Master::Constitution.new(
      polarity_fixture.sub("must never publish", "must always publish")
                      .sub("refuses every unreviewed byte", "requires every unreviewed byte")
    )
    candidates = after.contradiction_candidates(base)

    law = candidates.find { |row| row.fetch(:kind) == "law" }
    assert law, "a flipped law statement must be reported"
    assert_equal "absolute.FIXTURE_LAW", law.fetch(:location)
    assert_match(/never.*became.*always/, law.fetch(:flip))

    elaboration = candidates.find { |row| row.fetch(:kind) == "elaboration" }
    assert elaboration, "a flipped elaboration must be reported"
    assert_equal "elaborations.FIXTURE_LAW", elaboration.fetch(:location)
    assert_match(/refuse.*became.*require/, elaboration.fetch(:flip))
  end

  def test_contradiction_candidates_stay_silent_on_ordinary_wording_edits
    base = Master::Constitution.new(polarity_fixture)
    after = Master::Constitution.new(
      polarity_fixture.sub("publish an unreviewed byte", "publish one unreviewed byte")
                      .sub("records the refusal", "records each refusal")
    )
    assert_empty after.contradiction_candidates(base),
                 "a wording edit that keeps polarity is not a contradiction"
  end

  private

  def polarity_fixture
    <<~YAML
      schema: 1
      version: "1.6.19"
      absolute:
        FIXTURE_LAW:
          statement: >-
            The agent must never publish an unreviewed byte to main.
      elaborations:
        FIXTURE_LAW:
          statement: >-
            Before publication the agent refuses every unreviewed byte and records the refusal.
    YAML
  end
end
