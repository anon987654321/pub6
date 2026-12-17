# frozen_string_literal: true

require "minitest/autorun"
require "prism"
require "tmpdir"

# `rb_long_method` has been on the backlog since it was first measured, and the
# reason it never converged is that nothing held the line while it was being
# worked. The count was 81, then 29 after a re-measure, and 55 when picked up
# again on 2026-08-10 — and one of the 55 was a method written earlier the same
# day, by the agent closing the backlog. A finding list is a snapshot; it cannot
# stop the number rising while you shorten the entries on it.
#
# So this is a ratchet, on the same contract as coverage_ratchet_test.rb and
# MASTER's rake lint:spine: the ceilings below may fall and may never rise. It
# does not make anyone split a method. It makes the number visible, and it fails
# when someone adds a long one — including when that someone is an agent midway
# through fixing long methods.
#
# Counted in *code* lines — non-blank, non-comment, inside the body — not the raw
# span. MASTER's SMALL_FUNCTIONS rule made the same choice for the same reason:
# this tree's convention is a paragraph of rationale above the tricky line, and a
# span-based limit charges you for writing it. `stale?` in checks/lib/
# generated_asset.rb is 25 code lines inside a 47-line span; the only way to
# satisfy a span limit there is to delete the explanation.
class MethodLengthRatchetTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  LIMIT = 30

  # The checks and tools left RAILS for MASTER, where SMALL_FUNCTIONS and its own ratchet govern them.
  # The engines ride inside brgen at brgen/engines, so one root walks them all.
  BRGEN_TREES = %w[brgen].freeze
  ROOTS = (%w[__shared amber bsdports test lib] + BRGEN_TREES).freeze

  AREAS = {
    "shared" => %w[__shared],
    "brgen" => BRGEN_TREES,
    "amber" => %w[amber],
    "bsdports" => %w[bsdports],
    "test" => %w[test lib],
  }.freeze

  # area => [methods over LIMIT, longest method in code lines]
  #
  # Measured 2026-08-10, after splitting page_inventory's
  # brgen_route_by_convention (75 -> 24, behaviour proved identical over 585
  # route inputs). Lower a number when you split something; never raise one.
  #
  # checks is by far the worst and that is the honest shape of it: these are
  # audit routines that walk a tree and accumulate findings, and several want
  # the same treatment production.rb's check_app got — split at the
  # responsibility bound, then mutation-test each half.
  CEILINGS = {
    # 39 -> 38: one of the over-limit methods was split and this number was not
    # lowered with it, which is the slack the counterpart test exists to catch.
    # 38 -> 37 when page_inventory's apex_route_by_convention went with the rest
    # of the filename ladder.
    # 37 -> 35: six checks moved to the tree they measure, and two of them carried
    # a long method with them. The count follows the code rather than the
    # directory, so this falls without anyone writing a shorter method.
    # 35 -> 34 when the checks that listed partial paths learned to read rules out
    # of each app's one application.scss, and two long checks got shorter.
    # 57 -> 48 on 2026-08-23. record_public_href was the 52: one case statement
    # over every routable class in the city, split into the apex, the verticals
    # and the two media engines. A sentinel separates "no branch claimed this
    # class" from "the branch claimed it and there is no link", because only the
    # first may fall through to polymorphic_path and both are nil.
    # 9/48 -> 5/37 on 2026-09-25, measured rather than split: long methods
    # shortened or deleted since 2026-08-23 left without the ceiling following.
    # Re-pointed 2026-10-20: the scan read brgen/ only, and the verticals left it for sibling gems, so
    # their long methods went uncounted. 5/37 -> 8/51 is the same debt now measured, not new growth.
    # The number moves down as these are split; catalog_item (51) is the longest.
    # 2026-11-15: the playlist archive import grew the longest method to 71
    # lines; the over-30 count moved 8 -> 12 with it.
    # 12/71 -> 6/71 on 2026-12-10, measured rather than split: composer and
    # vertical work since 2026-11-15 shortened or deleted over-limit methods
    # without the ceiling following. The playlist archive import (71) is still the longest.
    # 6/71 -> 7/71 the same day: the re-point counted the composer and vertical
    # work and missed the RI-011 session-boundary integration test (31), which the
    # same revision's tree already carried over 30. 7 is the same debt counted
    # honestly, not new growth.
    # 7/71 -> 0/0 the same day, after the concurrent repair push split or moved
    # every measured brgen method under the limit; the ceiling follows the work.
    "brgen" => [0, 0],
# 3/34 -> 2/32 on 2026-08-25. The 48 was css_coverage_lint's used_names:
# five copies of the same three lines, one per way of applying a class,
# which is why it grew past this ratchet on every new way found. Split
# into four extractors and one recorder, with each reason kept next to
# its own pattern. css_coverage_lint_test passes on the same baselines,
# so the counts it reports are unchanged.
# 2/32 -> 1/31 on 2026-09-25: MobileIosProject.spec (51) built its target
# and schemes in helpers, byte-identical YAML out.
# 2026-11-15: omniauth find_or_create_user grew 52 -> 73.
    # 2026-11-22: 5 -> 8. scrape#call (59), subprocess#capture_with (50),
    # schema_helper#event_schema (38), outbound_http#request (36),
    # s2s_postback_job#perform (36), commerce#record! (31) and
    # amazon_associates#parse_item (31) each crossed 30. Each is one protocol
    # step: splitting a request from its response handling would make the
    # boundary harder to follow, not clearer. find_or_create_user remains the
    # longest at 73.
    # 8/73 -> 7/63 on 2026-12-09: find_or_create_user split into its returning,
    # placeholder and new-account paths; scrape#call (63) is now the longest.
    # 7/63 -> 6/63 the same day: event_schema reuses geo_snippet for its place.
    # 6/63 -> 5/63: s2s_postback_job#perform asks each provider for its parameters.
    # 5/63 -> 4/63: amazon_associates#parse_item reads both API casings through dig_any.
    # 2/41 -> 2/38 on 2026-12-10, measured: the 41-line method left the tree;
    # the longest shared method is now 38 code lines.
    # 2/38 -> 2/41 the same day: the pub6 import restored
    # outbound_http#request under __shared at 41 code lines, so 38 measured
    # its absence rather than a split. Its recorded disposition — one protocol
    # step, not split — stands; 2/41 is the same debt measured again.
    # 2/37: check declared and streamed sizes together; request policy and
    # response consumption still run under the same deadline.
    # 2/37 -> 0/0 on 2026-12-17: outbound_http#request split at its two
    # responsibility bounds — check_policy! (admission) and execute (one
    # bounded attempt) — and commerce#record! moved its row-attribute
    # normalization into entry_attributes. The recorded one-protocol-step
    # disposition now describes execute, which still opens, sends and caps
    # under one deadline; request only admits and delegates.
    "shared" => [0, 0],
    # 1/35 -> 1/31 on 2026-09-25, measured: ai_controller#suggest_outfits is the one.
    # 2026-11-15: first ceiling — user_purge_job detach grew past 30.
    # 1/46 -> 0/0 on 2026-12-08: user_purge_job detach split into its three steps.
    "amber" => [0, 0],
    # 1/46 -> 0/0 on 2026-09-25: NvdCve#crossref (48) is a fetch and a record.
    # 2026-11-15: first ceiling — dependency graph_for grew past 30.
    # 2/46 -> 0/0 on 2026-12-08: graph_for walks levels, upsert_port builds attributes apart.
    "bsdports" => [0, 0],
    # RAILS/test and lib, first measured 2026-10-20 when the area gained a ceiling; the longest is a fixture-heavy test.
    # 16/109 -> 3/43 on 2026-12-07 when the tests of pub5-only MASTER tooling left.
    # 3/43 -> 0/0 on 2026-12-08: contract snippets moved into constants, two misindented defs fixed.
    "test" => [0, 0],
  }.freeze

  def ruby_files
    @ruby_files ||= ROOTS.flat_map { |r| Dir.glob(File.join(ROOT, r, "**/*.rb")) }
                         .reject { |f| f.match?(%r{/(vendor|node_modules|public)/|/db/migrate/}) }
                         .sort
  end

  def area_for(path)
    top = path.delete_prefix("#{ROOT}/").split("/").first
    AREAS.find { |_, roots| roots.include?(top) }&.first
  end

  # [code_lines, name] for every method in the file, using Prism rather than a
  # `def`/`end` regex — nested defs, one-line defs and heredocs all break the
  # regex version, and this file's whole job is to be trusted about a number.
  def methods_in(path)
    src = File.read(path)
    parsed = Prism.parse(src)
    return [] unless parsed.success?

    lines = src.lines
    found = []
    visit = lambda do |node|
      if node.is_a?(Prism::DefNode) && node.body
        span = (node.body.location.start_line..node.body.location.end_line)
        code = span.count do |n|
          stripped = lines[n - 1].to_s.strip
          !stripped.empty? && !stripped.start_with?("#")
        end
        found << [code, node.name]
      end
      node.compact_child_nodes.each { |child| visit.call(child) }
    end
    visit.call(parsed.value)
    found
  end

  def measure
    counts = Hash.new(0)
    worst = Hash.new(0)
    longest = {}

    ruby_files.each do |path|
      area = area_for(path)
      next unless area

      methods_in(path).each do |code, name|
        next unless code > LIMIT

        counts[area] += 1
        next unless code > worst[area]

        worst[area] = code
        longest[area] = "#{path.delete_prefix("#{ROOT}/")} #{name} (#{code} lines)"
      end
    end

    [counts, worst, longest]
  end

  def test_the_scan_reaches_the_tree_it_claims_to
    refute_empty ruby_files, "no ruby files found — the glob is wrong, not the tree"
    assert ruby_files.any? { |f| f.include?("/brgen_") },
           "engine code is missing, the blind spot that hid 57 views when the verticals moved"
  end

  def test_method_length_is_measured_in_code_lines_not_span
    Dir.mktmpdir do |dir|
      path = File.join(dir, "probe.rb")
      body = (["    # explanation"] * 40 + ["    x = 1"] * 3).join("\n")
      File.write(path, "def documented\n#{body}\nend\n")
      code, name = methods_in(path).first
      assert_equal :documented, name
      assert_equal 3, code, "40 comment lines must not count against a 3-line method"
    end
  end

  def test_no_area_exceeds_its_ceiling
    counts, worst, longest = measure
    risen = []

    CEILINGS.each do |area, (max_count, max_lines)|
      if counts[area] > max_count
        risen << "#{area}: #{counts[area]} methods over #{LIMIT} lines, ceiling is #{max_count}"
      end
      next unless worst[area] > max_lines

      risen << "#{area}: longest is now #{worst[area]} lines, ceiling is #{max_lines} — #{longest[area]}"
    end

    unknown = counts.keys - CEILINGS.keys
    unknown.each { |area| risen << "#{area}: #{counts[area]} over the limit and no ceiling declared" }

    assert_empty risen, <<~MSG.strip
      long methods have increased:

        #{risen.join("\n  ")}

      Split the method rather than raising the ceiling. If a split is genuinely
      wrong here, say why in CEILINGS and move the number — but the number only
      moves down without an argument.
    MSG
  end

  # Only downward, as in file_length_ratchet_test.rb: growth is
  # test_no_area_exceeds_its_ceiling's to report, and an inequality here would
  # tell the reader to record a regression as the new ceiling.
  def test_ceilings_are_not_slack
    counts, worst, = measure
    slack = CEILINGS.filter_map do |area, (max_count, max_lines)|
      next unless counts[area] < max_count || worst[area] < max_lines

      "#{area}: now #{counts[area]}/#{worst[area]}, recorded #{max_count}/#{max_lines}"
    end

    assert_empty slack, <<~MSG.strip
      the tree is better than the ratchet records — lower these:

        #{slack.join("\n  ")}

      A ceiling left above the real number is slack the next long method can grow
      into without failing anything, which is how this backlog item survived
      three separate measurements.
    MSG
  end
end
