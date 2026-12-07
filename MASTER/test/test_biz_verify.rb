# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require_relative "../tools/biz_verify"

class TestBizVerify < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    @io = StringIO.new
    @calls = []
    @runner = Object.new
    calls = @calls
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      calls << [argv, cwd, timeout]
      ["Pages: 2\nEncrypted: no\n", 0]
    end
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def pair(name = "plan")
    File.write(File.join(@root, "#{name}.html"), "<html><body>Plan</body></html>")
    File.write(File.join(@root, "#{name}.pdf"), "fixture")
  end

  def verify(root = @root)
    Master::BizVerify.new(root:, io: @io, runner: @runner).run
  end

  def test_requires_complete_pairs_and_reports_hashes
    pair
    assert verify
    assert_equal 1, @calls.size
    assert_equal "pdfinfo", @calls.first.first[1]
    assert_includes @io.string, "HTML sha256 #{Digest::SHA256.file(File.join(@root, 'plan.html')).hexdigest}"
    assert_includes @io.string, "visual, content and financial acceptance unverified"
  end

  def test_empty_and_orphaned_documents_fail
    refute verify
    File.write(File.join(@root, "orphan.html"), "<html></html>")
    refute verify
    assert_empty @calls
  end

  def test_invalid_html_fails_without_parser
    pair
    File.write(File.join(@root, "plan.html"), "<html>")
    refute verify
    assert_empty @calls
  end

  def test_unreadable_or_encrypted_pdf_fails
    pair
    [["Pages: 0\n", 0], ["Pages: 2\nEncrypted: yes\n", 0], ["Pages: 2\n", 1]].each do |result|
      @runner.define_singleton_method(:capture) { |*, **| result }
      refute verify
    end
  end

  def test_changed_source_and_symbolic_links_fail
    pair
    root = @root
    @runner.define_singleton_method(:capture) do |*, **|
      File.write(File.join(root, "plan.html"), "<html>changed</html>")
      ["Pages: 1\n", 0]
    end
    refute verify
    assert_includes @io.string, "changed during verification"
    File.rename(File.join(@root, "plan.pdf"), File.join(@root, "outside"))
    File.symlink("outside", File.join(@root, "plan.pdf"))
    refute verify
    assert_includes @io.string, "symbolic link"
  end

  def test_production_refusal_precedes_document_access
    old = ENV["MASTER_PRODUCTION"]
    ENV["MASTER_PRODUCTION"] = "1"
    refute verify("/nonexistent")
    assert_includes @io.string, "REFUSED: production host"
    assert_empty @calls
  ensure
    ENV["MASTER_PRODUCTION"] = old
  end
end
