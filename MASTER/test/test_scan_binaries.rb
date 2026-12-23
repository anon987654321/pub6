# frozen_string_literal: true

require_relative "helper"
require "tmpdir"

class TestScanBinaries < Minitest::Test
  PNG = "\x89PNG\r\n\x1A\n\0\0\0\rIHDR".b

  def test_a_binary_is_observed_by_type_size_and_digest
    Dir.mktmpdir do |root|
      File.binwrite(File.join(root, "shot.png"), PNG)
      File.write(File.join(root, "note.txt"), "text\n")
      scan = Master::Scan.new(%w[note.txt shot.png], root: root).run

      assert_empty scan.skipped
      assert_equal({ type: "png", bytes: PNG.bytesize, sha256: Digest::SHA256.hexdigest(PNG) },
                   scan.binaries.fetch("shot.png"))
    end
  end

  def test_every_allowance_names_an_oversized_text_file_with_a_reason
    root = File.expand_path("../..", __dir__)
    allowances = Master::Scan.allowances(root)
    refute_empty allowances

    allowances.each do |path, reason|
      full = File.join(root, path)
      assert File.file?(full), "#{path} is missing; delete the allowance"
      assert_operator File.size(full), :>, Master::Scan::MAX_BYTES, "#{path} is readable; delete the allowance"
      refute_includes File.binread(full, Master::Scan::PROBE_BYTES), "\0", "#{path} is binary; the scan types it"
      refute_empty reason.strip, "#{path} needs a reason"
    end
  end

  def test_an_empty_or_misshapen_allowance_file_is_refused_not_crashed
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "MASTER"))
      path = File.join(dir, Master::Scan::ALLOWANCES)
      assert_empty Master::Scan.allowances(dir)

      File.write(path, "")
      assert_empty Master::Scan.allowances(dir)

      File.write(path, "- not\n- a mapping\n")
      error = assert_raises(ArgumentError) { Master::Scan.allowances(dir) }
      assert_includes error.message, "expected a mapping"

      File.write(path, "a: [unclosed\n")
      assert_raises(ArgumentError) { Master::Scan.allowances(dir) }
    end
  end

  def test_types_are_named_from_magic_bytes
    assert_equal "pdf", Master::Scan.binary_type("%PDF-1.7\0".b)
    assert_equal "jpeg", Master::Scan.binary_type("\xFF\xD8\xFF\xE0\0".b)
    assert_equal "mp4", Master::Scan.binary_type("\0\0\0\x18ftypmp42\0".b)
    assert_equal "mp3", Master::Scan.binary_type("\xFF\xFB\0".b)
    assert_equal "binary", Master::Scan.binary_type("\x01\x02\0".b)
  end

  def test_architecture_survey_counts_six_strategies_on_a_real_tree
    Dir.mktmpdir do |root|
      # Two identical files: deletion excess of 1 and one reuse group.
      File.write(File.join(root, "a.rb"), "x = 1\n")
      File.write(File.join(root, "a_copy.rb"), "x = 1\n")
      # A leaf nothing requires: deletion candidate.
      File.write(File.join(root, "orphan.rb"), "y = 2\n")
      # A single-child directory: absorption candidate.
      FileUtils.mkdir_p(File.join(root, "nested"))
      File.write(File.join(root, "nested", "only.rb"), "z = 3\n")
      # A local dependency: not a leaf.
      File.write(File.join(root, "lib.rb"), "require_relative 'orphan'\n")

      measure = Master::Scan.new(%w[a.rb a_copy.rb orphan.rb lib.rb nested/only.rb], root: root).run.measure
      survey = Master::Scan.architecture_survey(measure)

      # deletion: 1 duplicate excess (a_copy.rb) + 3 leaves (a.rb, lib.rb,
      # nested/only.rb; orphan.rb is required by lib.rb so is not a leaf) = 4
      assert_equal 4, survey.fetch(:deletion)
      # absorption: one single-child directory
      assert_equal 1, survey.fetch(:absorption)
      # derivation: 1 dependency to an existing path (lib.rb -> orphan.rb)
      assert_equal 1, survey.fetch(:derivation)
      # reuse: 1 identical group; clones depend on method shapes, so >= 1
      assert_operator survey.fetch(:reuse), :>=, 1
      # inversion: cloned method entries; may be 0 without clones
      assert_operator survey.fetch(:inversion), :>=, 0
      # correction: findings are law hits, which may be zero for trivial files
      assert_kind_of Integer, survey.fetch(:correction)
      # All six strategies present
      assert_equal %i[absorption correction deletion derivation inversion reuse],
                   survey.keys.sort
    end
  end

  # A count alone cannot be acted on. The survey names the items each strategy
  # would remove, and those names are leads the next repair can inspect.
  def test_architecture_counterfactual_names_the_items_each_strategy_would_remove
    Dir.mktmpdir do |root|
      File.write(File.join(root, "a.rb"), "x = 1\n")
      File.write(File.join(root, "a_copy.rb"), "x = 1\n")
      File.write(File.join(root, "orphan.rb"), "y = 2\n")
      FileUtils.mkdir_p(File.join(root, "nested"))
      File.write(File.join(root, "nested", "only.rb"), "z = 3\n")
      File.write(File.join(root, "lib.rb"), "require_relative 'orphan'\n")

      measure = Master::Scan.new(%w[a.rb a_copy.rb orphan.rb lib.rb nested/only.rb], root: root).run.measure
      found = Master::Scan.architecture_counterfactual(measure)

      assert_equal Master::Scan.architecture_survey(measure), found.transform_values { |entry| entry.fetch(:count) }
      deletion = found.fetch(:deletion).fetch(:items)
      assert_includes deletion, "a_copy.rb"
      assert_includes deletion, "lib.rb"
      refute_includes deletion, "orphan.rb"
      assert_equal ["nested"], found.fetch(:absorption).fetch(:items)
      assert_equal ["lib.rb -> orphan.rb"], found.fetch(:derivation).fetch(:items)
      assert_equal "x = 1\n", File.read(File.join(root, "a.rb"))
      found.each_value { |entry| assert_equal entry.fetch(:count), entry.fetch(:items).size }
    end
  end

  def test_counterfactual_items_are_bounded_and_sorted
    entry = Master::Scan.candidates((1..20).map { |index| "f#{index}.rb" })
    assert_equal 20, entry.fetch(:count)
    assert_equal Master::Scan::MAX_CANDIDATES, entry.fetch(:items).size
    assert_equal entry.fetch(:items).sort, entry.fetch(:items)
  end

  def test_architecture_survey_on_an_empty_tree_has_no_false_positives
    Dir.mktmpdir do |root|
      measure = Master::Scan.new([], root: root).run.measure
      survey = Master::Scan.architecture_survey(measure)

      survey.each_value do |count|
        assert_equal 0, count
      end
    end
  end

  def test_plan_shows_the_counterfactual_survey_without_a_model
    Dir.mktmpdir do |root|
      File.write(File.join(root, "a.rb"), "x = 1\n")
      File.write(File.join(root, "a_copy.rb"), "x = 1\n")
      out = StringIO.new
      result = Master::CLI.new(io: out, input: StringIO.new, env: {}, root: root).plan(["."])

      assert_equal "PASS", result.status
      assert_includes out.string, "architecture survey: deletion=2 absorption=0 derivation=0"
      assert_includes out.string, "reuse=1"
      assert_includes out.string, "architecture inventory: files=2 directories=0 depth=0 duplicate_excess_paths=1"
      assert_includes result.reason, "6 counterfactual strategies measured"
    end
  end
end
