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

  def test_golden_law_is_preserve_first
    assert_equal "PRESERVE_FIRST", @c.dig("identity", "golden_law")
  end

  def test_status_vocabulary_is_closed
    values = @c.dig("status", "values")
    assert_equal %w[PASS FAIL INCONCLUSIVE REFUSED], values
  end

  def test_absolute_section_contains_core_constraints
    absolute = @c.fetch("absolute")
    %w[PRESERVE_FIRST TRUTHFUL_STATUS ANTI_SIMULATION REFUSE_RATHER_THAN_INVENT NO_TRUNCATION].each do |key|
      assert absolute.key?(key), "missing absolute.#{key}"
    end
  end

  def test_method_section_contains_core_practices
    method = @c.fetch("method")
    %w[DO_THE_WORK_NOW ONE_OWNER SMALLEST_EFFECTIVE_CHANGE EVIDENCE_BEFORE_CLAIM SCOPE_IS_CONTRACT].each do |key|
      assert method.key?(key), "missing method.#{key}"
    end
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

  def test_constitution_stays_small
    lines = @text.lines.count
    assert lines <= 600, "constitution.yml is #{lines} lines; minimal target is ≤ 600"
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
    assert prompt.start_with?(Master::Constitution.load.text)
    refute_includes prompt, "LAW CORPUS (governing)"
  end

  def test_full_system_prompt_includes_law_corpus_when_present
    prompt = Master::Constitution.load.system_prompt(full: true)
    assert prompt.start_with?(Master::Constitution.load.text)
    path = Master::Constitution.load.laws_path
    assert_includes(prompt, "LAW CORPUS (governing)") if path
  end
end
