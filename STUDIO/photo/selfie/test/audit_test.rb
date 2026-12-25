# frozen_string_literal: true

require_relative "../../../repligen/test/minitest_helper"
require_relative "../audit"

class AuditTest < Minitest::Test
  AUDIT = Studio::Lora::Audit

  def test_a_flat_picture_has_no_sharpness
    assert_equal 0.0, AUDIT.sharpness(Array.new(36, 128.0), 6, 6)
  end

  def test_an_edge_is_sharper_than_the_soft_threshold
    grays = Array.new(36) { |index| (index % 6) < 3 ? 0.0 : 255.0 }
    assert_operator AUDIT.sharpness(grays, 6, 6), :>, AUDIT::SOFT_SHARPNESS
  end

  def test_dhash_is_sixteen_hex_digits_and_stable_for_equal_pictures
    grays = Array.new(81) { |index| ((index * 7) % 256).to_f }
    first = AUDIT.dhash(grays, 9, 9)
    assert_match(/\A\h{16}\z/, first)
    assert_equal first, AUDIT.dhash(grays.dup, 9, 9)
  end

  def test_hamming_counts_differing_bits
    assert_equal 0, AUDIT.hamming(0b1010, 0b1010)
    assert_equal 2, AUDIT.hamming(0b1010, 0b0110)
  end

  # The default dataset lives under lora/<subject>/dataset; a wrong default
  # finds no images and reports an empty audit as if it had looked.
  def test_the_default_dataset_root_is_the_subjects_lora_folder
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "note.txt"), "no images")
      report = AUDIT.audit(subject: "nobody", directory: dir)
      assert_equal 0, report.fetch("image_count")
    end
    report = AUDIT.audit(subject: "jorgen")
    assert_equal File.join(File.expand_path("..", __dir__), "lora", "jorgen", "dataset"), report.fetch("dataset")
  end
end
