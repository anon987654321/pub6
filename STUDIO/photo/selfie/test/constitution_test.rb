# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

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
end
