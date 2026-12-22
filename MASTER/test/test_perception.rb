# frozen_string_literal: true

require_relative "helper"
require "zlib"

class TestPerception < Minitest::Test
  include TestHelpers

  # A deterministic fixture image, not a browser rendering.
  def png(width, height)
    chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
    "\x89PNG\r\n\x1a\n".b +
      chunk.call("IHDR", [width, height, 8, 0, 0, 0, 0].pack("NNCCCCC")) +
      chunk.call("IDAT", Zlib.deflate(("\0" * (width + 1)) * height)) +
      chunk.call("IEND", "".b)
  end

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    Master::Perception::FACE_INPUTS.each do |path|
      file = File.join(@dir, path)
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "fixture")
    end
    @ledger = Master::Ledger.new
    @model = ScriptedProvider.new(*2.times.map { say(JSON.generate(status: "PASS", observations: ["fixture observation"])) })
    @runner = Object.new
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      file = argv.find { |a| a.start_with?("--screenshot=") }.split("=", 2).last
      width, height = argv.find { |a| a.start_with?("--window-size=") }.split("=", 2).last.split(",").map(&:to_i)
      File.binwrite(file, fixture.call(width, height))
      ["", 0]
    end
  end

  def teardown = FileUtils.rm_r(@dir)

  def screen_reviewers(status: "PASS")
    3.times.map do |index|
      vote = say(JSON.generate(status: status, observations: ["visible fixture #{index}"],
                               critique_proposals: { o1: %w[remove correct reuse] }))
      replies = if status == "FAIL"
                  first = say(visual_remedy_ballot(1..9))
                  second = say(visual_remedy_ballot(10..18))
                  [vote, vote, first, second] * 2
                else
                  Array.new(4, vote)
                end
      model = ScriptedProvider.new(*replies)
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
  end

  def visual_remedy_ballot(range)
    JSON.generate(range.to_h do |index|
      ["v#{index}", { decision: index % 3 == 2 ? "KEEP" : "REJECT", reason: "fixture remedy #{index}" }]
    end)
  end

  def perception(reviewers: screen_reviewers)
    Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
                           model: @model, runner: @runner, log: quiet_log, reviewers: reviewers)
  end

  if ENV["MASTER_BROWSER_ENGINE_SMOKE"] == "1"
    def test_real_obscura_renders_the_canonical_face
      assert_equal "1", ENV["MASTER_BROWSER_ISOLATED"]
      root = File.realpath(File.join(__dir__, "../.."))
      binary = ENV.fetch("MASTER_OBSCURA_BIN")
      view = Master::Perception.new(root: root, ledger: @ledger, browser: binary,
                                    engine: "obscura", model: nil, log: quiet_log)
      page = Master::Perception::FACE_FILES.first
      files = view.send(:inputs, page)
      hashes = Dir.mktmpdir("master-obscura-smoke-") do |dir|
        files.each { |path, bytes| File.binwrite(File.join(dir, File.basename(path)), bytes) }
        Master::Perception::VIEWPORTS.map do |width, height|
          image = view.send(:capture_image, dir, page, width, height)
          assert_equal [width, height], view.send(:photograph_dimensions, image)
          assert_operator image.bytesize, :>, 1024
          Digest::SHA256.hexdigest(image)
        end
      end
      assert_equal hashes, hashes.uniq
    end
  end

  def test_obscura_screenshots_are_observations_not_acceptance
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      raise "wrong engine" unless argv.include?("/fixture/obscura") && argv.include?("fetch")
      raise "ambient credentials" unless argv.first(2) == ["env", "-i"]
      file = argv.fetch(argv.index("--screenshot") + 1)
      width = argv.find { |arg| arg.start_with?("OBSCURA_SHOT_W=") }.split("=").last.to_i
      height = argv.find { |arg| arg.start_with?("OBSCURA_SHOT_H=") }.split("=").last.to_i
      File.binwrite(file, fixture.call(width, height))
      ["", 0]
    end
    view = Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/obscura",
                                  engine: "obscura", model: @model, runner: @runner,
                                  log: quiet_log, reviewers: screen_reviewers)
    files = Master::Perception::FACE_FILES
    reviews = view.review_pages(files)
    assert_equal reviews, view.review_pages(files)
    assert_equal 2, @model.requests.size
    refute view.candidate_scope?(files)
    assert_equal "obscura", reviews.fetch(files.first).fetch(:engine)
    assert_equal "INCONCLUSIVE", reviews.fetch(files.first).fetch(:status)
    assert_equal files, view.unresolved(files, reviews)
    assert_equal 2, @model.requests.size
    refute @ledger.receipts.last.ok
  end

  def test_default_renderer_preserves_existing_acceptance_lane
    assert_equal "chromium", Master::Perception.default_engine({ "MASTER_CHROME_BIN" => "/chrome" }, "/obscura")
    assert_equal "obscura", Master::Perception.default_engine({}, "/obscura")
    assert_equal "obscura", Master::Perception.default_engine({ "MASTER_OBSCURA_BIN" => "/missing" }, nil)
    assert_equal "chromium", Master::Perception.default_engine({}, nil)
  end

  def test_face_capture_binds_two_images_to_owned_sources
    files = Master::Perception::FACE_FILES
    review = perception.review_pages(files)
    assert_empty perception.unresolved(files, review)
    assert_equal 2, @model.requests.size
    assert_equal [[1280, 800], [390, 844]], review.fetch(files.first).fetch(:views).map { |v| v.fetch(:viewport) }
    @model.requests.each do |request|
      assert request.fetch(:tools).empty?
      assert Base64.strict_decode64(request.fetch(:history).first.fetch(:image_png)).start_with?("\x89PNG".b)
    end
    assert @ledger.receipts.last.ok
    refute_empty @ledger.receipts.last.before
  end

  def test_face_preview_uses_owned_styles_module_and_font_without_network
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "index.html"), '<style></style><script type="module" src="dot_navigation.js"></script><style>@font-face{src:url("/fonts/JetBrainsMonoNerdFont-Regular.woff2")}</style>')
      File.write(File.join(dir, "tokens.css"), ":root { --bg: #000; }")
      File.write(File.join(dir, "dot_navigation.css"), ".dot_nav { color: white; }")
      File.write(File.join(dir, "dot_navigation.js"), "export default class DotNavigation {}")
      perception.send(:stage_face_preview, dir)
      preview = File.read(File.join(dir, "index.html"))
      assert_includes preview, ":root { --bg: #000; }"
      assert_includes preview, ".dot_nav { color: white; }"
      assert_includes preview, '<script type="module">export default class DotNavigation {}</script>'
      refute_includes preview, "/fonts/"
    end
  end

  def test_script_beside_an_entry_page_cannot_disappear_from_review
    dir = File.join(@dir, "STUDIO", "demo")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "index.html"), '<script src="sequencer.js"></script>')
    File.write(File.join(dir, "sequencer.js"), '"use strict";')
    files = ["STUDIO/demo/sequencer.js"]
    view = perception

    assert_equal files, Master::Perception.targets(files, root: @dir)
    assert_equal files, view.unresolved(files, view.review_pages(files))
    assert_equal files, view.unresolved(files, { "STUDIO/demo/index.html" => { status: "PASS" } })
  end

  def test_face_resolution_requires_current_group_evidence_or_individual_pass
    files = Master::Perception::FACE_FILES
    view = perception
    review = view.review_pages(files)
    assert_empty view.unresolved(files, review)
    assert_equal [files.last], view.unresolved(files, review.merge(files.last => { status: "FAIL" }))
    assert_equal files.drop(1), view.unresolved(files, { files.first => { status: "PASS" } })
    assert_equal [files.last], view.unresolved(files, {
      files.first => { status: "PASS" }, files[1] => { status: "PASS" }
    })
    File.write(File.join(@dir, files.last), "changed after review")
    assert_equal files, view.unresolved(files, review)
  end

  def rails_fixture
    scope = "RAILS/brgen/app/views/home/index.html.erb"
    [scope, "RAILS/brgen/test/system/public_navigation_test.rb"].each do |path|
      file = File.join(@dir, path)
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "fixture")
    end
    scope
  end

  def test_rails_home_images_are_fresh_observations_not_release_evidence
    scope = rails_fixture
    fixture = method(:png)
    stub_home_page_captures(fixture)
    view = perception
    result = view.review_pages([scope])
    home = result.fetch("RAILS/brgen:home")
    assert_equal "INCONCLUSIVE", home.fetch(:status)
    assert_equal Master::Perception::VIEWPORTS, home.fetch(:views).map { |v| v.fetch(:viewport) }
    home.fetch(:views).each do |capture|
      council = capture.fetch(:council)
      assert_equal "PASS", council.fetch(:status)
      assert_equal 3, council.fetch(:models).values.uniq.size
      assert_equal council.fetch(:first).keys, council.fetch(:final).keys
    end
    assert_equal 2, @model.requests.size
    assert_equal [scope], view.unresolved([scope], result)
    refute @ledger.receipts.last.ok
    refute_empty @ledger.receipts.last.before
    assert_empty Dir.glob(File.join(@dir, "RAILS", "*.png")), "capture.rb owns published screenshots"
  end

  def stub_home_page_captures(fixture)
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      next ["", 0] if argv == Master::Verification::RAILS_ASSET_BUILD

      raise "unexpected command" unless argv.last == "test/system/public_navigation_test.rb" && cwd.end_with?("/RAILS/brgen")
      dir = argv.find { |arg| arg.start_with?("MASTER_REVIEW_DIR=") }.split("=", 2).last
      Master::Perception::VIEWPORTS.each do |width, height|
        File.binwrite(File.join(dir, "home-#{width}.png"), fixture.call(width, height))
      end
      ["", 0]
    end
  end

  def test_rails_home_defect_remains_actionable_without_full_route_coverage
    scope = rails_fixture
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, **|
      next ["", 0] if argv == Master::Verification::RAILS_ASSET_BUILD

      dir = argv.find { |arg| arg.start_with?("MASTER_REVIEW_DIR=") }.split("=", 2).last
      Master::Perception::VIEWPORTS.each do |width, height|
        File.binwrite(File.join(dir, "home-#{width}.png"), fixture.call(width, height))
      end
      ["", 0]
    end
    view = perception(reviewers: remedy_reviewers)
    reviews = view.review_pages([scope])
    assert_equal "FAIL", reviews.fetch("RAILS/brgen:home").fetch(:status)
    assert_equal [scope], view.unresolved([scope], reviews)
    refute @ledger.receipts.last.ok
  end

  def test_rails_home_build_failure_prevents_capture
    scope = rails_fixture
    @runner.define_singleton_method(:capture) do |argv, **|
      raise "capture ran after failed build" unless argv == Master::Verification::RAILS_ASSET_BUILD
      ["build failed", 1]
    end
    result = perception.review_pages([scope]).fetch("RAILS/brgen:home")
    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_match(/stylesheet build failed/, result.fetch(:reason))
    assert_empty @model.requests
  end

  def test_rails_home_missing_images_never_reach_model
    scope = rails_fixture
    @runner.define_singleton_method(:capture) { |*, **| ["", 0] }
    result = perception.review_pages([scope]).fetch("RAILS/brgen:home")
    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_empty @model.requests
    refute @ledger.receipts.last.ok
  end

  def test_screenshot_council_challenges_independent_observations_on_same_image
    reviewers = screen_reviewers
    files = Master::Perception::FACE_FILES
    view = perception(reviewers: reviewers)
    review = view.review_pages(files)
    assert_empty view.unresolved(files, review)
    review.fetch(files.first).fetch(:views).each do |capture|
      council = capture.fetch(:council)
      assert_equal "PASS", council.fetch(:status)
      assert_equal 3, council.fetch(:models).values.uniq.size
      reviewers.each do |model|
        rounds = model.requests.group_by do |request|
          Digest::SHA256.hexdigest(Base64.strict_decode64(request.fetch(:history).first.fetch(:image_png)))
        end.fetch(capture.fetch(:sha256))
        first = rounds.find { |request| request.fetch(:history).first.fetch(:text).include?("Assess independently") }
        final = rounds.find { |request| request.fetch(:history).first.fetch(:text).include?("Challenge these peer observations") }
        refute_nil first, "each image needs an independent first observation"
        refute_nil final, "each image needs a challenged second observation"
        assert_equal first.fetch(:history).first.fetch(:image_png), final.fetch(:history).first.fetch(:image_png)
        assert_equal capture.fetch(:sha256), Digest::SHA256.hexdigest(Base64.strict_decode64(first.fetch(:history).first.fetch(:image_png)))
      end
    end
  end

  def test_parallel_viewport_captures_overlap_and_keep_input_order
    dir = @dir
    fixture = method(:png)
    lock = Mutex.new
    state = { in_flight: 0, max: 0 }
    @runner.define_singleton_method(:capture) do |argv, **|
      file = argv.find { |a| a.start_with?("--screenshot=") }.split("=", 2).last
      width, height = argv.find { |a| a.start_with?("--window-size=") }.split("=", 2).last.split(",").map(&:to_i)
      lock.synchronize do
        state[:in_flight] += 1
        state[:max] = [state[:max], state[:in_flight]].max
      end
      sleep 0.05
      File.binwrite(file, fixture.call(width, height))
      lock.synchronize { state[:in_flight] -= 1 }
      ["", 0]
    end
    files = Master::Perception::FACE_FILES
    with_concurrency(2) do
      face = perception.review_pages(files).fetch(files.first)
      assert_equal Master::Perception::VIEWPORTS, face.fetch(:views).map { |view| view.fetch(:viewport) }
      assert_operator state[:max], :>, 1, "independent viewport captures should overlap"
    end
  end

  def test_page_and_photograph_reviews_run_in_parallel_and_fill_every_key
    view = perception
    lock = Mutex.new
    state = { in_flight: 0, max: 0 }
    observer = lambda do |path|
      lock.synchronize do
        state[:in_flight] += 1
        state[:max] = [state[:max], state[:in_flight]].max
      end
      sleep 0.05
      lock.synchronize { state[:in_flight] -= 1 }
      { status: "INCONCLUSIVE", reason: "#{path} observed" }
    end
    view.define_singleton_method(:review) { |page| observer.call(page) }
    view.define_singleton_method(:review_photograph) { |path| observer.call(path) }
    with_concurrency(2) do
      reviews = view.review_owned_pages(%w[a.html b.html], %w[c.png d.png])
      assert_equal %w[a.html b.html c.png d.png], reviews.keys
      assert_operator state[:max], :>, 1, "independent page and photograph reviews should overlap"
    end
    assert_equal 0, state[:in_flight]
  end

  def with_concurrency(limit)
    old = ENV["MASTER_CONCURRENCY"]
    ENV["MASTER_CONCURRENCY"] = String(limit)
    yield
  ensure
    old ? ENV["MASTER_CONCURRENCY"] = old : ENV.delete("MASTER_CONCURRENCY")
  end

  def test_screenshot_cannot_pass_without_independent_reviewers
    files = Master::Perception::FACE_FILES
    view = perception(reviewers: nil)
    review = view.review_pages(files)
    assert_equal files, view.unresolved(files, review)
    assert_equal "PASS", review.fetch(files.first).fetch(:views).first.fetch(:observation_status)
    refute @ledger.receipts.last.ok
  end

  def test_screenshot_council_dissent_keeps_gate_unresolved
    files = Master::Perception::FACE_FILES
    reviewers = screen_reviewers
    reviewers[0] = screen_reviewers(status: "INCONCLUSIVE").first
    view = perception(reviewers: reviewers)
    review = view.review_pages(files)
    assert_equal files, view.unresolved(files, review)
    refute @ledger.receipts.last.ok
  end

  def test_document_reference_uses_local_structure_without_copying_text
    view = perception
    source = "<h1>Letter</h1><p>Text</p><footer>Sender</footer>"
    name = "BIZ/letter.html"
    assert view.send(:document_reference, name, source)[:gap]
    dir = File.join(@dir, "BIZ/__templates")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "a.html"), "<h1>Title</h1><figure></figure>")
    File.write(File.join(dir, "b.html"), source.sub("Sender", "Private"))
    File.symlink(File.join(dir, "b.html"), File.join(dir, "0.html"))
    result = view.send(:document_reference, name, source)
    assert_equal "BIZ/__templates/b.html", result[:path]
    assert_equal 0, result[:distance]
    refute JSON.generate(result).include?("Private")
  end

  def test_document_print_requires_every_page
    view = perception
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      if argv.include?("pdfinfo")
        ["Pages: 2\n", 0]
      elsif argv.first == "pdftoppm"
        File.binwrite("#{argv.last}.png", fixture.call(64, 96))
        ["", 0]
      else
        path = argv.find { |arg| arg.start_with?("--print-to-pdf=") }.split("=", 2).last
        File.write(path, "synthetic PDF")
        ["", 0]
      end
    end
    view.define_singleton_method(:critique) do |_bytes, _page, _size, instruction:|
      { status: instruction.include?("page 2 of 2") ? "FAIL" : "PASS" }
    end
    result = view.send(:document_print, "BIZ/letter.html", "<p>Example</p>")
    assert_equal 2, result[:page_count]
    assert_equal "FAIL", result[:status]
    @runner.define_singleton_method(:capture) { |*_, **_| ["", 1] }
    assert_equal "INCONCLUSIVE", view.send(:document_print, "BIZ/letter.html", "")[:status]
  end

  def test_document_geometry_is_scoped_bounded_and_fail_closed
    view = perception
    assert view.send(:document_page?, "BIZ/letter.html")
    %w[anmeldelse.html klage.html ./brev.htm letter.html].each { |path| assert view.send(:document_page?, path) }
    refute view.send(:document_page?, "STUDIO/letter.html")
    refute view.send(:document_page?, "newsletter.html")
    fixture = "<p>Example</p><hr><p>Example</p>"
    payload = Base64.strict_encode64(JSON.generate(width: 390, overflow: false, blocks: [{ lengths: [7] }], boundaries: 1))
    @runner.define_singleton_method(:capture) do |argv, cwd:, timeout:|
      raise unless argv.include?("--dump-dom") && argv.none? { |arg| arg.start_with?("--screenshot=") }
      ["<body>metrics:#{payload}</body>", 0]
    end
    Dir.mktmpdir do |dir|
      result = view.send(:document_metrics, dir, fixture, 390, 844)
      assert_equal 1, result.dig(:screen, "boundaries")
      payload = Base64.strict_encode64(JSON.generate(result[:screen].merge("overflow" => true)))
      assert_match(/overflow/, view.send(:document_metrics, dir, fixture + "<hr>", 390, 844)[:gap])
      refute view.send(:usable_geometry?, result[:screen].except("overflow"), 390)
      refute view.send(:usable_geometry?, result[:screen].merge("blocks" => [{ "lengths" => [0] }]), 390)
      assert view.send(:document_metrics, dir, fixture, 1280, 800)[:gap]
      assert view.send(:document_metrics, dir, "x" * 2_000_001, 390, 844)[:gap]
    end
  end

  def test_editorial_review_is_scoped_to_documents
    view = perception
    %w[BIZ/letter.html STUDIO/demo.html].each do |page|
      view.send(:critique, "fixture", page, [390, 844])
    end
    letter, demo = @model.requests.map { |request| request.fetch(:history).first.fetch(:text) }
    ["Judicial typographer", "Magazine art director", "Swiss designer", "Book designer",
     "Japanese minimalist"].each do |lens|
      assert_includes letter, lens
      refute_includes demo, lens
    end
  end

  def test_document_checks_cannot_hide_missing_evidence_or_visible_defects
    view = perception
    checks = %w[hierarchy spacing legibility restraint].to_h { |key| [key, "PASS"] }
    refs = checks.keys.each_with_index.to_h { |key, i| [key, "o#{i + 1}"] }
    notes = ["Subject precedes details", "Indent separates paragraphs", "Body has clear contrast", "No competing rules"]
    review = lambda do |values, evidence = refs, observations = notes|
      reply = say(JSON.generate(status: "PASS", observations: observations, document_checks: values,
                                 document_evidence: evidence))
      view.send(:visual_reply, reply, document: true).fetch(:status)
    end
    assert_equal "PASS", review.call(checks)
    assert_equal "INCONCLUSIVE", review.call(checks, nil)
    assert_equal "INCONCLUSIVE", review.call(checks, refs.merge("spacing" => "o9"))
    assert_equal "INCONCLUSIVE", review.call(checks, refs.merge("spacing" => "o1"))
    assert_equal "INCONCLUSIVE", review.call(checks, refs, ["OK", " ok ", *notes.last(2)])
    assert_equal "FAIL", review.call(checks.merge("spacing" => "FAIL"), nil)
    assert_equal "INCONCLUSIVE", review.call(nil)
    assert_equal "INCONCLUSIVE", review.call(checks.except("spacing"))
    assert_equal "INCONCLUSIVE", review.call(checks.merge("spacing" => true))
    assert_equal "FAIL", review.call({ "spacing" => "FAIL" })
  end

  def test_visual_proposals_preserve_every_defect_and_record_invalid_remedies
    view = perception
    data = { status: "FAIL", observations: ["clipped header", "unreadable label", "overlap"],
             critique_proposals: { o1: %w[remove correct reuse], o2: ["same", " SAME ", "other"] } }
    result = view.send(:visual_reply, say(JSON.generate(data)))
    assert_equal "FAIL", result.fetch(:status)
    alternatives = result.fetch(:critique_proposals)
    assert_equal %w[o1 o2 o3], alternatives.keys
    assert_equal "clipped header", alternatives.fetch("o1").fetch(:observation)
    assert_equal %w[remove correct reuse], alternatives.fetch("o1").fetch(:proposals)
    assert alternatives.fetch("o2").key?(:proposal_gap)
    assert alternatives.fetch("o3").key?(:proposal_gap)
    refute alternatives.fetch("o2").key?(:proposals)
  end

  def test_visible_defects_are_distinct_from_missing_proof_and_not_polled
    files = Master::Perception::FACE_FILES
    reviewers = remedy_reviewers
    view = perception(reviewers: reviewers)
    first = view.review_pages(files)
    assert_equal "FAIL", first.fetch(files.first).fetch(:status)
    first.fetch(files.first).fetch(:views).each do |capture|
      capture.fetch(:council).fetch(:final).each_value do |judgment|
        assert_equal %w[remove correct reuse], judgment.dig(:critique_proposals, "o1", :proposals)
      end
    end
    assert_visual_remedy_reviews(first.fetch(files.first).fetch(:views), reviewers)
    assert_includes @ledger.receipts.last.output, "critique_proposals"
    assert_equal files, view.unresolved(files, first)
    assert_equal first, view.review_pages(files)
    assert_equal 2, @model.requests.size
    assert reviewers.all? { |model| model.requests.size == 8 }
    assert_equal 1, @ledger.receipts.size
    File.write(File.join(@dir, files.last), "changed")
    view.review_pages(files)
    assert_operator @model.requests.size, :>, 2
  end

  # Reviewers answer by prompt content, not call order: parallel viewport
  # reviews may interleave, so a ballot must carry its own candidate range.
  def remedy_reviewers
    first = visual_remedy_ballot(1..9)
    second = visual_remedy_ballot(10..18)
    vote = JSON.generate(status: "FAIL", observations: ["visible fixture"],
                         critique_proposals: { o1: %w[remove correct reuse] })
    3.times.map do |index|
      model = Object.new
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model.define_singleton_method(:requests) { @requests ||= [] }
      model.define_singleton_method(:chat) do |system:, history:, tools:|
        requests << { system: system, history: history.dup, tools: tools }
        text = history.first.fetch(:text)
        reply = if text.include?("Compare the proposed remedies")
                  text.include?("v10") ? second : first
                else
                  vote
                end
        { text: reply, calls: [] }
      end
      model
    end
  end

  def assert_visual_remedy_reviews(views, reviewers)
    views.each do |capture|
      review = capture.fetch(:alternative_review)
      assert review.fetch(:complete)
      assert_equal 18, review.fetch(:candidates).size
      assert_equal %w[v2 v5 v8 v11 v14 v17], review.fetch(:qualified)
      assert review.fetch(:ballots).values.all? { |votes| votes.size == 18 }
      assert_equal "first", review.dig(:candidates, "v1", :phase)
      assert_equal "final", review.dig(:candidates, "v18", :phase)
      reviewers.each do |model|
        ballots = model.requests.select do |request|
          request.fetch(:history).first.fetch(:text).include?("Compare the proposed remedies") &&
            Digest::SHA256.hexdigest(Base64.strict_decode64(request.fetch(:history).first.fetch(:image_png))) == capture.fetch(:sha256)
        end
        assert_equal 2, ballots.size
        assert ballots.all? { |request| request[:tools].empty? }
      end
    end
  end

  def test_visual_remedy_gap_preserves_defect_and_prevents_qualification
    view = perception(reviewers: nil)
    observation = { status: "FAIL", critique_proposals: { "o1" => { observation: "clipped", proposals: %w[remove correct reuse] } } }
    review = view.send(:visual_alternative_review, png(3, 4), [3, 4], observation, {})
    refute review.fetch(:complete)
    assert_equal 3, review.fetch(:candidates).size
    assert_empty review.fetch(:qualified)
    assert review.fetch(:gaps).key?("reviewers")
  end

  def test_photograph_is_reviewed_directly_without_certifying_likeness
    path = "portrait.png"
    bytes = png(3, 4)
    File.binwrite(File.join(@dir, path), bytes)
    review = perception.review_pages([path]).fetch(path)
    assert_equal "INCONCLUSIVE", review.fetch(:status)
    assert_equal [path], perception.unresolved([path], {path => review})
    assert_equal 1, @model.requests.size
    request = @model.requests.first.fetch(:history).first
    assert_equal bytes, Base64.strict_decode64(request.fetch(:image_png))
    assert_includes request.fetch(:text), "intentional white backgrounds"
    assert_equal Digest::SHA256.hexdigest(bytes), review.fetch(:photographic_observation).fetch(:sha256)
    refute @ledger.receipts.last.ok
  end

  def test_photo_council_reviews_same_bytes_twice_without_claiming_acceptance
    path = "portrait.png"
    bytes = png(3, 4)
    File.binwrite(File.join(@dir, path), bytes)
    reviewers = 3.times.map do |index|
      vote = say(JSON.generate(decision: "KEEP", reason: "visible fixture #{index}"))
      model = ScriptedProvider.new(vote, vote)
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    review = Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
                                    model: @model, runner: @runner, log: quiet_log,
                                    reviewers: reviewers).review_pages([path]).fetch(path)
    council = review.fetch(:editorial_council)
    assert_equal "REVIEWED", council.fetch(:status)
    assert_equal 3, council.fetch(:models).values.uniq.size
    assert_equal Digest::SHA256.hexdigest(bytes), council.fetch(:sha256)
    council.fetch(:final).each_value do |vote|
      assert_equal "image_input_hash", vote.fetch("evidence_class")
      assert_equal [Digest::SHA256.hexdigest(bytes)], vote.dig("evidence", "sha256")
      assert_equal [[3, 4]], vote.dig("evidence", "dimensions")
    end
    reviewers.each { |model| assert_photo_reviews(model, bytes) }
    assert_equal "INCONCLUSIVE", review.fetch(:status)
    refute @ledger.receipts.last.ok
  end

  def test_complete_photo_observation_reused_until_image_changes
    path = "portrait.png"
    File.binwrite(File.join(@dir, path), png(3, 4))
    reviewers = 3.times.map do |index|
      vote = say(JSON.generate(decision: "KEEP", reason: "visible fixture #{index}"))
      model = ScriptedProvider.new(*Array.new(4, vote))
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    view = perception(reviewers: reviewers)
    first = view.review_pages([path])
    assert_equal first, view.review_pages([path])
    assert_equal 1, @model.requests.size
    assert reviewers.all? { |model| model.requests.size == 2 }
    assert_equal 1, @ledger.receipts.size
    File.binwrite(File.join(@dir, path), png(4, 3))
    second = view.review_pages([path])
    refute_equal first, second
    assert_equal "INCONCLUSIVE", second.fetch(path).fetch(:status)
    assert_equal 2, @model.requests.size
    assert reviewers.all? { |model| model.requests.size == 4 }
  end

  def assert_photo_reviews(model, bytes)
    assert_equal 2, model.requests.size
    model.requests.each do |request|
      assert_equal bytes, Base64.strict_decode64(request.fetch(:history).first.fetch(:image_png))
    end
    assert_includes model.requests.last.fetch(:history).first.fetch(:text), "Challenge these peer observations"
  end

  def test_collection_recommends_only_shortlisted_actual_images
    paths = %w[one.png two.png]
    images = [png(3, 4), png(4, 3)]
    paths.zip(images).each { |path, bytes| File.binwrite(File.join(@dir, path), bytes) }
    ballot = say(JSON.generate(c1: { decision: "KEEP", reason: "clear framing" },
                               c2: { decision: "REJECT", reason: "unhelpful framing" }))
    reviewers = 3.times.map do |index|
      model = ScriptedProvider.new(ballot, ballot)
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    editor = ScriptedProvider.new(say(JSON.generate(selected: "c1", reason: "clearer framing")))
    view = Master::Perception.new(root: @dir, ledger: @ledger, browser: nil,
                                  model: editor, reviewers: reviewers, log: quiet_log)
    result = view.compare_photographs(paths)
    assert_equal "RECOMMENDED", result.fetch(:editorial_status)
    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_equal ["c1"], result.fetch(:shortlist)
    assert_equal "c1", result.fetch(:selected).fetch("selected")
    reviewers.each { |reviewer| assert_collection_reviews(reviewer, images) }
    assert_equal [images.first], editor.requests.first.fetch(:history).first.fetch(:image_pngs).map { |encoded| Base64.strict_decode64(encoded) }
    refute @ledger.receipts.last.ok
  end

  def assert_collection_reviews(reviewer, images)
    assert_equal 2, reviewer.requests.size
    reviewer.requests.each do |request|
      assert_equal images, request.fetch(:history).first.fetch(:image_pngs).map { |encoded| Base64.strict_decode64(encoded) }
    end
  end

  def test_photographic_replies_accept_a_fenced_json_block_like_the_council
    fenced = ->(data) { say("```json\n#{JSON.generate(data)}\n```") }
    path = "portrait.png"
    File.binwrite(File.join(@dir, path), png(3, 4))
    reviewers = 3.times.map do |index|
      vote = fenced.call(decision: "KEEP", reason: "visible fixture #{index}")
      model = ScriptedProvider.new(vote, vote)
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    review = Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
                                    model: @model, runner: @runner, log: quiet_log,
                                    reviewers: reviewers).review_pages([path]).fetch(path)
    assert_equal "REVIEWED", review.fetch(:editorial_council).fetch(:status)

    File.binwrite(File.join(@dir, "two.png"), png(4, 3))
    ballot = fenced.call(c1: { decision: "KEEP", reason: "clear" }, c2: { decision: "REJECT", reason: "weak" })
    voters = 3.times.map do |index|
      model = ScriptedProvider.new(ballot, ballot)
      model.define_singleton_method(:label) { "voter:#{index}" }
      model
    end
    editor = ScriptedProvider.new(fenced.call(selected: "c1", reason: "clearer framing"))
    view = Master::Perception.new(root: @dir, ledger: @ledger, browser: nil, model: editor, reviewers: voters, log: quiet_log)
    assert_equal "RECOMMENDED", view.compare_photographs([path, "two.png"]).fetch(:editorial_status)
  end

  def test_comparison_rejects_duplicate_image_content
    paths = %w[one.png two.png]
    paths.each { |path| File.binwrite(File.join(@dir, path), png(3, 4)) }
    reviewers = 3.times.map do |index|
      model = ScriptedProvider.new
      model.define_singleton_method(:label) { "fixture:#{index}" }
      model
    end
    view = Master::Perception.new(root: @dir, ledger: @ledger, browser: nil,
                                  model: @model, reviewers: reviewers, log: quiet_log)
    result = view.compare_photographs(paths)
    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_includes result.fetch(:reason), "distinct image content"
    assert_empty @model.requests
    reviewers.each { |model| assert_empty model.requests }
  end

  def test_photo_council_cannot_use_the_same_model_three_times
    path = "portrait.png"
    File.binwrite(File.join(@dir, path), png(3, 4))
    review = Master::Perception.new(root: @dir, ledger: @ledger, browser: "/fixture/browser",
                                    model: @model, runner: @runner, log: quiet_log,
                                    reviewers: [@model, @model, @model]).review_pages([path]).fetch(path)
    assert_equal "INCONCLUSIVE", review.fetch(:editorial_council).fetch(:status)
    assert_equal 1, @model.requests.size
  end

  def test_invalid_photograph_never_reaches_model
    path = "broken.png"
    File.write(File.join(@dir, path), "not an image")
    review = perception.review_pages([path]).fetch(path)
    assert_equal "INCONCLUSIVE", review.fetch(:status)
    assert_empty @model.requests
  end

  def test_failed_capture_never_reaches_model
    @runner.define_singleton_method(:capture) { |*, **| ["failed", 1] }
    files = Master::Perception::FACE_FILES
    review = perception.review_pages(files)
    assert_equal files, perception.unresolved(files, review)
    assert_empty @model.requests
    refute @ledger.receipts.last.ok
  end

  def test_self_contained_page_can_clear_perceptual_gate
    File.write(File.join(@dir, "page.html"), '<!doctype html><html lang="en"><head><meta charset="utf-8"><style>p { color: #222; }</style></head><body><p>Example</p></body></html>')
    review = perception.review_pages(["page.html"])
    assert_empty perception.unresolved(["page.html"], review)
    assert @ledger.receipts.last.ok
    assert_equal 2, @model.requests.size
  end

  def test_unknown_dependencies_cannot_clear_perceptual_gate
    File.write(File.join(@dir, "page.html"), '<link rel="stylesheet" href="page.css"><p>Example</p>')
    review = perception.review_pages(["page.html"])
    assert_equal ["page.html"], perception.unresolved(["page.html"], review)
    refute @ledger.receipts.last.ok
  end

  def test_offline_letter_supports_print_and_embedded_fonts_only
    header = "wOFF" + [0, 44].pack("NN") + ("\0" * 32)
    font = Base64.strict_encode64(header)
    letter = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <meta name="color-scheme" content="only light">
      <!-- font license -->
      <style>
      @font-face { src: url(data:font/woff;base64,#{font}) format("woff"); }
      main { padding: clamp(2em, 8vw, 5em); }
      @page { size: A4; }
      @media print { main { padding: 0; } }
      </style>
      <main contenteditable="plaintext-only" spellcheck="false" aria-label="Edit"><p>Letter</p></main>
    HTML
    view = perception
    assert view.send(:self_contained?, letter)
    refute view.send(:self_contained?, letter.sub(font, "AAAA"))
    refute view.send(:self_contained?, letter.sub("data:font/woff;base64,#{font}", "other.woff"))
    refute view.send(:self_contained?, letter.sub("@page", '@import "other.css"; @page'))
    refute view.send(:self_contained?, letter.sub("font license", "end --><script>run()</script><!--"))
  end

  def test_other_static_page_dependencies_fail_closed
    examples = [
      '<img src="photo.png">', '<script>fetch("data.json")</script>',
      '<style>@import "page.css";</style>', '<style>p { background: url(photo.png); }</style>',
      '<p style="background: &#117;rl(photo.png)">Example</p>',
      '<iframe src="page.html"></iframe>', '<p onclick="run()">Example</p>',
      '<meta http-equiv="refresh" content="0;url=other.html">', '<svg><image href="photo.png"/></svg>'
    ]
    examples.each do |html|
      refute perception.send(:self_contained?, html), html
    end
  end

  def test_changed_inputs_invalidate_capture
    dir = @dir
    fixture = method(:png)
    @runner.define_singleton_method(:capture) do |argv, **|
      file = argv.find { |a| a.start_with?("--screenshot=") }.split("=", 2).last
      width, height = argv.find { |a| a.start_with?("--window-size=") }.split("=", 2).last.split(",").map(&:to_i)
      File.binwrite(file, fixture.call(width, height))
      File.write(File.join(dir, "RAILS/master/speech.js"), "changed")
      ["", 0]
    end
    files = Master::Perception::FACE_FILES
    review = perception.review_pages(files)
    assert_equal files, perception.unresolved(files, review)
    refute @ledger.receipts.last.ok
  end
# Convention, not configuration: a script is a surface when something serves
# it, and a changed view photographs the test named after its controller.
def test_a_script_is_a_surface_when_something_serves_it
  File.write(File.join(@dir, "index.html"), "<html></html>")
  File.write(File.join(@dir, "feed.js"), "")
  FileUtils.mkdir_p(File.join(@dir, "lib"))
  File.write(File.join(@dir, "lib/lonely.js"), "")

  assert_equal ["feed.js"], Master::Perception.targets(%w[feed.js lib/lonely.js], root: @dir)
  assert_equal ["app/assets/javascripts/x.js"],
               Master::Perception.targets(%w[app/assets/javascripts/x.js], root: @dir)
  assert_empty Master::Perception.targets(%w[lib/lonely.js], root: @dir)
end

def test_a_changed_view_photographs_the_test_named_after_its_controller
  system = File.join(@dir, "RAILS/brgen/test/system")
  FileUtils.mkdir_p(system)
  %w[public_navigation_test.rb dating_swipe_test.rb feed_compose_media_test.rb].each do |name|
    File.write(File.join(system, name), "")
  end
  perception = Master::Perception.allocate
  perception.instance_variable_set(:@root, @dir)

  tests = perception.send(:rails_tests_for, "RAILS/brgen",
                          ["RAILS/brgen/app/views/dating/index.html.erb"])

  assert_equal ["test/system/public_navigation_test.rb", "test/system/dating_swipe_test.rb"], tests
end
end
