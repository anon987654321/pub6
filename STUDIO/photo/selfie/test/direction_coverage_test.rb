# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../audit"
require "fileutils"
require "tmpdir"

class TestDirectionCoverage < Minitest::Test
  # Authorized synthetic fixtures only: the images here are written by the
  # test, no real subject or held-out photograph is read, and nothing
  # trains. The audit must stay read-only over the dataset.

  def dataset
    @dataset ||= Dir.mktmpdir("direction-coverage-")
  end

  def teardown
    FileUtils.rm_r(@dataset) if @dataset
  end

  def caption(name, text)
    File.write(File.join(dataset, name), text)
  end

  def test_captions_cover_the_seven_direction_axes
    caption("a.txt", "standing by the fjord, chest-up portrait, 85mm, golden hour backlight, a warm half-smile, rule of thirds")
    caption("b.txt", "seated in a cafe, close-up, 50mm, window light, laughing, centered")
    report = Studio::Lora::Audit.direction_coverage(dataset, subject: "fixture_subject")

    assert_equal 2, report.fetch("captions")
    coverage = report.fetch("axis_coverage")
    assert_equal 2, coverage.fetch("pose")
    assert_equal 2, coverage.fetch("expression")
    assert_equal 2, coverage.fetch("distance")
    assert_equal 2, coverage.fetch("optics")
    assert_equal 2, coverage.fetch("lighting")
    assert_equal 2, coverage.fetch("environment")
    assert_equal 2, coverage.fetch("composition")
  end

  def test_a_caption_missing_axes_counts_as_uncovered
    caption("a.txt", "a bare portrait, 50mm")
    report = Studio::Lora::Audit.direction_coverage(dataset, subject: "fixture_subject")
    coverage = report.fetch("axis_coverage")

    assert_equal 0, coverage.fetch("pose")
    assert_equal 0, coverage.fetch("lighting")
    assert_equal 1, coverage.fetch("optics")
  end

  def test_repetitive_composition_is_named_with_its_axis_and_value
    3.times do |index|
      caption("#{index}.txt", "standing on the beach, chest-up, 50mm, overcast, a half-smile, rule of thirds")
    end
    caption("other.txt", "seated in the studio, close-up, 85mm, softbox, serious, negative space")
    report = Studio::Lora::Audit.direction_coverage(dataset, subject: "fixture_subject", repetition_floor: 3)

    repetitive = report.fetch("repetitive_composition")
    assert_includes repetitive, { "axis" => "pose", "value" => "standing", "captions" => 3 }
    assert repetitive.none? { |row| row["value"] == "seated" }
  end

  def test_caption_leakage_names_the_subjects_own_word
    caption("a.txt", "fixture_subject standing by the fjord, chest-up, 50mm, golden hour, a half-smile")
    caption("b.txt", "standing by the fjord, chest-up, 50mm, golden hour, a half-smile")
    report = Studio::Lora::Audit.direction_coverage(dataset, subject: "fixture_subject")

    assert_equal ["a.txt"], report.fetch("caption_leakage")
  end

  def test_identity_traits_still_flag_inside_the_full_audit_lint
    caption("a.txt", "standing by the fjord, chest-up, 50mm, golden hour, blue eyes and pale skin")
    flags = Studio::Lora::Audit.caption_flags(dataset)

    assert_equal ["a.txt"], flags.map { |row| row.fetch("caption") }
    assert_includes flags.first.fetch("flags"), "permanent identity trait"
  end

  def test_the_audit_stays_read_only_over_the_dataset
    caption("a.txt", "standing by the fjord, chest-up, 50mm, golden hour, a half-smile, rule of thirds")
    before = Dir.glob(File.join(dataset, "**", "*")).sort.map { |path| [path, File.stat(path).mtime] }
    Studio::Lora::Audit.direction_coverage(dataset, subject: "fixture_subject")
    Studio::Lora::Audit.caption_flags(dataset)
    after = Dir.glob(File.join(dataset, "**", "*")).sort.map { |path| [path, File.stat(path).mtime] }

    assert_equal before, after, "the auditor writes nothing into the dataset it audits"
  end
end
