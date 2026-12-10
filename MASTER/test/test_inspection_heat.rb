# frozen_string_literal: true

require_relative "helper"

class TestInspectionHeat < Minitest::Test
  def setup
    @inspector = Object.new.extend(Master::InspectionCommands)
    @inspector.instance_variable_set(:@root, File.expand_path("..", __dir__))
  end

  def test_hot_paths_are_tagged_with_commit_count
    @inspector.define_singleton_method(:file_heat) { |path, root: nil| path == "lib/master/fix.rb" ? 9 : 1 }
    finding = Master::Law::Finding.new("ruby_long_method", "BOUNDED_LOAD", "lib/master/fix.rb", 1, "method has 30 body lines")
    @inspector.heat_tag([finding])
    assert_match(/\[hot: 9 commits in 14 days ago\]/, finding.message)
  end

  def test_cold_paths_pass_untagged
    @inspector.define_singleton_method(:file_heat) { |_path, root: nil| 1 }
    finding = Master::Law::Finding.new("ruby_long_method", "BOUNDED_LOAD", "lib/master/cold.rb", 1, "method has 30 body lines")
    @inspector.heat_tag([finding])
    assert_equal "method has 30 body lines", finding.message
  end

  def test_tagging_preserves_finding_identity
    @inspector.define_singleton_method(:file_heat) { |_path, root: nil| 7 }
    finding = Master::Law::Finding.new("law", "principle", "path", 42, "message")
    @inspector.heat_tag([finding])
    assert_equal 42, finding.line
    assert_equal "path", finding.path
  end

  def test_file_heat_counts_recent_commits_for_a_tracked_file
    heat = @inspector.file_heat("lib/master/fix.rb")
    assert_instance_of Integer, heat
    assert_operator heat, :>=, 0
  end

  def test_law_flags_marked_small_extractions_only
    law = Master::Law::REGISTRY.fetch("ruby_over_eager_split")
    marked_small = "# Method under the review threshold; behavior unchanged.\ndef tiny\n  compute\nend\n"
    refute_empty law.check("x.rb", marked_small)
    assert_empty law.check("x.rb", marked_small.sub("# Method under the review threshold; behavior unchanged.\n", ""))
  end
end
