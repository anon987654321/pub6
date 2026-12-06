# frozen_string_literal: true

require_relative "../../../lib/gap"
require_relative "../../support/check_result"
require_relative "../../support/geometry_probe"
require_relative "../../support/check_autofix"
require_relative "../../support/layout_snapshot_drift"
require_relative "../../support/layout_baselines"

module Deploy
  # Structural pixel-perfect: a committed, diffable JSON baseline of what the
  # browser laid out, compared per element.
  #
  # This replaces the PNG path as the *assertion*, for three reasons the
  # existing visual_contract_check cannot work around:
  #
  #   1. Its baseline is whatever PNG happens to be on disk at the destination
  #      path, and it overwrites that file with the new capture. A regression
  #      is reported once and then becomes the baseline.
  #   2. RAILS/visual_contract/*.png is gitignored, so on a fresh checkout or
  #      any CI machine every cell compares against nothing.
  #   3. Exact pixel equality fires on font antialiasing and GPU differences,
  #      so where it does work it cries wolf.
  #
  # A rect/style snapshot is immune to all three: it is text, it is tracked, it
  # survives a machine change, and a diff reads "the buy bar moved up 3px and
  # lost 4px of height" instead of "8,214 pixels changed".
  #
  # Baselines are accepted only under CHECK_SNAPSHOT_UPDATE=1 — deliberately NOT
  # under CHECK_AUTOFIX, because "make the failure go away by blessing the new
  # layout" is precisely the self-healing behaviour this check exists to remove.
  class LayoutSnapshotCheck
    ROOT = File.expand_path("../../../..", __dir__)

    DIR = File.join(File.expand_path("../..", __dir__), "data", "layout_snapshots")

    # A moved box matters; a box that shifted by a sub-pixel rounding does not.
    TOLERANCE_PX = 2
    # Below this many tracked elements a surface is too thin to be a baseline.
    MIN_ELEMENTS = 5

    Reading = Data.define(:surface, :reference, :current)

    attr_reader :baselines

    def initialize(baselines: LayoutBaselines.new(directory: DIR))
      @baselines = baselines
    end

    def self.run = new.run

    def self.update? = %w[1 true yes on].include?(ENV["CHECK_SNAPSHOT_UPDATE"].to_s.strip.downcase)

    def run
      @result = CheckResult.new
      live = reachable_surfaces
      return @result if live.empty?

      @updating = self.class.update?
      @compared = 0
      @accepted_updates = {}
      @pending_updates = {}
      @alias_conflict = false
      GeometryProbe.each_payload(live) { |surface, payload| compare_surface(surface, payload) }
      finish_run
    end

    # Layout references, distillation and comparison are shared with Fix::VisualCustody.
    def baseline_reference(surface)
      id = surface.id
      baselines.reference(GeometryProbe.config.dig("snapshot_aliases", id) || id)
    end

    # Keep only what is structural. Feed items, timestamps and seeded records
    # move for reasons that are not design changes; including them would make
    # the baseline as flaky as the PNG it replaces.
    #
    # The list named `live-item` and `post-meta`, which the live surface has
    # never rendered -- its markup is `live-card-meta` / `live-card-actions`
    # under a `#post_<id>` anchor. So 100 of that baseline's 114 elements were
    # seeded post IDs and the filter caught none of them: the surface drifted on
    # every reseed, and the only available fix was to re-record it, which is the
    # habit this filter exists to prevent. Match the record anchor itself
    # (`#post_2206`, `#comment_88`) rather than trying to enumerate the class
    # names hung off it, since that is the part that is actually a database id.
    # A generated id is the same problem as a database id and worse: Swiper mints
    # `#swiper-wrapper-89838f8a227d649d` fresh on every page load, so the key of
    # every element beneath a carousel changed between two runs of this check with
    # nothing touched in between. Re-recording could never converge, because the
    # next run invents new ids again. Matched by shape — a hex run of eight or
    # more — rather than by library name, so the next widget that does this is
    # already covered. No real id in this tree looks like that (#main-content,
    # #email_address, #app-tab-bar, #nav_sections).
    VOLATILE_KEY = /
      \#(?:post|comment|listing|item|message|conversation)_\d+ |
      \#[\w-]*[-_][0-9a-f]{8,}\b |
      feed-card|feed-post|deal-card|live-card|live-item|comment_item|post-meta |
      nearby-chat-widget-tab |
      \[\d+\]
    /x

    # nearby-chat-widget-tab is in that list for a reason worth stating, because
    # it is chrome rather than a feed row. Its label is the room the visitor will
    # land in — Shared::UiHelper#ambient_chat_room_label returns "nearby" when
    # Current.user has coordinates and the lobby channel when it does not — so
    # the tab is 94px or 104px wide depending on visitor state, and the two
    # alternate between runs of this check. The partial's own comment records an
    # earlier fix for the same symptom, where the label was rewritten by
    # nearby_chat_controller after the frame arrived, and moving it server-side
    # stopped the visible relabel without making the width one value.
    # Excluded rather than re-recorded, because re-recording could not converge.
    # The design question underneath — whether a tab whose width depends on
    # whether GPS is on is the intended behaviour — is the operator's, not this
    # check's.
    STRUCTURAL_TAG = %w[header nav main footer aside form h1 h2 button a input select textarea].freeze

    def distill(payload)
      rows = Array(payload["elements"]).select do |el|
        next false unless el["visible"] && el["onscreen"] != false
        next false if el["key"].to_s.match?(VOLATILE_KEY)

        STRUCTURAL_TAG.include?(el["tag"]) || el["role"]
      end

      {
        "title" => payload["title"],
        "viewport" => [payload["vw"], payload["vh"]],
        "scroll_width" => payload["scroll_width"],
        "h1_count" => payload["h1_count"],
        "landmarks" => payload["landmarks"],
        "first_screen" => payload["first_screen"],
        "elements" => rows.map do |el|
          {
            "key" => el["key"],
            "tag" => el["tag"],
            "rect" => el["rect"],
            "color" => el["color"],
            "bg" => el["bg"],
            "font_size" => el["font_size"],
            "line_height" => el["line_height"],
            "display" => el["display"],
            "position" => el["position"],
          }
        end.sort_by { |el| el["key"].to_s },
      }
    end

    # Each difference reads "class: detail", most severe class first; Drift
    # holds the classes and why they run in that order.
    def compare(baseline, current) = Drift.new(baseline, current).differences

    private

    def reachable_surfaces
      unless GeometryProbe.available?
        @result.inconclusive!("layout_snapshot: no Chrome/Chromium - snapshots not compared", gap: Master::Gap::NO_BROWSER)
        return []
      end

      surfaces = GeometryProbe.surfaces.select(&:snapshot)
      GeometryProbe.unreachable_apps(surfaces).each do |app|
        @result.skipped_live("layout_snapshot: #{app} port closed - snapshots skipped")
      end
      live = GeometryProbe.reachable(surfaces)
      @result.inconclusive!("layout_snapshot: no app reachable - nothing compared") if live.empty?
      live
    end

    def compare_surface(surface, payload)
      current = measured_snapshot(surface, payload)
      return unless current

      reference = baseline_reference(surface)
      reading = Reading.new(surface, reference, current)
      if @updating
        previous = @accepted_updates[reference]
        return compare_alias(reading, previous) if previous

        @accepted_updates[reference] = reading
      end
      compare_committed(reading)
    end

    def measured_snapshot(surface, payload)
      return report_probe_error(surface, payload) if payload["error"]

      status = payload["status"].to_i
      unless status.zero? || status.between?(200, 399)
        @result.fail("layout_snapshot: #{surface.id} served HTTP #{status} - not snapshotting an error page")
        return
      end

      current = distill(payload)
      count = current.fetch("elements").size
      return current if count >= MIN_ELEMENTS

      @result.fail("layout_snapshot: #{surface.id} only #{count} stable elements - too thin to baseline", severity: :soft)
      nil
    end

    def report_probe_error(surface, payload)
      if GeometryProbe.timeout?(payload)
        @result.incomplete!("layout_snapshot: #{surface.id} not compared - #{payload["error"]}")
      else
        @result.fail("layout_snapshot: #{surface.id} probe failed - #{payload["error"]}")
      end
      nil
    end

    def compare_alias(reading, previous)
      @compared += 1
      diffs = compare(previous.current, reading.current)
      return if diffs.empty?

      @alias_conflict = true
      @result.fail(
        "layout_snapshot: #{reading.surface.id} disagrees with #{previous.surface.id} " \
        "for shared baseline #{rel(reading.reference.to_s)} - #{tally(diffs)}",
      )
    end

    def compare_committed(reading)
      baseline = baselines.read(reading.reference)
      unless baseline
        missing_baseline(reading)
        return
      end

      @compared += 1
      diffs = compare(baseline, reading.current)
      return if diffs.empty?

      if @updating
        queue_update(reading, baseline:, diffs:)
      else
        report(reading.surface, diffs, reading.reference.to_s)
      end
    end

    def queue_update(reading, baseline:, diffs:)
      @pending_updates[reading.reference] = LayoutBaselines::Change.new(baseline, reading.current)
      @result.warn("layout_snapshot: #{reading.surface.id} baseline update proposed (#{diffs.size} change(s): #{tally(diffs)})")
    end

    def missing_baseline(reading)
      id = reading.surface.id
      unless @updating
        @result.fail("layout_snapshot: #{id} has no committed baseline - " \
                     "run with CHECK_SNAPSHOT_UPDATE=1 to record #{rel(reading.reference.to_s)}", severity: :soft)
        return
      end

      @pending_updates[reading.reference] = LayoutBaselines::Change.new(nil, reading.current)
      @result.warn("layout_snapshot: #{id} baseline creation proposed (#{reading.current["elements"].size} elements)")
    end

    def finish_run
      written = 0
      if @alias_conflict
        # Every route sharing an entry must agree before any baseline is written.
        @result.warn("layout_snapshot: baseline writes withheld because aliased surfaces disagree") if @pending_updates.any?
      elsif @pending_updates.any?
        baselines.with_write_lock { baselines.write(@pending_updates) }
        written = @pending_updates.size
      end

      @result.checked!(@compared + written)
      @result.warn("layout_snapshot: compared #{@compared} surface(s), wrote #{written}") if @compared.positive? || written.positive?
      @result
    end

    def rel(path) = path.sub(ROOT + "/", "")

    # The tally leads, so a hierarchy change is named in the first words of the
    # line even when the eight entries shown are not enough to reach all of it.
    def report(surface, diffs, path)
      shown = diffs.first(8)
      more = diffs.size > shown.size ? " (+#{diffs.size - shown.size} more)" : ""
      @result.fail(
        "layout_snapshot: #{surface.id} drifted from #{rel(path)} - #{tally(diffs)} - #{shown.join("; ")}#{more}",
      )
    end

    def tally(diffs) = diffs.map { |diff| diff[/\A\w+/] }.tally.map { |name, count| "#{name} #{count}" }.join(", ")
  end
end
