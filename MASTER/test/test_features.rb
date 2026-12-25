# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/features"

class TestFeatures < Minitest::Test
  def features = Master::Features.load

  def test_the_shipped_file_loads_with_unique_ids_and_priorities_in_range
    ids = features.map(&:id)
    assert_equal ids.uniq, ids
    assert features.all? { |feature| feature.priority.between?(0, Master::Features::UNMAPPED_RANK - 1) }
  end

  def test_every_tracked_tree_path_is_claimed_by_a_feature
    root = File.expand_path("../..", __dir__)
    paths = %w[MASTER RAILS STUDIO OPENBSD BIZ AGENTS.md MAP.md TODO.md TODO.archive.md]
    tracked = IO.popen(["git", "-C", root, "ls-files", *paths], err: File::NULL, &:read).to_s.split("\n")
    skip "no git listing" if tracked.empty?
    orphans = tracked.reject { |path| Master::Features.owner(path, features) }
    assert_empty orphans.first(5), "paths no feature owns (#{orphans.size})"
  end

  def test_the_first_matching_feature_owns_a_path
    assert_equal "studio_beat", Master::Features.owner("STUDIO/dilla/lib/als.rb", features).id
    assert_equal "master_authority", Master::Features.owner("MASTER/constitution.yml", features).id
    assert_equal "master_repair", Master::Features.owner("MASTER/lib/master/fix.rb", features).id
  end

  def test_a_chunk_ranks_by_its_most_urgent_feature
    chunk = %w[MASTER/lib/master/fix.rb STUDIO/dilla/lib/als.rb]
    assert_equal 2, Master::Features.rank(chunk, features)
    assert_equal Master::Features::UNMAPPED_RANK, Master::Features.rank(%w[elsewhere/file.rb], features)
  end

  def test_the_brief_names_each_touched_goal_and_acceptance_and_skips_the_rest
    brief = Master::Features.brief(%w[STUDIO/dilla/lib/als.rb STUDIO/dilla/dilla.rb], features)
    assert_includes brief, "studio_beat (2 changed)"
    assert_includes brief, "acceptance:"
    refute_includes brief, "amber"
    assert_equal "", Master::Features.brief(%w[nowhere/x.rb], features)
  end

  def test_a_malformed_feature_names_what_is_wrong
    base = { "id" => "x", "priority" => 1, "goal" => "g", "acceptance" => "a", "paths" => ["X/**/*"] }
    {
      "id" => "Bad Id", "priority" => 99, "goal" => "", "paths" => []
    }.each do |key, value|
      error = assert_raises(Master::Features::Error) { Master::Features.validate!("schema" => 1, "features" => [base.merge(key => value)]) }
      assert_match(/features/, error.message)
    end
    long = base.merge("goal" => "x" * (Master::Features::FIELD_LIMIT + 1))
    assert_raises(Master::Features::Error) { Master::Features.validate!("schema" => 1, "features" => [long]) }
  end

  def test_the_council_prompt_carries_the_brief_before_the_diff_and_the_digest_covers_the_diff_alone
    seen = nil
    model = Object.new
    model.define_singleton_method(:label) { "local:brief" }
    model.define_singleton_method(:chat) do |system:, history:, tools:, **|
      seen = history.first.fetch(:text)
      { text: JSON.generate(decision: "KEEP", reason: "ok", acceptance: { criterion: "renders", check: "visual_compare" }), calls: [] }
    end
    vote, = Master::Council.patch_vote("software architect", model, "DIFFBODY", Master::Constitution.load, brief: "BRIEFTEXT")
    assert_operator seen.index("BRIEFTEXT"), :<, seen.index("DIFFBODY")
    assert_equal Digest::SHA256.hexdigest("DIFFBODY"), vote.fetch("evidence").fetch("sha256")
  end
end
