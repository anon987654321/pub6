# frozen_string_literal: true

require_relative "helper"

class TestLawLookup < Minitest::Test
  def setup
    @constitution = Master::Constitution.load
  end

  def test_complete_reference_index_preserves_all_entries
    source = @constitution.reference_source
    expected = @constitution.data.fetch("elaborations")
    entries = @constitution.reference_entries
    assert_equal expected.keys.sort, entries.keys.sort
    entries.each do |id, block|
      assert_includes source, block
      assert_equal expected.fetch(id), YAML.safe_load(block, permitted_classes: [Date]).fetch(id)
    end
    assert_empty expected.keys - @constitution.law_ids, "the corpus names only current laws"
  end

  def test_projection_drift_cannot_change_governing_laws
    read = File.method(:read)
    File.stub(:read, ->(path, **options) { File.basename(path) == "laws.yml" ? flunk("projection used as law") : read.call(path, **options) }) do
      assert_equal @constitution.snapshot_digest, Master::Constitution.load.snapshot_digest
    end
  end

  def test_lookup_joins_constitution_and_full_statement
    result = @constitution.lookup_law("DMESG_TRANSCRIPT")
    assert_includes result, @constitution.law_excerpt("DMESG_TRANSCRIPT")
    assert_includes result, @constitution.reference_entries.fetch("DMESG_TRANSCRIPT")
    assert_includes result, "Constitution elaboration: full statement"
    refute_includes @constitution.lookup_law("SHARED_MAIN"), "full statement"
    assert_raises(ArgumentError) { @constitution.lookup_law("NONEXISTENT_LAW") }
  end

  def test_corpus_rejects_retired_laws
    invalid = @constitution.text + "\n  RETIRED_LAW:\n    statement: gone\n"
    error = assert_raises(ArgumentError) { Master::Constitution.new(invalid).validate_references! }
    assert_includes error.message, "RETIRED_LAW"
  end

  def test_search_is_complete_literal_and_has_no_implicit_limit
    term = "typography"
    expected = @constitution.law_ids.select do |id|
      id.downcase.include?(term) || @constitution.lookup_law(id).downcase.include?(term)
    end
    assert_equal expected, @constitution.search_laws("TYPOGRAPHY")
    assert_includes expected, "BRINGHURST"
    assert_raises(ArgumentError) { @constitution.search_laws(" ") }
  end

  # Two laws with the same statement are one law with two ids: a reviewer
  # cannot tell which applies, and a detector can cite either. The corpus is
  # also required to carry a real statement, not a heading.
  def test_law_statements_are_distinct_and_substantial
    statements = @constitution.law_ids.to_h do |id|
      [id, @constitution.lookup_law(id).downcase.gsub(/\s+/, " ").strip]
    end
    duplicates = statements.group_by(&:last).select { |_, rows| rows.size > 1 }
    assert_empty duplicates, "laws share a statement: #{duplicates.values.map { |rows| rows.map(&:first) }.inspect}"
    statements.each do |id, text|
      assert_operator text.length, :>, 40, "#{id} must state a rule, not a heading"
    end
  end

  def test_audit_accounts_for_every_law_and_detector
    audit = @constitution.law_audit
    assert_equal @constitution.law_ids, audit.keys
    assert audit.fetch("PRESERVE_FIRST").fetch(:depth)
    refute audit.fetch("MAIN_PUBLICATION_AUTHORITY").fetch(:depth)
    assert_includes audit.fetch("MAIN_PUBLICATION_AUTHORITY").fetch(:evidence), "human"
    assert_includes audit.fetch("STRUCTURE").fetch(:detectors), "html_img_alt"
    assert_empty audit.fetch("PRESERVE_FIRST").fetch(:detectors)
    assert_equal Master::Law.all.map(&:id).sort, audit.values.flat_map { |row| row.fetch(:detectors) }.sort
  end

  def test_related_laws_reuse_the_validated_reference_index
    constitution = Master::Constitution.load
    expected = constitution.related_laws("BRINGHURST")
    YAML.stub(:safe_load, ->(*) { flunk "reparsed an indexed corpus" }) do
      assert_equal expected, constitution.related_laws("BRINGHURST")
      assert_equal "BRINGHURST", constitution.related_laws("NO_FAUX_TYPE").fetch(:parent)
    end
    fresh = Master::Constitution.new(constitution.text)
    fresh.stub(:reference_source, "statements:\n  RETIRED_LAW:\n    statement: gone\n") do
      error = assert_raises(ArgumentError) { fresh.related_laws("BRINGHURST") }
      assert_includes error.message, "RETIRED_LAW"
    end
  end

  def test_related_laws_follow_explicit_parent_links
    assert_includes @constitution.related_laws("BRINGHURST").fetch(:children), "NO_FAUX_TYPE"
    assert_equal "BRINGHURST", @constitution.related_laws("NO_FAUX_TYPE").fetch(:parent)
    assert_raises(ArgumentError) { @constitution.related_laws("NONEXISTENT_LAW") }
  end

  def test_evidence_guide_covers_every_current_law
    guide = @constitution.evidence_guide
    assert_equal @constitution.law_ids.sort, guide.keys.sort
    guide.each_value do |row|
      refute_empty row.fetch("criterion")
      refute_empty row.fetch("types")
      assert_empty row.fetch("types") - %w[mechanical semantic perceptual human]
    end
    assert_includes guide.fetch("REACH").fetch("types"), "perceptual"
    assert_includes guide.fetch("MAIN_PUBLICATION_AUTHORITY").fetch("types"), "human"
  end

  def test_review_seeds_follow_priority_without_inventing_applicability
    seeds = @constitution.review_seeds(
      "source.rb" => %w[NO_TRUNCATION PRESERVE_FIRST NO_TRUNCATION UNKNOWN_LAW],
      "unknown" => %w[NO_TRUNCATION PRESERVE_FIRST]
    )
    assert_equal %w[PRESERVE_FIRST NO_TRUNCATION], seeds.fetch("unknown")
    hints = seeds.fetch("source.rb")
    assert_equal @constitution.law_ids & hints, hints
    assert_equal "PRESERVE_FIRST", hints.first
    assert_includes hints, "STRUNK_WHITE"
    refute_includes hints, "UNKNOWN_LAW"
    assert_equal hints.uniq, hints
  end

  def test_cli_law_views_inherit_constitution_order
    output = StringIO.new
    cli = Master::CLI.new(io: output, root: Master::ROOT, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(["law"])
    assert_equal @constitution.law_ids, output.string.lines.map(&:strip)
    output.truncate(0)
    output.rewind
    assert_equal 0, cli.dispatch(["law", "--evidence"])
    assert_equal @constitution.law_ids, output.string.lines.map { |line| line.split(": ", 3).fetch(1) }
    assert_includes @constitution.indexed_prompt, "Law IDs: #{@constitution.law_ids.join(', ')}"
  end

  def test_cli_reads_without_model_and_rejects_unknown_id
    output = StringIO.new
    cli = Master::CLI.new(io: output, root: Master::ROOT, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(["law", "PRESERVE_FIRST"])
    assert_includes output.string, @constitution.law_excerpt("PRESERVE_FIRST")
    assert_equal 2, cli.dispatch(["law", "NONEXISTENT_LAW"])
    assert_includes output.string, "INCONCLUSIVE"
  end
end
