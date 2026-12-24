# frozen_string_literal: true

require "tmpdir"
require "stringio"
require "json"
require_relative "helper"
require_relative "../lib/master/refinements"

class TestRefinements < Minitest::Test
  include TestHelpers

  def setup
    @root = Dir.mktmpdir("refinements")
    git_repo(@root)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_dimensions_are_the_seven_review_dimensions
    names = Master::Refinements.dimensions.map(&:name)
    assert_equal %i[correctness simplicity intelligence usability aesthetics performance domain_craftsmanship], names
    names.each { |name| refute_empty Master::Refinements.dimensions.find { |d| d.name == name }.question }
  end

  def test_fixture_leads_have_a_complete_proposal_and_evidence_gap
    write("index.html", %(<html><body><h1>Title</h1><h3>Skip</h3><img src="a.png"><button></button><input type="text"></body></html>))
    write("app.scss", ".a { color: #777; background-color: #777; outline: none; font-size: 10px; line-height: 1.1; }\n@import \"x\";")

    leads = Master::Refinements.discover(root: @root)
    kinds = leads.map(&:kind)
    assert_includes kinds, "image_missing_alt"
    assert_includes kinds, "control_no_accessible_name"
    assert_includes kinds, "heading_skip"
    assert_includes kinds, "focus_outline_removed"
    assert_includes kinds, "text_below_12px"
    assert_includes kinds, "tight_body_leading"
    assert_includes kinds, "low_text_contrast"
    assert_includes kinds, "css_import_chain"

    leads.each do |lead|
      refute_empty lead.id
      refute_empty lead.path
      assert_operator lead.line, :>, 0
      refute_empty lead.proposed
      refute_empty lead.acceptance
      refute_empty lead.evidence
      assert_includes %w[high medium low], lead.confidence
      assert_includes Master::Refinements::DIMENSIONS.keys, lead.dimension
    end
  end

  def test_a_dangling_label_is_a_lead_while_paired_labels_are_not
    write("form.html", '<html><body><label for="gone">Email</label><label>Name<input></label><label for="ok">City</label><input id="ok"><button>Send</button></body></html>')

    leads = Master::Refinements.discover(root: @root)
    dangling = leads.select { |lead| lead.kind == "dangling_label_for" }
    assert_equal ["form.html"], dangling.map(&:path).uniq
    assert_includes dangling.first.source, "for=gone"
    assert_equal :usability, dangling.first.dimension
    assert_equal "nokogiri a11y", dangling.first.mechanism
  end

  def test_unbounded_animation_requires_a_reduced_motion_guard
    write("pulse.css", ".pulse { animation: pulse 2s infinite; }")
    write("bounded.css", ".ok { animation: fade 1s ease 1; }")
    write("guarded.css", ".pulse { animation: pulse 2s infinite; }\n@media (prefers-reduced-motion: reduce) { .pulse { animation: none; } }")

    leads = Master::Refinements.discover(root: @root)
    paths = leads.select { |lead| lead.kind == "unbounded_animation" }.map(&:path)
    assert_includes paths, "pulse.css"
    refute_includes paths, "bounded.css"
    refute_includes paths, "guarded.css"
    lead = leads.find { |candidate| candidate.kind == "unbounded_animation" }
    assert_equal :usability, lead.dimension
    assert_equal "css animation scan", lead.mechanism
  end

  def test_repeated_head_metadata_is_a_lead_and_a_clean_head_is_not
    write("repeat.html", '<html><head><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="viewport" content="width=device-width"><meta name="description" content="one"></head><body><p>hi</p></body></html>')
    write("clean.html", '<html><head><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="description" content="one"><title>One</title><link rel="canonical" href="https://a.example/"></head><body><p>hi</p><svg role="img" aria-label="Badge"><title>Badge</title></svg></body></html>')

    leads = Master::Refinements.discover(root: @root)
    repeated = leads.select { |lead| lead.kind == "repeated_metadata" }
    assert_equal ["repeat.html"], repeated.map(&:path).uniq
    assert_includes repeated.first.source, "2 viewport declarations"
    assert_equal "nokogiri head", repeated.first.mechanism
  end

  def test_an_embed_without_dimensions_is_a_lead_and_a_reserved_one_is_not
    write("frames.css", ".reserved { aspect-ratio: 16 / 9; }")
    write("embeds.html", '<html><head><style>#hidden { position: fixed; height: 1px; }</style></head><body>' \
      '<iframe src="https://a.example/map"></iframe>' \
      '<iframe src="https://a.example/v" width="560" height="315"></iframe>' \
      '<iframe class="reserved" src="https://a.example/r"></iframe>' \
      '<iframe id="hidden" src="https://a.example/h"></iframe></body></html>')

    leads = Master::Refinements.discover(root: @root)
    embeds = leads.select { |lead| lead.kind == "embed_missing_dimensions" }
    assert_equal ["embeds.html"], embeds.map(&:path).uniq
    assert_equal 1, embeds.size
    assert_includes embeds.first.source, "iframe without width/height"
    assert_equal :usability, embeds.first.dimension
    assert_equal "nokogiri layout", embeds.first.mechanism
  end

  def test_image_dimensions_and_oversized_sources_are_separate_leads
    write("big.png", "x" * (300 * 1024))
    write("index.html", %(<html><body><img src="big.png"></body></html>))

    leads = Master::Refinements.discover(root: @root)
    performance = leads.select { |lead| lead.dimension == :performance }
    assert_includes performance.map(&:kind), "image_missing_dimensions"
    assert_includes performance.map(&:kind), "image_oversized_without_variants"
    oversized = performance.find { |lead| lead.kind == "image_oversized_without_variants" }
    assert_includes oversized.source, "#{300 * 1024}"
  end

  def test_identical_content_is_a_low_confidence_lead_not_a_deletion_order
    write("a.rb", "VALUE = 1\n")
    write("b.rb", "VALUE = 1\n")

    lead = Master::Refinements.discover(root: @root).find { |item| item.kind == "identical_content" }
    refute_nil lead
    assert_equal :simplicity, lead.dimension
    assert_equal "low", lead.confidence
    assert_match(/canonical owner/, lead.acceptance)
  end

  def test_discovery_is_deterministic_and_bounded
    12.times do |index|
      write("style#{index}.scss", ".x { color: #777; background-color: #777; outline: none; font-size: 10px; }")
    end

    first = Master::Refinements.discover(root: @root, limit: 5)
    second = Master::Refinements.discover(root: @root, limit: 5)
    assert_equal 5, first.size
    assert_equal first.map(&:id), second.map(&:id)
    assert_equal first.map(&:id), first.map(&:id).uniq
  end

  def test_leading_is_judged_on_the_subject_not_on_comment_prose
    write("style.scss", <<~CSS)
      /* 28px rather than a full tap target: a 44px button would cover the photo. */
      .preview .thumb_move,
      .preview .thumb_rm {
        line-height: 1;
      }
      body.hero .hero_copy h2 {
        line-height: 1;
      }
      main#main-content .splash_title {
        line-height: 1;
      }
      .card p {
        line-height: 1.1;
      }
    CSS

    leads = Master::Refinements.discover(root: @root).select { |lead| lead.kind == "tight_body_leading" }
    assert_equal 1, leads.size
    assert_includes leads.first.source, ".card p"
  end

  def test_reserved_container_receipt_is_honoured_only_with_a_stylesheet_reservation
    write("style.scss", <<~CSS)
      .reserved { aspect-ratio: 1 / 1; }
      .bare { display: grid; }
    CSS
    write("reserved.html.erb", %(<div class="reserved">\n  <%# reserved: container %>\n  <img src="a.png">\n</div>\n))
    write("bare.html.erb", %(<div class="bare">\n  <%# reserved: container %>\n  <img src="b.png">\n</div>\n))
    write("plain.html.erb", %(<div class="reserved">\n  <img src="c.png">\n</div>\n))

    paths = Master::Refinements.discover(root: @root)
                                     .select { |lead| lead.kind == "image_missing_dimensions" }
                                     .map(&:path)
    refute_includes paths, "reserved.html.erb"
    assert_includes paths, "bare.html.erb"
    assert_includes paths, "plain.html.erb"
  end

  def test_plain_css_import_is_reported_only_when_the_browser_drops_it_or_repeats_it
    write("leading.css", %(@import url("/styles/tokens.css");\nbody { color: #111; }\n))
    write("late.css", %(body { color: #111; }\n@import url("/styles/tokens.css");\n))
    write("repeated.css", %(@import url("/a.css");\n@import url("/a.css");\n))
    write("partial.scss", %(@import "shared";\n))

    paths = Master::Refinements.discover(root: @root)
                                     .select { |lead| lead.kind == "css_import_chain" }
                                     .map(&:path)
    refute_includes paths, "leading.css"
    assert_includes paths, "late.css"
    assert_includes paths, "repeated.css"
    assert_includes paths, "partial.scss"
  end

  def test_law_fixtures_are_not_leads
    write("test/fixtures/laws/html_img_alt/bad.html", %(<html><body><img src="a.png"></body></html>))
    write("page.html", %(<html><body><img src="b.png" alt="A still"></body></html>))

    paths = Master::Refinements.discover(root: @root).map(&:path)
    refute paths.any? { |path| path.start_with?("test/fixtures/laws/") }
    assert_includes paths, "page.html"
  end

  def test_generated_entry_projections_are_one_owner
    marker = Master::Constitution::ENTRY_BEGIN
    write("CLAUDE.md", "#{marker}\n# entry\nread the constitution\n")
    write("QWEN.md", "#{marker}\n# entry\nread the constitution\n")
    write("notes.md", "# one\nread the constitution\n")
    write("other.md", "# one\nread the constitution\n")

    sources = Master::Refinements.discover(root: @root)
                                 .select { |lead| lead.kind == "identical_content" }
                                 .map(&:source)
    refute sources.any? { |source| source.include?("CLAUDE.md") }
    assert sources.any? { |source| source.include?("notes.md") && source.include?("other.md") }
  end

  def test_erb_controls_are_not_static_accessibility_leads
    write("index.html.erb", %(<html><body><button aria-label="<%= t("go") %>"><%= icon(:play) %></button><a href="x"><%= t("next") %></a></body></html>))

    lead = Master::Refinements.discover(root: @root).find { |item| item.kind == "control_no_accessible_name" }
    assert_nil lead
  end

  def test_cli_refinements_reports_source_acceptance_and_evidence
    write("index.html", %(<html><body><img src="a.png"></body></html>))

    io = StringIO.new
    cli = Master::CLI.new(io: io, root: @root, provider: nil, voice: nil, env: {})
    result = cli.send(:refinements, ["index.html"])

    assert_equal "PASS", result.status
    assert_includes io.string, "image_missing_dimensions"
    assert_includes io.string, "acceptance:"
    assert_includes io.string, "evidence:"
    assert_includes result.reason, "refinement leads"
  end

  def test_cli_refinements_prints_a_shared_detail_once
    write("a.html", %(<html><body><img src="a.png"></body></html>))
    write("b.html", %(<html><body><img src="b.png"></body></html>))

    io = StringIO.new
    cli = Master::CLI.new(io: io, root: @root, provider: nil, voice: nil, env: {})
    result = cli.send(:refinements, %w[a.html b.html])

    assert_equal "PASS", result.status
    lines = io.string.lines.map(&:chomp).reject(&:empty?)
    repeated = lines.tally.select { |_line, count| count > 1 }.keys
    assert_equal ["refinements0:   also: b.html:1"], repeated, "only the location line may repeat"
    assert_includes io.string, "a.html:1"
    assert_includes io.string, "b.html:1"
  end

  def test_cli_refinements_json_is_parseable
    write("index.html", %(<html><body><img src="a.png"></body></html>))

    io = StringIO.new
    cli = Master::CLI.new(io: io, root: @root, provider: nil, voice: nil, env: {})
    result = cli.send(:refinements, ["index.html", "--json"])

    assert_equal "PASS", result.status
    document = JSON.parse(io.string)
    assert_equal 1, document.fetch("schema")
    rows = document.fetch("candidates")
    assert rows.any? { |row| row["kind"] == "image_missing_dimensions" }
    assert rows.all? { |row| row["acceptance"] && row["evidence"] }
  end

  def test_fix_receipt_bounds_refinement_leads
    fix = Master::Fix.allocate
    fix.instance_variable_set(:@refinement_leads, 25.times.map { |index| lead(index) })
    ledger = Class.new do
      attr_reader :receipts

      def initialize
        @receipts = []
      end

      def record(**receipt)
        @receipts << receipt
      end
    end.new
    fix.instance_variable_set(:@ledger, ledger)
    fix.instance_variable_set(:@log, quiet_log)

    fix.send(:record_refinement_leads)
    data = JSON.parse(ledger.receipts.last[:output])

    assert_equal 25, data.fetch("count")
    assert_equal 20, data.fetch("returned")
    assert_equal 20, data.fetch("bound")
    assert_equal 20, data.fetch("leads").size
  end

  def test_refinement_context_is_bounded_and_advisory
    fix = Master::Fix.allocate
    fix.instance_variable_set(:@refinement_leads, 10.times.map { |index| lead(index, path: "a.html") })

    context = fix.send(:refinement_context, ["a.html"])

    assert_includes context, "advisory"
    assert_equal 6, context.lines.grep(/^- /).size
  end

  def test_discovery_never_writes_source
    write("index.html", %(<html><body><img src="a.png"></body></html>))
    write("app.scss", ".a { color: #777; background-color: #777; }")
    before = tree_digest(@root)

    Master::Refinements.discover(root: @root)

    assert_equal before, tree_digest(@root)
  end

  def test_json_shape_is_stable
    write("index.html", %(<html><body><img src="a.png"></body></html>))

    json = JSON.generate(Master::Refinements.discover(root: @root).first(3).map(&:to_h))
    rows = JSON.parse(json)
    assert rows.all? { |row| row.keys.sort == %w[acceptance confidence dimension evidence id kind line mechanism path proposed source].sort }
  end

  private

  def lead(index, path: "a.html")
    Master::Refinements::Candidate.new(
      id: format("%012d", index), dimension: :usability, path:, line: index + 1,
      kind: "test_lead", source: "test", proposed: "test", acceptance: "test",
      evidence: "not observed", confidence: "low", mechanism: "test"
    )
  end

  def write(relative, content)
    full = File.join(@root, relative)
    require "fileutils"
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  def tree_digest(root)
    require "digest"
    Dir.glob("**/*", base: root, flags: File::FNM_DOTMATCH)
       .reject { |path| File.directory?(File.join(root, path)) }
       .sort
       .map { |path| "#{path}\0#{Digest::SHA256.file(File.join(root, path)).hexdigest}" }
       .join
  end
end
