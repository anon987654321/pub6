# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "stringio"
require "fileutils"
require_relative "../../BIZ/verify"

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
    File.write(File.join(@root, "#{name}.html"), "<html><body><h1>Plan</h1></body></html>\n")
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

  def test_edition_comparison_counts_repeated_words_without_claiming_parity
    begin
      require "nokogiri"
    rescue LoadError
      skip "edition comparison requires Nokogiri"
    end
    pair
    File.write(File.join(@root, "plan.html"), "<html><body><h1>Plan</h1><p>250 250</p><script>ignored</script></body></html>\n")
    @runner.define_singleton_method(:capture) do |argv, **|
      argv.include?("pdftotext") ? ["Plan 250", 0] : ["Pages: 1\nEncrypted: no\n", 0]
    end
    assert Master::BizVerify.new(root: @root, io: @io, runner: @runner, compare: true).run
    assert_includes @io.string, "lexical overlap: 2/3 HTML words; 2/2 PDF words"
    assert_includes @io.string, "order, numbers and visual parity unverified"
  end

  def test_prose_hierarchy_and_markers_are_checked_without_skipping_pdf
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><h3>Costs</h3><p>TODO</p></body></html>\n")
    refute verify
    assert_includes @io.string, "heading jumps from h1 to h3"
    assert_includes @io.string, "unresolved editorial markers: TODO"
    assert_equal 1, @calls.size
    File.write(path, "<html><body><h1>Plan</h1><h2>Costs</h2><!-- TODO --><script>FIXME</script></body></html>\n")
    assert verify
    File.write(path, "<html><body><h1>Plan</h1><h1>Again</h1></body></html>")
    refute verify
    assert_includes @io.string, "expected one leading h1"
    assert_includes @io.string, "final newline missing"
  end

  def test_editorial_markers_respect_block_and_inline_boundaries
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><p>TO<strong>DO</strong> and FIX<em>ME</em></p></body></html>\n")
    refute verify
    assert_includes @io.string, "unresolved editorial markers: TODO, FIXME"

    File.write(path, "<html><body><h1>Plan</h1><p>TO</p><p>DO</p><p>TO<em>DO</em>ing</p></body></html>\n")
    assert verify

    File.write(path, "<html><body><h1>Plan</h1><p>TODO<br>next</p></body></html>\n")
    refute verify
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

  def finance_source
    <<~HTML
      <html><body><h1>Plan</h1>
      <table><thead><tr><th>Kilde</th><th>Beløp</th></tr></thead>
      <tr><td>Innovasjon Norge</td><td>250 000</td></tr>
      <tr><td>Private funds</td><td>250 000</td></tr>
      <tr><td>Samlet kapitalbehov</td><td>500 000</td></tr></table>
      <table><tr><th>Kategori</th><th>Beløp (NOK)</th><th>Andel</th></tr>
      <tr><td>Equipment</td><td>500 000</td><td>100 %</td></tr>
      <tr><td>Sum</td><td>500 000</td><td>100 %</td></tr></table>
      <table><caption>Resultatbudsjett, NOK millioner</caption>
      <tr><th>Post</th><th>2026</th><th>2027</th><th>2028</th></tr>
      <tr><td>Inntekter</td><td>4,5</td><td>20,0</td><td>35,0</td></tr>
      <tr><td>Varekostnad og drift</td><td>−4,7</td><td>−16,0</td><td>−26,3</td></tr>
      <tr><td>Driftsresultat</td><td>−0,2</td><td>4,0</td><td>8,7</td></tr>
      <tr><td>Finansposter</td><td>−0,1</td><td>−0,1</td><td>−0,1</td></tr>
      <tr><td>Resultat før skatt</td><td>−0,3</td><td>3,9</td><td>8,6</td></tr></table>
      <table><caption>Likviditetsbudsjett, NOK millioner</caption>
      <tr><th>Post</th><th>2026</th><th>2027</th><th>2028</th></tr>
      <tr><td>Inngående saldo</td><td>0,0</td><td>0,25</td><td>2,85</td></tr>
      <tr><td>Innbetalinger</td><td>4,6</td><td>19,5</td><td>34,4</td></tr>
      <tr><td>Utbetalinger, drift</td><td>−4,5</td><td>−16,3</td><td>−27,0</td></tr>
      <tr><td>Investeringer</td><td>−0,35</td><td>−0,6</td><td>−0,8</td></tr>
      <tr><td>Kapitalinnbetaling</td><td>0,5</td><td>0,0</td><td>0,0</td></tr>
      <tr><td>Utgående saldo</td><td>0,25</td><td>2,85</td><td>9,45</td></tr></table>
      </body></html>
    HTML
  end

  def test_finance_checks_use_declared_grant_not_total_capital
    pair
    File.write(File.join(@root, "plan.html"), finance_source)
    assert verify, @io.string
    assert_includes @io.string, "declared Innovasjon Norge request: 250000.0 NOK"
    assert_includes @io.string, "assumptions unverified"
  end

  def test_no_grant_row_is_not_reported_as_a_grant
    pair
    File.write(File.join(@root, "plan.html"), finance_source.sub("Innovasjon Norge</td>", "Other funding</td>"))
    assert verify
    assert_includes @io.string, "declared Innovasjon Norge request: not declared"
  end

  def test_finance_checks_reject_drift_and_missing_evidence
    pair
    variants = [
      finance_source.sub("250 000", "200 000"),
      finance_source.sub("100 %", "99 %"),
      finance_source.sub("8,6", "8,5"),
      finance_source.sub("2,85", "2,84"),
      finance_source.sub("4,5", "NaN"),
      finance_source.sub("Likviditetsbudsjett, NOK millioner", "Likviditetsbudsjett, EUR millioner"),
      finance_source.sub("Kilde</th>", "Unknown</th>"),
      finance_source.sub(/<table><caption>Likviditetsbudsjett.*?<\/table>/m, "")
    ]
    variants.each do |source|
      File.write(File.join(@root, "plan.html"), source)
      refute verify
    end
    assert_equal variants.size, @calls.size, "independent PDF checks must still run"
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
