# frozen_string_literal: true

require_relative "helper"
require "fileutils"
require_relative "../../BIZ/verify"

class TestBizVerify < Minitest::Test
  include TestHelpers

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

  def test_unbuilt_pdf_is_blocked_rather_than_failed
    File.write(File.join(@root, "plan.html"), "<html><body><h1>Plan</h1></body></html>\n")
    refute verify
    assert_includes @io.string, "BLOCKED: plan: PDF not built; print plan.html and rerun"
    assert_includes @io.string, "INCONCLUSIVE: 1 document pairs"
  end

  def test_built_and_unbuilt_pairs_need_evidence_unless_a_defect_is_present
    pair("built")
    File.write(File.join(@root, "waiting.html"), "<html><body>Waiting</body></html>\n")
    refute verify
    assert_includes @io.string, "INCONCLUSIVE: 2 document pairs"

    @io.truncate(0)
    @io.rewind
    File.write(File.join(@root, "orphan.pdf"), "fixture")
    refute verify
    assert_includes @io.string, "FAIL: 3 document pairs"
  end

  def test_empty_inventory_is_not_an_unbuilt_pdf
    refute verify
    assert_includes @io.string, "FAIL: 0 document pairs"
  end

  def test_missing_html_source_fails
    File.write(File.join(@root, "plan.pdf"), "fixture")
    refute verify
    assert_includes @io.string, "FAIL: plan: missing HTML source"
    assert_includes @io.string, "FAIL: 1 document pairs"
  end

  def test_unexpected_member_fails
    requires "case_sensitive_fs"
    pair
    File.write(File.join(@root, "plan.HTML"), "<html><body></body></html>\n")
    refute verify
    assert_includes @io.string, "FAIL: plan: unexpected or duplicate document member"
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

  def test_edition_comparison_requires_shared_words_and_stable_source
    begin
      require "nokogiri"
    rescue LoadError
      skip "edition comparison requires Nokogiri"
    end
    pair
    @runner.define_singleton_method(:capture) do |argv, **|
      argv.include?("pdftotext") ? ["Unrelated", 0] : ["Pages: 1\nEncrypted: no\n", 0]
    end
    refute Master::BizVerify.new(root: @root, io: @io, runner: @runner, compare: true).run
    assert_includes @io.string, "no shared lexical evidence"
    pdf = File.join(@root, "plan.pdf")
    @runner.define_singleton_method(:capture) do |argv, **|
      if argv.include?("pdftotext")
        File.write(pdf, "changed during extraction")
        ["Plan", 0]
      else
        ["Pages: 1\nEncrypted: no\n", 0]
      end
    end
    refute Master::BizVerify.new(root: @root, io: @io, runner: @runner, compare: true).run
    assert_includes @io.string, "changed during edition comparison"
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

  def test_images_require_explicit_text_alternatives
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><img src=\"cover.jpg\"></body></html>\n")
    refute verify
    assert_includes @io.string, "image 1 has no alt attribute"

    File.write(path, "<html><body><h1>Plan</h1><img src=\"cover.jpg\" alt=\"\"></body></html>\n")
    assert verify
  end

  def test_svg_figures_are_named_or_hidden
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><svg viewBox=\"0 0 10 10\"></svg></body></html>\n")
    refute verify
    assert_includes @io.string, "SVG 1 is neither hidden nor named"

    File.write(path, "<html><body><h1>Plan</h1><svg role=\"img\" aria-label=\"Funding chart\"></svg></body></html>\n")
    assert verify
    File.write(path, "<html><body><h1>Plan</h1><svg aria-hidden=\"true\"></svg></body></html>\n")
    assert verify
  end

  def test_table_headers_declare_their_scope
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><table aria-label=\"Forecast\"><tr><th>Year</th><td>2026</td></tr></table></body></html>\n")
    refute verify
    assert_includes @io.string, "table header 1 has no valid scope"

    File.write(path, "<html><body><h1>Plan</h1><table aria-label=\"Forecast\"><tr><th scope=\"row\">Year</th><td>2026</td></tr></table></body></html>\n")
    assert verify
  end

  def test_tables_require_an_accessible_name
    pair
    path = File.join(@root, "plan.html")
    File.write(path, "<html><body><h1>Plan</h1><table><tr><td>2026</td></tr></table></body></html>\n")
    refute verify
    assert_includes @io.string, "table 1 has no accessible name"

    File.write(path, "<html><body><h1>Plan</h1><table><caption>Forecast</caption><tr><td>2026</td></tr></table></body></html>\n")
    assert verify
  end

  def test_table_names_resolve_references_and_reject_empty_captions
    pair
    path = File.join(@root, "plan.html")
    heading = '<h1 id="forecast">Forecast</h1>'
    row = "<tr><td>2026</td></tr>"

    [
      '<table aria-labelledby="forecast missing">',
      '<table aria-labelledby="Forecast">',
      "<table><caption><em> </em></caption>"
    ].each do |opening|
      File.write(path, "<html><body>#{heading}#{opening}#{row}</table></body></html>\n")
      @io.truncate(0)
      @io.rewind
      refute verify, opening
      assert_includes @io.string, "table 1 has no accessible name"
    end

    File.write(path, <<~HTML)
      <html><body>#{heading}<p id="year">Annual totals</p>
      <table aria-labelledby="forecast year">#{row}</table></body></html>
    HTML
    assert verify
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

  def test_later_pair_cannot_invalidate_an_earlier_document_observation
    pair("a")
    pair("b")
    root = @root
    @runner.define_singleton_method(:capture) do |argv, **|
      File.write(File.join(root, "a.pdf"), "changed") if argv.last.end_with?("/b.pdf")
      ["Pages: 1\nEncrypted: no\n", 0]
    end
    refute verify
    assert_includes @io.string, "document inventory or bytes changed during verification"
  end

  def finance_source
    File.read(File.join(__dir__, "fixtures", "biz", "finance_plan.txt"), encoding: "UTF-8")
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

  def test_finance_checks_ignore_commented_and_raw_text_budget_examples
    pair
    path = File.join(@root, "plan.html")
    liquidity = /<table><caption>Likviditetsbudsjett.*?<\/table>/m
    [
      finance_source.sub(liquidity) { |table| "<!-- #{table} -->" },
      finance_source.sub(liquidity) { |table| %(<script type="text/plain">#{table}</script>) },
      finance_source.sub(liquidity) { |table| "<textarea>#{table}</textarea>" }
    ].each do |source|
      @io.truncate(0)
      @io.rewind
      File.write(path, source)
      refute verify
      assert_includes @io.string, "missing budget tables: liquidity"
    end
    File.write(path, finance_source.sub(liquidity) { |table| "#{table}<!-- #{table} -->" })
    assert verify, @io.string
  end

  def test_financing_grant_is_not_relabelled_as_nok_from_another_currency
    pair
    path = File.join(@root, "plan.html")
    File.write(path, finance_source.sub("Finansieringskilder, NOK", "Finansieringskilder, EUR"))
    refute verify
    assert_includes @io.string, "unsupported financing currency or units"
    refute_includes @io.string, "declared Innovasjon Norge request:"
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

  def claim_register(overrides = {})
    {
      schema: 1,
      claims: [
        {
          claim_id: "sample-null",
          source: "plan.html",
          claim: "A report claims anomalous thrust.",
          adversarial_finding: "An independent null result exists.",
          next_test: "Locate the primary record.",
          evidence: {}
        }
      ]
    }.merge(overrides)
  end

  def write_claim_register(register = claim_register)
    File.write(File.join(@root, "propulsion_claims.json"), JSON.generate(register))
    File.write(File.join(@root, "outside"), "source")
    register
  end

  def test_claim_register_is_checked_against_working_sources
    pair
    write_claim_register
    assert verify, @io.string
    assert_includes @io.string, "claim register: 1 claims; adversarial findings retained; sources resolve"
    # The register is part of the stable inventory: mutating it mid-run fails.
    root = @root
    @runner.define_singleton_method(:capture) do |*, **|
      File.write(File.join(root, "propulsion_claims.json"), "{}")
      ["Pages: 1\nEncrypted: no\n", 0]
    end
    refute verify
    assert_includes @io.string, "document inventory or bytes changed during verification"
  end

  def test_claim_register_problems_fail_the_run
    pair
    variants = [
      claim_register(schema: 2),
      claim_register(claims: []),
      claim_register(claims: ["string"]),
      claim_register(claims: [claim_register[:claims].first.merge(claim_id: "UPPER")]),
      claim_register(claims: [claim_register[:claims].first, claim_register[:claims].first]),
      claim_register(claims: [claim_register[:claims].first.merge(adversarial_finding: "")]),
      claim_register(claims: [claim_register[:claims].first.merge(evidence: "none")]),
      claim_register(claims: [claim_register[:claims].first.merge(source: "missing.html")]),
      claim_register(claims: [claim_register[:claims].first.merge(source: "/etc/passwd")]),
      claim_register(claims: [claim_register[:claims].first.merge(source: "plan.html\0")])
    ]
    variants.each do |register|
      @io.truncate(0)
      @io.rewind
      write_claim_register(register)
      refute verify, @io.string
      assert_includes @io.string, "FAIL: claim register:"
    end
    assert_equal variants.size, @calls.size, "independent PDF checks must still run"
  end

  def test_broken_or_symlinked_claim_register_fails_without_raising
    pair
    File.write(File.join(@root, "propulsion_claims.json"), "{not json")
    refute verify
    assert_includes @io.string, "FAIL: claim register: JSON::ParserError"
    File.write(File.join(@root, "outside"), "target")
    File.delete(File.join(@root, "propulsion_claims.json"))
    File.symlink("outside", File.join(@root, "propulsion_claims.json"))
    refute verify
    assert_includes @io.string, "symbolic link"
  end

  def test_absent_claim_register_still_passes
    pair
    assert verify
    refute_includes @io.string, "claim register:"
  end

  def test_directory_at_claim_register_path_is_not_treated_as_absent
    pair
    Dir.mkdir(File.join(@root, "propulsion_claims.json"))
    refute verify
    assert_includes @io.string, "FAIL: claim register: expected a regular file"
  end
end

# The document-family pipeline: one register declares distinct business
# profiles, each publishing a coherent HTML/PDF pair from its own template.
class TestBizVerifyFamilies < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    @io = StringIO.new
    @calls = []
    @runner = Object.new
    calls = @calls
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      calls << [argv, cwd, timeout]
      ["Pages: 1\nEncrypted: no\n", 0]
    end
    FileUtils.mkdir_p(File.join(@root, "data", "__templates"))
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def register(families = [family])
    FileUtils.mkdir_p(File.join(@root, "data"))
    File.write(File.join(@root, "data", "families.json"), JSON.generate({ schema: 1, families: families }))
  end

  def family(profile: "business-plan", kind: "plan", title: "Forretningsplan",
             template: "__templates/business_plan.html")
    { "profile" => profile, "kind" => kind, "title" => title, "template" => template }
  end

  def write_template(profile: "business-plan", title: "Forretningsplan",
                     template: "__templates/business_plan.html", body: nil, newline: true)
    path = File.join(@root, template)
    FileUtils.mkdir_p(File.dirname(path))
    document = +<<~HTML
      <!doctype html>
      <html lang="no">
      <head><meta charset="utf-8"><meta name="biz-family" content="#{profile}"><title>#{title}</title></head>
      <body>
      <h1>#{title}</h1>
      <p>Familie #{profile}.</p>
      <h2>Grunnlag</h2>
      <p>Strukturdokument uten egne beløp.</p>
      </body>
      </html>
    HTML
    document << "<section><p>tillegg</p></section>\n" if body == :extra
    document = document.chomp + "\n" if newline
    File.write(path, document.chomp + (newline ? "\n" : ""))
  end

  def verify(compare: false, root: @root)
    Master::BizVerify.new(root: root, io: @io, runner: @runner, compare: compare).run
  end

  def test_absent_register_opts_out_without_a_family_report
    FileUtils.mkdir_p(File.join(@root, "__templates"))
    File.write(File.join(@root, "plan.html"), "<html><body><h1>Plan</h1></body></html>\n")
    File.write(File.join(@root, "plan.pdf"), "fixture")
    assert verify
    refute_includes @io.string, "families:"
  end

  def plan_pair
    File.write(File.join(@root, "plan.html"), "<html><body><h1>Plan</h1></body></html>\n")
    File.write(File.join(@root, "plan.pdf"), "fixture")
  end

  def test_coherent_family_passes_and_awaits_print_without_a_pdf
    plan_pair
    register
    write_template
    refute verify, "an unprinted family keeps the run inconclusive, like any unbuilt pair"
    assert_includes @io.string, "BLOCKED: __templates/business_plan: PDF not built"
    assert_includes @io.string, "families: 1 profiles; 0 coherent; 1 awaiting print"
    assert_includes @io.string, "INCONCLUSIVE: 2 document pairs"
    assert_equal 1, @calls.size, "an awaiting family never reaches pdfinfo"
  end

  def test_coherent_family_with_built_pdf_passes_on_the_pair_floor
    plan_pair
    register
    write_template
    File.write(File.join(@root, "__templates", "business_plan.pdf"), "fixture")
    assert verify
    assert_includes @io.string, "families: 1 profiles; 1 coherent"
    assert_equal 2, @calls.size, "the pair path owns the pdfinfo floor"
  end

  def test_register_defects_fail_before_any_document_is_read
    register([{ "profile" => "business plan", "kind" => "plan", "title" => "Forretningsplan",
                "template" => "__templates/business_plan.html" }])
    refute verify
    assert_includes @io.string, "FAIL: family register: business plan: invalid profile id"

    register([family(kind: "brochure")])
    refute verify
    assert_includes @io.string, 'unknown kind "brochure"'

    register([family(template: "../outside/business_plan.html")])
    refute verify
    assert_includes @io.string, "template must name an authored HTML file"

    register([family(profile: "business-plan", template: "")])
    refute verify
    assert_includes @io.string, "template must be a non-empty string"
  end

  def test_incoherent_document_fails_the_family
    register
    write_template(title: "Noe annet")
    refute verify
    assert_includes @io.string, "FAIL: family business-plan: leading h1 must carry the register title"

    write_template
    source = File.read(File.join(@root, "__templates", "business_plan.html"))
    File.write(File.join(@root, "__templates", "business_plan.html"),
               source.sub('content="business-plan"', 'content="other"'))
    refute verify
    assert_includes @io.string, "missing or wrong biz-family meta"
  end

  def test_prose_and_accessibility_floors_apply_to_family_documents
    register
    write_template(newline: false)
    refute verify
    assert_includes @io.string, "final newline missing"

    write_template(body: :extra)
    source = File.read(File.join(@root, "__templates", "business_plan.html"))
    File.write(File.join(@root, "__templates", "business_plan.html"),
               source.sub("</body>", "<img src=\"x.png\">\n</body>"))
    refute verify
    assert_includes @io.string, "image 1 has no alt attribute"
  end

  def test_directory_at_the_register_path_is_not_treated_as_absent
    pair = File.join(@root, "plan.html")
    File.write(pair, "<html><body><h1>Plan</h1></body></html>\n")
    File.write(File.join(@root, "plan.pdf"), "fixture")
    Dir.mkdir(File.join(@root, "data", "families.json"))
    refute verify
    assert_includes @io.string, "FAIL: family register: expected a regular file"
  end

  def test_missing_template_file_is_a_register_defect
    register
    refute verify
    assert_includes @io.string, "business-plan: template must name an authored HTML file"
  end

  def test_broken_json_and_foreign_paths_fail_without_raising
    File.write(File.join(@root, "data", "families.json"), "{not json")
    refute verify
    assert_includes @io.string, "FAIL: family register: JSON::ParserError"
  end
end
