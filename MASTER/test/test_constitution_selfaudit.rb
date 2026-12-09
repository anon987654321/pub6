# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require_relative "../lib/master"

# The constitution binds itself: every law-id-shaped token in the governing
# text resolves, and every citation names a current law. These tests keep the
# load-time refusals honest without duplicating their logic.
class TestConstitutionSelfAudit < Minitest::Test
  def constitution
    Master::Constitution.load
  end

  def test_every_citation_names_a_current_law
    ids = constitution.law_ids
    laws = YAML.safe_load(File.read(Master::Constitution::LAWS_PATH))
    citations = constitution.data.fetch("craft_sources").fetch("references").values
                            .flat_map { |entry| entry.fetch("laws", []) }
    citations += constitution.data.fetch("applicability").fetch("cargo")
    citations += laws.fetch("statements").filter_map { |id, entry| entry["parent"] if entry.is_a?(Hash) }
    citations.each { |id| assert_includes ids, id, "#{id} does not resolve" }
  end

  def test_an_unresolved_reference_refuses_to_load
    broken = constitution.text.sub("SEAMLESS_INTEGRATION", "SEAMLESS_INTEGRATIONX")
    error = assert_raises(ArgumentError) { Master::Constitution.new(broken) }
    assert_match(/unresolved UPPER_SNAKE/, error.message)
    assert_match(/SEAMLESS_INTEGRATIONX/, error.message)
  end

  def test_an_unknown_citation_refuses_to_load
    broken = constitution.text.sub("laws: [STRUNK_WHITE, PROSE_USAGE, PROSE_COMPOSITION]",
                                   "laws: [STRUNK_WHITE, PROSE_USAGE, PROSE_COMPOSITION, NOT_A_LAW]")
    error = assert_raises(ArgumentError) { Master::Constitution.new(broken) }
    assert_match(/unknown law referenced: .*NOT_A_LAW/, error.message)
  end

  def test_foreign_namespaces_are_documented_and_never_law_ids
    assert_equal %w[UPPER_SNAKE OPENSSL_LIBRARY_VERSION], Master::Constitution::FOREIGN_ID_NAMESPACES
    Master::Constitution::FOREIGN_ID_NAMESPACES.each do |name|
      refute_includes constitution.law_ids, name
    end
  end
end
