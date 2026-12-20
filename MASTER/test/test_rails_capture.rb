# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/rails/operator/capture"

class TestRailsCapture < Minitest::Test
  include TestHelpers

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    @ledger = Master::Ledger.new
  end

  def teardown = FileUtils.rm_r(@dir)

  def test_route_shapes_collapse_records_but_keep_actions
    shape = Master::RailsCapture.method(:shape)
    assert_equal "brgen.no/posts/:id", shape.call("http://brgen.no:3921/posts/123")
    assert_equal "brgen.no/posts/:id", shape.call("http://brgen.no/posts/2003?page=2")
    assert_equal "brgen.no/posts/new", shape.call("http://brgen.no/posts/new")
    assert_equal "brgen.no/ports/:id", shape.call("http://brgen.no/ports/21-demo-port20")
    assert_equal "markedsplass.brgen.no/", shape.call("http://markedsplass.brgen.no/")
    assert_equal "brgen.no/posts/:id", shape.call("http://brgen.no/posts/sol-pa-floyen-verdt-hele-turen")
    assert_equal "brgen.no/link-previews", shape.call("http://brgen.no/link-previews")
    assert_equal "brgen.no/saved_searches", shape.call("http://brgen.no/saved_searches")
  end

  def test_only_safe_same_site_links_are_followed
    same = Master::RailsCapture.method(:same_site?)
    assert same.call("http://tv.brgen.no:3921/channels", "brgen.no")
    assert same.call("http://brgen.no/", "brgen.no")
    refute same.call("https://example.com/", "brgen.no")
    refute same.call("http://notbrgen.no/", "brgen.no")
    refute same.call("http://brgen.no/session/destroy", "brgen.no")
    refute same.call("http://brgen.no/logout", "brgen.no")
    refute same.call("http://brgen.no/feed.rss", "brgen.no")
    refute same.call("mailto:post@brgen.no", "brgen.no")
  end

  def test_crawl_visits_every_host_before_going_deep
    capture = Master::RailsCapture.allocate
    pages = [{ final_url: "http://brgen.no/" }, { final_url: "http://brgen.no/posts" }]
    queue = %w[http://brgen.no/posts/a-b/comments http://brgen.no/events http://tv.brgen.no/channels http://tv.brgen.no/]
    order = 4.times.map { capture.send(:next_url, queue, pages) }
    assert_equal %w[http://tv.brgen.no/ http://tv.brgen.no/channels http://brgen.no/events http://brgen.no/posts/a-b/comments], order
  end

  def test_shared_paths_on_other_hosts_wait_and_links_stay_local
    capture = Master::RailsCapture.allocate
    pages = [{ final_url: "http://brgen.no/" }, { final_url: "http://brgen.no/communities" }]
    queue = %w[http://tv.brgen.no/communities http://brgen.no/events]
    assert_equal "http://brgen.no/events", capture.send(:next_url, queue, pages)
    assert_equal "http://markedsplass.brgen.no:4123/listings", capture.send(:local, "https://markedsplass.brgen.no/listings?page=2#top", 4123)
  end

  # A page whose published screenshot repeats an earlier one is kept once and
  # names the page it repeats; a different page keeps its own screenshot.
  def test_near_identical_published_screenshots_are_kept_once
    requires "vips"
    require "vips"
    FileUtils.mkdir_p(File.join(@dir, "RAILS", "city", "bin"))
    File.write(File.join(@dir, "RAILS", "city", "bin", "rails"), "")
    File.write(File.join(@dir, "RAILS", "apps.yml"), "apps:\n  city:\n    domain: city.no\n")
    FileUtils.mkdir_p(File.join(@dir, "RAILS", "test", "screenshots"))
    grey = Vips::Image.black(390, 844).add(200).cast(:uchar)
    { "a" => grey, "b" => grey.add(0.2).cast(:uchar), "c" => grey.draw_rect(20, 0, 0, 390, 400, fill: true) }.each do |name, image|
      image.write_to_file(File.join(@dir, "RAILS", "test", "screenshots", "screenshot_city_#{name}.png"))
    end
    pages = %w[a b c].map { { tracked: "RAILS/test/screenshots/screenshot_city_#{_1}.png" } }
    Master::RailsCapture.new(root: @dir, app: "RAILS/city", ledger: @ledger).send(:dedupe, pages)

    assert_equal ["RAILS/test/screenshots/screenshot_city_a.png", nil, "RAILS/test/screenshots/screenshot_city_c.png"], pages.map { _1[:tracked] }
    assert_equal "RAILS/test/screenshots/screenshot_city_a.png", pages[1][:duplicate_of]
    refute File.exist?(File.join(@dir, "RAILS", "test", "screenshots", "screenshot_city_b.png"))
  end

  # A crawl cut short by its page limit cannot tell an obsolete screenshot
  # from one it never reached, so nothing is deleted; a complete crawl deletes.
  def test_only_a_complete_crawl_deletes_screenshots_it_did_not_make
    FileUtils.mkdir_p(File.join(@dir, "RAILS", "city", "bin"))
    File.write(File.join(@dir, "RAILS", "city", "bin", "rails"), "")
    File.write(File.join(@dir, "RAILS", "apps.yml"), "apps:\n  city:\n    domain: city.no\n")
    FileUtils.mkdir_p(File.join(@dir, "RAILS", "test", "screenshots"))
    old = File.join(@dir, "RAILS", "test", "screenshots", "screenshot_city_city_no_old.png")
    foreign = File.join(@dir, "RAILS", "test", "screenshots", "screenshot_city_signed_in_page.png")
    File.write(foreign, "png")
    [[false, true], [true, false]].each do |complete, survives|
      File.write(old, "png")
      capture = Master::RailsCapture.new(root: @dir, app: "RAILS/city", ledger: @ledger, server: Struct.new(:port).new(1), browser: Object.new)
      capture.define_singleton_method(:crawl) { |*| @complete = complete; [{ tracked: nil }] }
      capture.define_singleton_method(:dedupe) { |*| nil }
      capture.define_singleton_method(:layer) { |*| [] }
      capture.define_singleton_method(:write_manifest) { |*| File.join(@out, "m.json").tap { File.write(_1, "{}") } }
      outcome = capture.run
      assert_equal ["RAILS/test/screenshots/screenshot_city_city_no_old.png"], outcome[:stale]
      assert_equal survives, File.exist?(old), "complete=#{complete}"
      assert_equal complete ? "PASS" : "INCONCLUSIVE", outcome.fetch(:status)
      assert_equal complete, @ledger.receipts.last.ok
    end
    assert File.exist?(foreign), "a name outside the capture scheme is never deleted"
  end

  def test_real_capture_requires_isolation_and_never_runs_on_production
    capture = Master::RailsCapture.allocate
    capture.instance_variable_set(:@out, File.join(@dir, "capture"))
    Master::ProductionHost.stub(:detected?, true) do
      assert_match(/prohibited/, assert_raises(ArgumentError) { capture.run }.message)
    end
    Master::ProductionHost.stub(:detected?, false) do
      previous = ENV.delete("MASTER_BROWSER_ISOLATED")
      assert_match(/network-isolated/, assert_raises(ArgumentError) { capture.run }.message)
    ensure
      ENV["MASTER_BROWSER_ISOLATED"] = previous
    end
    refute File.exist?(capture.out)
  end

  def test_capture_refuses_wrong_origin_and_http_error_before_observation
    capture = Master::RailsCapture.allocate
    capture.instance_variable_set(:@domain, "city.no")
    capture.instance_variable_set(:@hosts, ["city.no"])
    [["https://outside.example/", 200], ["http://city.no:9876/", 200],
     ["http://unlisted.city.no:1234/", 200], ["http://city.no:1234/", 404]].each do |url, status|
      page = Object.new
      page.define_singleton_method(:command) { |*| }
      page.define_singleton_method(:go_to) { |_| }
      page.define_singleton_method(:url) { url }
      page.define_singleton_method(:network) { Struct.new(:status).new(status) }
      closed = false
      page.define_singleton_method(:close) { closed = true }
      browser = Object.new
      browser.define_singleton_method(:create_page) { page }
      assert_raises(ArgumentError) { capture.send(:visit, browser, "http://city.no:1234/", 390, 844, true, "dark") }
      assert closed
    end
  end

  def test_capture_builds_only_for_an_app_that_owns_a_sass_pipeline
    capture = Master::RailsCapture.allocate
    capture.instance_variable_set(:@app_dir, @dir)
    refute capture.send(:sass_pipeline?)
    lock = File.join(@dir, "Gemfile.lock")
    File.write(lock, "GEM\n  specs:\n    rails (8.0.0)\n")
    refute capture.send(:sass_pipeline?)
    File.write(lock, "GEM\n  specs:\n    dartsass-rails (0.5.1)\n")
    assert capture.send(:sass_pipeline?)
  end

  def test_every_inventory_host_is_a_crawl_root
    FileUtils.mkdir_p(File.join(@dir, "RAILS", "city", "bin"))
    File.write(File.join(@dir, "RAILS", "city", "bin", "rails"), "")
    File.write(File.join(@dir, "RAILS", "apps.yml"), <<~YAML)
      apps:
        city:
          domain: city.no
          mobile:
            city: { android: { package: no.city } }
            dating: { host: dating.city.no }
            radio: { host: radio.city.no }
    YAML
    capture = Master::RailsCapture.new(root: @dir, app: "RAILS/city", ledger: @ledger)
    assert_equal %w[city.no dating.city.no radio.city.no], capture.instance_variable_get(:@hosts)
  end

  def test_slug_names_the_tracked_screenshot_by_host_and_path
    slug = Master::RailsCapture.method(:slug)
    assert_equal "brgen_brgen_no", slug.call("brgen", "http://brgen.no:3921/")
    assert_equal "brgen_markedsplass_brgen_no_listings_new", slug.call("brgen", "http://markedsplass.brgen.no/listings/new")
  end

  def test_unknown_app_or_missing_domain_is_refused
    assert_raises(ArgumentError) { Master::RailsCapture.new(root: @dir, app: "../etc", ledger: @ledger) }
    assert_raises(ArgumentError) { Master::RailsCapture.new(root: @dir, app: "RAILS/brgen", ledger: @ledger) }
  end

  def image(value)
    requires "vips"
    require "vips"
    path = File.join(@dir, "layer-#{value}-#{rand(1_000_000)}.png")
    (Vips::Image.black(8, 6, bands: 3) + value).cast(:uchar).write_to_file(path)
    path
  end

  def test_review_plan_reuses_exact_images_but_keeps_route_state_and_near_matches
    requires "vips"
    require "vips"
    original = image(40)
    duplicate = File.join(@dir, "duplicate.png")
    FileUtils.cp(original, duplicate)
    near = File.join(@dir, "near.png")
    Vips::Image.new_from_file(original).draw_rect([50, 50, 50], 0, 0, 1, 1, fill: true).write_to_file(near)
    pages = [
      { shape: "city.no/a", views: {
        "mobile-dark" => { shots: [original, duplicate], modal: original, ledger: "a-dark.json" },
        "mobile-light" => { shots: [duplicate], ledger: "a-light.json" }
      } },
      { shape: "city.no/b", views: { "mobile-dark" => { shots: [near], ledger: "b.json" } } },
      { shape: "city.no/c", views: { "mobile-dark" => { shots: [duplicate], ledger: "c.json" } } }
    ]

    plan = Master::RailsCapture.allocate.send(:review_plan, pages)
    assert_equal 6, plan[:captures]
    assert_equal 4, plan[:unique]
    group = plan[:groups].find { |entry| entry[:view] == "mobile-dark" && entry[:kind] == "screen" && entry[:representative] == original }
    assert_equal [["city.no/a", 1, "a-dark.json"], ["city.no/a", 2, "a-dark.json"], ["city.no/c", 1, "c.json"]],
                 group[:members].map { |member| member.values_at(:route, :screen, :ledger) }
    assert_equal [{ view: "mobile-dark", first: original, second: near }], plan[:near_first_screens]
    assert plan[:groups].any? { |entry| entry[:kind] == "modal" }
    assert [original, duplicate, near].all? { |file| File.file?(file) }
  end

  def test_png_compression_preserves_pixels_and_never_increases_size
    requires "vips"
    require "vips"
    path = File.join(@dir, "uncompressed.png")
    image = (Vips::Image.black(256, 256, bands: 3) + [30, 90, 160]).cast(:uchar)
    image.pngsave(path, compression: 0)
    before = File.size(path)
    pixels = Vips::Image.new_from_file(path).write_to_memory

    assert Master::RailsCapture.compress_png(path)
    assert_operator File.size(path), :<, before
    assert_equal pixels, Vips::Image.new_from_file(path).write_to_memory

    smaller = File.size(path)
    Master::RailsCapture.compress_png(path)
    assert_operator File.size(path), :<=, smaller
    assert_equal pixels, Vips::Image.new_from_file(path).write_to_memory
    assert_empty Dir[File.join(@dir, "capture-*.png")]
  end

  def test_pixel_check_rejects_colour_changes
    requires "vips"
    require "vips"
    original = (Vips::Image.black(8, 8, bands: 3) + [30, 90, 160]).cast(:uchar)
    changed = (original + [0, 0, 1]).cast(:uchar)
    refute Master::RailsCapture.same_pixels?(original, changed)
  end

  def test_thumbprint_keeps_colour_distinctions
    requires "vips"
    require "vips"
    red = File.join(@dir, "red.png")
    green = File.join(@dir, "green.png")
    base = Vips::Image.black(64, 64, bands: 3)
    (base + [255, 0, 0]).cast(:uchar).write_to_file(red)
    (base + [0, 76, 0]).cast(:uchar).write_to_file(green)
    refute Master::RailsCapture.near?(Master::RailsCapture.thumbprint(red), Master::RailsCapture.thumbprint(green))
  end

  def test_onion_averages_layers_and_spread_marks_disagreement
    agree = Master::Onion.compose([image(40), image(40)], File.join(@dir, "agree"))
    assert_equal [8, 6], agree[:size]
    assert_in_delta 0, agree[:disagreement], 0.01
    assert_in_delta 40, Vips::Image.new_from_file(agree[:onion]).avg, 0.5

    differ = Master::Onion.compose([image(0), image(200)], File.join(@dir, "differ"))
    assert_in_delta 100, Vips::Image.new_from_file(differ[:onion]).avg, 0.5
    assert_in_delta 255, Vips::Image.new_from_file(differ[:spread]).avg, 0.5, "a 100-step drift saturates when amplified"
    assert_operator differ[:disagreement], :>, 30
  end

  def test_onion_needs_two_layers
    assert_raises(ArgumentError) { Master::Onion.compose([image(1)], File.join(@dir, "one")) }
  end

  def ballots(labels, votes, causes = votes.keys)
    roles = Master::Perception::SCREEN_ROLES
    members = roles.each_with_index.to_h do |role, index|
      [role, { "label" => labels[index], "votes" => votes.transform_values { |row| { "decision" => row[index], "reason" => "measured" } } }]
    end
    File.join(@dir, "ballots.json").tap do |file|
      candidates = votes.keys.to_h do |id|
        [id, { "text" => "candidate #{id}", "cause" => causes.include?(id) ? "_x.scss:1 measured by probe" : "" }]
      end
      File.write(file, JSON.generate(candidates:, members:))
    end
  end

  def cli
    Master::CLI.new(io: StringIO.new, root: @dir, provider: nil, voice: nil)
  end

  def test_tally_qualifies_two_keeps_without_a_veto
    file = ballots(%w[a b c], "c1" => %w[KEEP KEEP INCONCLUSIVE], "c2" => %w[KEEP KEEP REJECT],
                              "c3" => %w[KEEP INCONCLUSIVE INCONCLUSIVE])
    runner = cli
    outcome = runner.send(:council_tally, [file])
    assert_equal "PASS", outcome.status
    assert_match "1 of 3 candidates qualified", outcome.reason
    receipt = runner.instance_variable_get(:@ledger).receipts.last
    assert_equal "screen_council", receipt.tool
    assert_equal ["c1"], JSON.parse(receipt.output).fetch("qualified")
  end

  def test_tally_never_qualifies_a_candidate_without_a_measured_cause
    file = ballots(%w[a b c], { "c1" => %w[KEEP KEEP KEEP], "c2" => %w[KEEP KEEP KEEP] }, %w[c1])
    io = StringIO.new
    runner = Master::CLI.new(io:, root: @dir, provider: nil, voice: nil)
    assert_match "1 of 2 candidates qualified", runner.send(:council_tally, [file]).reason
    assert_match "c2 KEEP KEEP KEEP not qualified: no measured cause", io.string
  end

  def test_stale_stylesheets_are_rebuilt_and_fresh_ones_are_not
    source = File.join(@dir, "a.scss").tap { |path| File.write(path, "") }
    File.utime(Time.now, Time.now - 60, source)
    refute Master::RailsCapture.stale_assets?(Time.now - 120, []), "no sources"
    assert Master::RailsCapture.stale_assets?(Time.now - 120, [source])
    refute Master::RailsCapture.stale_assets?(Time.now, [source])
    assert Master::RailsCapture.stale_assets?(nil, [source]), "missing compiled assets must be built"
    refute Master::RailsCapture.stale_assets?(nil, [])
  end

  def test_operator_decisions_recorded_in_source_reach_the_brief
    css = File.join(@dir, "RAILS", "city", "app", "assets", "stylesheets")
    FileUtils.mkdir_p(css)
    File.write(File.join(css, "_a.scss"), "/* centred headline (operator, 2026-09-25) */\n.x { color: red; }\n")
    File.write(File.join(css, "_b.scss"), "/* operator decision 2026-11-06: decorative badge */\n")
    found = Master::RailsCapture.decisions(@dir, "city")
    assert_equal ["RAILS/city/app/assets/stylesheets/_a.scss:1: /* centred headline (operator, 2026-09-25) */",
                  "RAILS/city/app/assets/stylesheets/_b.scss:1: /* operator decision 2026-11-06: decorative badge */"], found
  end

  def test_the_ledger_reads_color_functions_and_composites_translucent_grounds
    js = Master::RailsCapture::COLOR_JS
    assert_includes js, 'startsWith("color(")'
    assert_includes js, "backgroundImage"
    assert_includes Master::RailsCapture::LEDGER_JS, "duplicate_ids"
    assert_includes Master::RailsCapture::LEDGER_JS, "[role=dialog][aria-modal=true]"
    assert_includes Master::RailsCapture::LEDGER_JS, "behind_modal"
    assert_includes js, "__band", "a fixed band behind text is part of its ground"
    assert_includes Master::RailsCapture::MODAL_JS, "aria-modal=true"
    assert_operator Master::RailsCapture::MAX_SLICES, :>=, 20
  end

  def test_tally_refuses_a_council_without_three_distinct_members
    file = ballots(%w[same same other], "c1" => %w[KEEP KEEP KEEP])
    assert_equal "INCONCLUSIVE", cli.send(:council_tally, [file]).status
  end

  def test_tally_refuses_a_missing_or_invalid_vote
    file = ballots(%w[a b c], "c1" => %w[KEEP MAYBE KEEP])
    assert_equal "INCONCLUSIVE", cli.send(:council_tally, [file]).status
  end

  def test_fix_captures_each_affected_app_once_and_never_blocks_on_failure
    calls = []
    capture = lambda do |app|
      calls << app
      raise ArgumentError, "no dev server" if app == "amber"

      { pages: 2, evidence: "tmp/#{app}" }
    end
    tools = Master::Tools.new(root: @dir, ledger: @ledger)
    fix = Master::Fix.new(root: @dir, tools:, ledger: @ledger, log: quiet_log, capture:)
    fix.send(:capture_rails, %w[RAILS/brgen/app/views/posts/index.html.erb RAILS/brgen/app/assets/stylesheets/a.scss README.md])
    fix.send(:capture_rails, %w[RAILS/brgen/app/views/posts/show.html.erb])
    assert_equal %w[brgen], calls

    fix.send(:capture_rails, %w[RAILS/__shared/app/views/shared/_x.html.erb])
    assert_equal %w[brgen amber bsdports], calls
    failure = @ledger.receipts.find { |receipt| receipt.tool == "perceptual_capture" }
    assert_equal "RAILS/amber", failure.target
    refute failure.ok
  end
end
