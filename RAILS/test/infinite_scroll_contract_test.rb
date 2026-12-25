# frozen_string_literal: true

require "minitest/autorun"
require_relative "engine_roots"

# shared/_infinite_scroll_sentinel names a list, and infinite_scroll_controller.js
# moves the next page's rows into the element with that id. A name with no
# element, or with two, fails only when someone scrolls.
#
# Static: nothing here boots Rails.
class InfiniteScrollContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VIEWS = (Dir.glob(File.join(ROOT, "{amber,brgen,bsdports}", "app", "views", "**", "*.erb")) +
           Dir.glob(File.join(ROOT, EngineRoots::GLOB, "app", "views", "**", "*.erb"))).freeze
  MOUNT = /render "shared\/infinite_scroll_sentinel".*?list: "([^"]+)".*?sentinel_id: "([^"]+)"/m

  def sources = @sources ||= VIEWS.to_h { |path| [ path.delete_prefix("#{ROOT}/"), File.read(path) ] }

  def mounts
    @mounts ||= sources.flat_map { |path, source| source.scan(MOUNT).map { |list, id| [ path, list, id ] } }
  end

  # The views of the same app, which is as far as one page reaches.
  def views_beside(path) = sources.select { |other, _| other.split("/").first == path.split("/").first }

  def test_every_mount_is_read
    rendered = sources.values.sum { |source| source.scan('render "shared/infinite_scroll_sentinel"').size }

    assert_operator mounts.size, :>=, 30, "the glob stopped matching"
    assert_equal rendered, mounts.size, "a sentinel is rendered without a literal list: and sentinel_id:"
  end

  def test_every_sentinel_names_one_list
    wrong = mounts.filter_map do |path, list, _|
      # A list is drawn either by a literal id="X" or by a helper call that
      # takes id: "X" (bsdports draws every port list through port_list).
      drawn = [%(id="#{list}"), %(id: "#{list}")]
      found = views_beside(path).select { |_, source| drawn.any? { |needle| source.include?(needle) } }
      "#{path}: ##{list} is drawn by #{found.keys.inspect}" unless found.size == 1
    end

    assert_empty wrong
  end

  # getElementById answers with the first of two, and a frame of the same name
  # comes first: the rows land outside the grid.
  def test_no_list_shares_its_id_with_a_turbo_frame
    clashes = sources.flat_map do |path, source|
      frames = views_beside(path).values.flat_map { |other| other.scan(/(?:turbo_frame_tag|frame_id:) "([^"]+)"/).flatten }
      source.scan(/ id="([\w-]+)"/).flatten.intersection(frames).map { |id| "#{path}: ##{id}" }
    end

    assert_empty clashes
  end
end
