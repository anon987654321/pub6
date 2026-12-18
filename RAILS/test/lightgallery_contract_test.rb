# frozen_string_literal: true
#
# Law: ONE_OWNER — the sheet and the script are one contract, and this pins them to each other.

require "minitest/autorun"
require "pathname"

# The vendored lightgallery.css carried the same classes as the vendored
# lightgallery.js with every hyphen turned into an underscore: the sheet said
# .lg_outer and .lg_container while the script wrote lg-outer and lg-container.
# Nothing matched, so the lightbox drew its shell inline in the picker instead
# of covering the page, and every rule in the sheet was dead weight. The two
# files are fetched separately and can drift again, so this pins the names the
# script writes to the names the sheet styles.
class LightgalleryContractTest < Minitest::Test
  ROOT = Pathname.new(File.expand_path("..", __dir__))
  SCRIPT = ROOT.join("__shared/vendor/javascript/lightgallery.js")
  SHEET = ROOT.join("__shared/public/lightgallery.css")
  FONTS = ROOT.join("__shared/public/fonts")

  # The classes the overlay cannot work without: the container hides itself
  # until it is opened, the outer element is the fixed full-page layer, the
  # backdrop dims the page, and the item and current classes decide what shows.
  REQUIRED = %w[lg-container lg-outer lg-backdrop lg-item lg-current lg-show lg-toolbar lg-icon].freeze

  def test_the_sheet_styles_the_classes_the_script_writes
    sheet = SHEET.read

    REQUIRED.each do |name|
      assert_includes SCRIPT.read, name, "lightgallery.js no longer writes #{name}"
      assert_includes sheet, ".#{name}", "lightgallery.css has no rule for .#{name}"
    end
  end

  def test_no_underscored_class_names_survive_in_the_sheet
    sheet = SHEET.read

    %w[lg_container lg_outer lg_item lg_backdrop lg_toolbar lg_icon].each do |name|
      refute_includes sheet, ".#{name}", "#{name} is not a class the script writes"
    end
  end

  def test_the_icon_font_the_sheet_asks_for_is_next_to_it
    assert_includes SHEET.read, 'url("../fonts/lg.woff2'

    assert FONTS.join("lg.woff2").file?, "the sheet asks for /fonts/lg.woff2 and it is not served"
  end
end
