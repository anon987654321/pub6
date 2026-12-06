# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../MASTER/checks/support/geometry_type"
require_relative "../../../MASTER/checks/support/geometry_probe"
require_relative "../../../OPENBSD/lib/check_result"
require_relative "check_probe_harness"

# The typography detectors, proved on planted payloads. Deploy::GeometryType
# reads a measurement and Deploy::GeometryProbe produces it, so nothing here
# needs Chrome: each test hands the detector the shape the probe returns and
# asks two questions - does a payload carrying the defect name it, and does the
# nearest correct payload stay quiet?
class GeometryTypographyTest < Minitest::Test
  TYPE = Deploy::GeometryType
  Surface = Data.define(:id, :label, :path, :width)

  def surface(path: "/feed", label: "feed", width: 1440)
    Surface.new(id: "test", label:, path:, width:)
  end

  # The probe's own surface, for the tests that drive GeometryProbe itself.
  def probe_surface
    Deploy::GeometryProbe::Surface.new(app: "brgen", label: "core", host: nil, path: "/", viewport: "mobile",
                                       width: 390, height: 844, snapshot: false, port: 38_182)
  end

  def element(key, tag:, lines:, **extra)
    { "key" => key, "tag" => tag, "text" => "Lagre endringer", "text_lines" => lines,
      "visible" => true, "onscreen" => true, "inline_in_text" => false,
      "frect" => { "x" => 16, "y" => 100, "w" => 120, "h" => 44 }, "line_height" => 20.0 }.merge(extra)
  end

  # The probe's own surface, for the detectors that read what the probe measured.
  def probe_surface(width: 390)
    Deploy::GeometryProbe::Surface.new(app: "brgen", label: "core", host: nil, path: "/", viewport: "mobile",
                                       width:, height: 844, snapshot: false, port: 38_182)
  end

  def wrap_findings(elements, width: 390)
    result = Deploy::CheckResult.new
    TYPE.check_wrap(result, probe_surface(width:), { "elements" => elements })
    result.soft_failures
  end

  def test_wrap_names_a_button_label_on_two_lines
    found = wrap_findings([element("form>button.button", tag: "button", lines: 2)])

    assert_equal 1, found.size, found.inspect
    assert_match(/breaks 1 control label.*form>button\.button \(2 lines\)/, found.first)
  end

  # The case height over line-height gets wrong: 44px of box around one 20px line.
  def test_wrap_passes_a_padded_button_whose_label_is_one_line
    assert_empty wrap_findings([element("form>button.button", tag: "button", lines: 1)])
  end

  def test_wrap_reads_a_span_inside_a_button_as_the_label
    found = wrap_findings([element("div.actions>a.button>span", tag: "span", lines: 2)])

    assert_match(/a\.button>span/, found.join)
  end

  def test_wrap_counts_a_repeated_label_once_with_its_instances
    found = wrap_findings([element("li>button.chip", tag: "button", lines: 2),
                           element("li>button.chip[2]", tag: "button", lines: 3)])

    assert_match(/breaks 1 control label.*li>button\.chip \(3 lines x2\)/, found.first)
  end

  def test_wrap_names_a_heading_past_three_lines_and_spares_one_at_three
    found = wrap_findings([element("main>h1", tag: "h1", lines: 4), element("main>h2", tag: "h2", lines: 3)])

    assert_equal 1, found.size, found.inspect
    assert_match(/heading.*main>h1 \(4 lines\)/, found.first)
  end

  def test_wrap_leaves_running_text_and_wide_viewports_alone
    assert_empty wrap_findings([element("article>p", tag: "p", lines: 6)])
    assert_empty wrap_findings([element("form>button.button", tag: "button", lines: 2)], width: 1440)
  end

  def test_wrap_runs_as_part_of_the_worn_type_check
    result = Deploy::CheckResult.new
    TYPE.check(result, surface, { "elements" => [element("form>button.button", tag: "button", lines: 2)] })

    assert result.soft_failures.any? { |m| m.start_with?("geometry wrap:") }, result.soft_failures.inspect
  end

  def glyph_findings(rows)
    result = Deploy::CheckResult.new
    TYPE.check_glyphs(result, surface, { "glyphs" => rows })
    result.soft_failures
  end

  def test_glyphs_names_a_face_that_draws_latin_but_not_aeoa
    found = glyph_findings([{ "stack" => '"Caprasimo", serif', "family" => "Caprasimo", "covered" => false },
                            { "stack" => "Inter, sans-serif", "family" => "Inter", "covered" => true }])

    assert_equal 1, found.size, found.inspect
    assert_match(/draws æøå from a fallback face - Caprasimo lacks them/, found.first)
  end

  # No named face the browser has means a generic renders the stack, and a generic draws æøå.
  def test_glyphs_spares_covered_faces_and_stacks_left_to_a_generic
    assert_empty glyph_findings([{ "stack" => "Inter, sans-serif", "family" => "Inter", "covered" => true },
                                 { "stack" => "system-ui", "family" => nil, "covered" => nil }])
    assert_empty glyph_findings([])
  end

  def test_rag_extreme_final_line_is_reported
    result = Deploy::CheckResult.new
    Deploy::GeometryType.check_rag(
      result,
      surface,
      {
        "prose" => [
          { "sel" => ".prose", "line_count" => 6, "rag_ratio" => 0.08, "text_align" => "left" },
        ],
      },
      {}
    )

    assert result.soft_failures.any? { |message| message.include?("geometry rag") }
  end

  def test_unavailable_glyph_probe_is_inconclusive_not_a_clean_glyph_result
    without_strict_inconclusive do
      cdp = Object.new
      def cdp.evaluate(*, **)
        nil
      end

      payload = Deploy::GeometryProbe.glyph_coverage(cdp)
      result = Deploy::CheckResult.new
      Deploy::GeometryType.check_glyphs(result, surface, payload)

      assert_match(/unverified/, payload.fetch("glyphs_status"))
      assert result.incomplete?
      assert_equal :inconclusive, result.outcome
      assert_match(/geometry glyphs: test coverage not measured/, result.unchecked.join)
    end
  end

  def test_micro_typography_failure_is_inconclusive_not_silent
    without_strict_inconclusive do
      result = Deploy::CheckResult.new
      broken_data = Class.new(Hash) do
        def dig(*) = raise(IOError, "fixture read failed")
      end.new

      Deploy::GeometryType.check_micro_typography(result, surface, broken_data, {})

      assert result.incomplete?
      assert_equal :inconclusive, result.outcome
      assert_match(/geometry micro_type: test could not be measured \(IOError: fixture read failed\)/,
                   result.unchecked.join)
    end
  end

  # A strict run must not turn a measurement the test could not take into a verdict.
  def without_strict_inconclusive
    previous = ENV.delete("CHECK_STRICT_INCONCLUSIVE")
    yield
  ensure
    previous.nil? ? ENV.delete("CHECK_STRICT_INCONCLUSIVE") : ENV["CHECK_STRICT_INCONCLUSIVE"] = previous
  end

  def test_micro_typography_accepts_explicit_browser_contract
    result = Deploy::CheckResult.new
    Deploy::GeometryType.check_micro_typography(
      result,
      surface(path: "/privacy", label: "privacy"),
      {
        "typography" => {
          "prose" => [
            {
              "text_wrap" => "pretty",
              "font_feature_settings" => %("kern", "liga"),
              "font_kerning" => "normal",
            },
          ],
        },
      },
      {}
    )

    assert_empty result.soft_failures
  end

  def walk_with(glyphs)
    cdp = CheckProbe::FakeCdp.new do |js, awaited|
      next glyphs.call(awaited) if js == Deploy::GeometryProbe::GLYPHS
      next true if js.include?("document.fonts.status")

      js == Deploy::GeometryProbe::WALK ? { "elements" => [] } : {}
    end
    Deploy::GeometryProbe.walk(cdp, probe_surface)
  end

  def test_measurement_stops_when_fonts_never_settle
    cdp = CheckProbe::FakeCdp.new do |js, _awaited|
      next false if js.include?("location.protocol")
      next false if js.include?("document.fonts.status")

      raise "geometry should not be measured before fonts settle"
    end

    payload = Deploy::GeometryProbe.measure_current(cdp, probe_surface, font_timeout: 0)

    assert_match(/font readiness timeout/, payload.fetch("error"))
    assert Deploy::GeometryProbe.timeout?(payload)
    refute payload.key?("elements"), "unsettled fonts must not produce layout measurements"
  end

  def test_walk_awaits_the_glyph_probe_and_merges_its_rows
    payload = walk_with(->(awaited) { { "glyphs" => [{ "family" => "Inter", "covered" => awaited }] } })

    assert_equal [{ "family" => "Inter", "covered" => true }], payload["glyphs"]
    assert_equal [], payload["elements"]
  end

  def test_walk_keeps_the_surface_when_the_glyph_probe_throws
    payload = walk_with(->(_) { raise Deploy::CdpSession::JsError, "fonts.load rejected" })

    assert_nil payload["error"]
    assert_equal 200, payload["status"]
    refute payload.key?("glyphs")
  end
end
