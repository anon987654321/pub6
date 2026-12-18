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
end
