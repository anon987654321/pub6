# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require_relative "../constitution_check"

# STUDIO/photo/constitution.yml names its owners; this keeps those names true.
class PhotoConstitutionTest < Minitest::Test
  PHOTO = File.expand_path("../..", __dir__)
  LAW = YAML.safe_load_file(File.join(PHOTO, "constitution.yml"), permitted_classes: [], aliases: false)

  def test_every_named_owner_is_a_real_file
    owners = LAW.fetch("owners")
    refute_empty owners
    owners.each { |role, path| assert File.file?(File.join(PHOTO, path)), "#{role}: #{path} is named and absent" }
  end

  def test_evidence_and_review_are_stated
    assert_equal %w[inspection lettering likeness receipts], LAW.fetch("evidence").keys.sort
    assert_equal %w[consent operator_decision questions], LAW.fetch("review").keys.sort
  end

  Check = Studio::Lora::ConstitutionCheck

  def test_every_series_prompt_keeps_to_flux_prompting
    assert_empty Check.audit.map { |f| [f.source, f.rule, f.text] }
  end

  def test_the_check_catches_each_kind_of_break
    bad = "A professional photo of a selfie, 8k, shot on Kodak Portra, no blur."
    rules = Check.prompt_findings(bad).map(&:rule).uniq.sort
    assert_equal %w[avoid_tags camera positive_only skin], rules
  end

  def test_a_clean_prompt_passes
    assert_empty Check.prompt_findings("A woman laughing in a garden, sharp focus throughout, shot on a Leica M11, 35mm.")
  end
end
