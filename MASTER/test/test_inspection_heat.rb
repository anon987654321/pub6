# frozen_string_literal: true

require_relative "helper"

class TestInspectionHeat < Minitest::Test
  def setup
    @inspector = Object.new.extend(Master::InspectionCommands)
    @inspector.instance_variable_set(:@root, File.expand_path("..", __dir__))
    @inspector.instance_variable_set(:@io, StringIO.new)
  end

  def scan_double(skipped, files: skipped.size + 3, binaries: {})
    Object.new.tap do |scan|
      scan.define_singleton_method(:skipped) { skipped }
      scan.define_singleton_method(:files) { Array.new(files) }
      scan.define_singleton_method(:binaries) { binaries }
      scan.define_singleton_method(:declared) { {} }
      scan.define_singleton_method(:findings) { [] }
      scan.define_singleton_method(:capability_skips) { [] }
    end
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

  def test_gap_tally_derives_from_the_detailed_gap_map
    skipped = {
      "a.jpg" => "binary", "b.jpg" => "binary", "c.mp3" => "binary",
      "d.wav" => "larger than 1000000 bytes", "e.rb" => "not valid UTF-8"
    }
    result = @inspector.scan_result(scan_double(skipped))
    assert_equal "INCONCLUSIVE", result.status
    assert_match(/5 unmeasured \(3 binary, 1 not valid UTF-8, 1 oversized\), 0 intentional fixtures/, result.reason)
  end

  def test_binaries_are_measured_at_binary_level
    binaries = { "shot.png" => { type: "png", bytes: 16, sha256: "ab" } }
    result = @inspector.scan_result(scan_double({}, binaries: binaries))
    assert_equal "PASS", result.status
    assert_match(/3 measured \(1 at binary level\), 0 unmeasured, 0 intentional fixtures/, result.reason)
  end

  def test_gap_tally_is_absent_without_gaps
    result = @inspector.scan_result(scan_double({}))
    assert_match(/0 findings; 3 measured, 0 unmeasured, 0 intentional fixtures/, result.reason)
    assert_equal "PASS", result.status
  end

  def test_combined_scan_output_keeps_verdict_after_details
    Tempfile.create("master-scan") do |detail|
      detail.sync = false
      summary = detail.dup
      summary.sync = true
      cli = Master::CLI.new(io: detail, provider: nil, voice: nil)
      detail.puts("law0: not scanned image.png: binary")
      result = Master::Result.new(status: "INCONCLUSIVE", reason: "1 unmeasured", reply: "")
      cli.send(:finish, result, io: summary)
      summary.close
      detail.rewind
      assert_equal "law0: not scanned image.png: binary\nmaster0: INCONCLUSIVE 1 unmeasured\n", detail.read
    end
  end

  def test_law_flags_marked_small_extractions_only
    law = Master::Law::REGISTRY.fetch("ruby_over_eager_split")
    marked_small = "# Method under the review threshold; behavior unchanged.\ndef tiny\n  compute\nend\n"
    refute_empty law.check("x.rb", marked_small)
    assert_empty law.check("x.rb", marked_small.sub("# Method under the review threshold; behavior unchanged.\n", ""))
  end

end
