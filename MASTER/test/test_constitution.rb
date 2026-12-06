# frozen_string_literal: true

require "yaml"
require_relative "helper"

class TestConstitution < Minitest::Test
  PATH = File.expand_path("../constitution.yml", __dir__)

  def setup
    @yaml = YAML.load_file(PATH)
  end

  def source = @source ||= File.read(PATH, encoding: "UTF-8")

  def constitution = @constitution ||= Master::Constitution.load

  def assert_section_keys(name, keys)
    section = @yaml.fetch(name)
    keys.each { |key| assert section.key?(key), "missing #{name}.#{key}" }
  end

  def declared_ids
    sections = [@yaml.fetch("absolute"), @yaml.fetch("method"), *@yaml.fetch("principles").values.grep(Hash)]
    sections.flat_map(&:keys).grep(String).grep(/\A[A-Z]/)
  end

  def test_golden_law_is_preserve_first
    assert_equal "PRESERVE_FIRST", @yaml.dig("identity", "golden_law")
  end

  def test_status_vocabulary_is_closed
    assert_equal %w[PASS FAIL INCONCLUSIVE REFUSED], @yaml.dig("status", "values")
  end

  def test_absolute_section_contains_core_constraints
    assert_section_keys("absolute",
                        %w[PRESERVE_FIRST TRUTHFUL_STATUS ANTI_SIMULATION REFUSE_RATHER_THAN_INVENT NO_TRUNCATION])
  end

  def test_method_section_contains_core_practices
    assert_section_keys("method",
                        %w[DO_THE_WORK_NOW ONE_OWNER SMALLEST_EFFECTIVE_CHANGE EVIDENCE_BEFORE_CLAIM SCOPE_IS_CONTRACT])
  end

  def test_law_ids_are_upper_snake
    declared_ids.each { |id| assert_match(/\A[A-Z][A-Z0-9_]*\z/, id) }
  end

  def test_constitution_stays_small
    lines = source.lines.count
    assert lines <= 600, "constitution.yml is #{lines} lines; minimal target is ≤ 600"
  end

  def test_no_machinery_leakage
    refute_match(/detector_ids|law_catalogue|mechanical:|autofix:|LifecycleJournal|hash-chained/, source)
  end

  def test_identity_name
    assert_equal "MASTER", @yaml.dig("identity", "name")
  end

  def test_no_truncation_distinguishes_evidence_from_views
    statement = @yaml.dig("absolute", "NO_TRUNCATION", "statement").to_s
    assert_match(/evidence/i, statement)
    assert_match(/view|list|bound|explicit/i, statement)
  end

  def test_default_system_prompt_is_constitution_only
    prompt = constitution.system_prompt
    assert prompt.start_with?(constitution.text)
    refute_includes prompt, "LAW CORPUS (governing)"
  end

  def test_full_system_prompt_includes_law_corpus_when_present
    prompt = constitution.system_prompt(full: true)
    assert prompt.start_with?(constitution.text)
    assert_includes(prompt, "LAW CORPUS (governing)") if constitution.laws_path
  end
end
