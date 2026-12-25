# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"

begin
  require_relative "../verify"
rescue LoadError => error
  warn "skipping postpro verify tests: #{error.message}"
  return
end

# The reproducibility claim in every grade sidecar needs a check behind it.
# These pin the verdict mapping and the version digest contract; the replay
# itself runs postpro and is exercised on the operator's machine.
# Load the receipt owner without booting the image pipeline or downloading models.
POSTPRO_ENTRY = Postpro::Verify::ENTRY unless defined?(POSTPRO_ENTRY)
POSTPRO_DIR = Postpro::Verify::DIR unless defined?(POSTPRO_DIR)
require_relative "../lib/pipeline"

class TestPostproVerify < Minitest::Test
  Verify = Postpro::Verify

  def test_sidecar_preserves_foreign_fields_and_replaces_only_its_grade
    Dir.mktmpdir do |dir|
      output = File.join(dir, "frame.png")
      path = "#{output}.json"
      File.write(path, JSON.generate("schema" => "generator.v1", "seed" => 42))
      data = { "schema" => "postpro.grade.v2", "preset" => "house" }
      assert_equal data, write_sidecar(output, data)
      record = JSON.parse(File.read(path))
      assert_equal 42, record.fetch("seed")
      assert_equal data, record.fetch("postpro")
      assert_equal 0o600, File.stat(path).mode & 0o777
      assert_equal grade_version, Verify.grade_version
    end
  end

  def test_malformed_or_redirected_sidecar_is_not_replaced
    Dir.mktmpdir do |dir|
      output = File.join(dir, "frame.png")
      path = "#{output}.json"
      File.write(path, "broken provenance")
      assert_raises(JSON::ParserError) { write_sidecar(output, {}) }
      assert_equal "broken provenance", File.read(path)
      File.write(path, "[]")
      assert_raises(ArgumentError) { write_sidecar(output, {}) }
      assert_equal "[]", File.read(path)
      original = File.join(dir, "original.json")
      File.rename(path, original)
      File.symlink(original, path)
      assert_raises(SystemCallError) { write_sidecar(output, {}) }
      assert_equal "[]", File.read(original)
      assert File.symlink?(path)
    end
  end

  def test_grade_version_is_a_twelve_char_hex_digest
    assert_match(/\A[0-9a-f]{12}\z/, Verify.grade_version)
  end

  def test_grade_version_is_stable_within_a_checkout
    assert_equal Verify.grade_version, Verify.grade_version
  end

  def test_verified_only_when_version_matches_and_bytes_match
    assert_equal "VERIFIED", Verify.verdict(receipt_version: "abc123def456", current_version: "abc123def456", byte_match: true)
  end

  def test_mismatch_when_same_code_produces_different_bytes
    assert_equal "MISMATCH", Verify.verdict(receipt_version: "abc123def456", current_version: "abc123def456", byte_match: false)
  end

  def test_version_drift_when_the_code_moved
    assert_equal "VERSION_DRIFT", Verify.verdict(receipt_version: "old000old000", current_version: "abc123def456", byte_match: true)
  end

  def test_not_verifiable_without_a_receipt_version
    assert_equal "NOT_VERIFIABLE", Verify.verdict(receipt_version: nil, current_version: "abc123def456", byte_match: true)
  end
end
