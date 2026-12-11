# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/master"

# The digest is a bounded view read from the current constitution on demand.
class TestDigestProjection < Minitest::Test
  def constitution
    Master::Constitution.load
  end

  def digest
    constitution.digest_text
  end

  def test_digest_lists_every_current_law_exactly_once
    constitution.law_ids.each do |id|
      assert_equal 1, digest.scan(/^- #{Regexp.escape(id)}: /).size, "#{id} not listed exactly once"
    end
  end

  def test_digest_is_a_labeled_bounded_view_bound_to_the_snapshot
    assert_includes digest, "bounded view"
    assert_includes digest, "the complete\nsource wins"
    assert_includes digest, constitution.snapshot_digest
    assert_includes digest, constitution.source_blob
  end

  def test_digest_is_available_without_redundant_files
    output = StringIO.new
    cli = Master::CLI.new(io: output, root: Master::ROOT, provider: nil, voice: nil)
    assert_equal 0, cli.dispatch(%w[law --digest])
    assert_equal digest, output.string
    %w[DIGEST.md laws.yml CORE.md].each do |path|
      refute File.exist?(File.join(Master::ROOT, path)), path
    end
  end
end
