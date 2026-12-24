# frozen_string_literal: true
#
# Law: ONE_OWNER — the tap floor is declared once, and the static error pages
# carry their own copy because they never load the app stylesheet.

require "minitest/autorun"

# One surface, one thumb.
#
# A phone gives you a scroll surface, a thumb, and a keyboard that covers half
# the screen. These contracts keep the three consequences visible in source:
# the tap floor has one owner, heights follow the viewport the reader can
# actually see, every sheet closes without a cursor, and a text field stays at
# the size iOS will not zoom.
#
# Source-text so this runs without boot.
class MobilePatternContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  APPS = %w[brgen amber bsdports __shared].freeze
  TOKENS = "__shared/app/assets/stylesheets/_dialect_tokens.scss"
  STATIC_TOKENS = "__shared/public/styles/tokens.css"
  FORMS = "__shared/app/assets/stylesheets/components/_forms.scss"

  def read(relative) = File.read(File.join(ROOT, relative))

  def stylesheets
    APPS.flat_map { |app| Dir.glob(File.join(ROOT, app, "app/assets/stylesheets/**/*.scss")) }
  end

  def test_the_tap_floor_has_one_owner_in_the_app_sheets
    owners = stylesheets.select { |path| File.read(path).match?(/^\s*--tap-min:/) }
                          .map { |path| path.delete_prefix("#{ROOT}/") }

    assert_equal [ TOKENS ], owners, "more than one stylesheet declares the tap floor"
    assert_match(/^\s*--tap-min:\s*44px;/, read(TOKENS))
  end

  def test_the_static_error_pages_state_the_same_floor
    floor = read(TOKENS)[/^\s*--tap-min:\s*([^;]+);/, 1]
    static = read(STATIC_TOKENS)[/^\s*--tap-min:\s*([^;]+);/, 1]

    refute_nil floor, "the token file declares no tap floor"
    assert_equal floor, static, "the error pages carry a floor the app does not"
  end

  # Comments explain the rule in vh, so they are not the rule.
  def code_only(source)
    source.gsub(%r{/\*.*?\*/}m) { |block| block.gsub(/[^\n]/, "") }
          .each_line.map { |line| line.include?("://") ? line : line.sub(%r{//.*$}, "") }.join
  end

  def test_heights_follow_the_viewport_the_reader_can_see
    offenders = stylesheets.filter_map do |path|
      bare = code_only(File.read(path)).each_line.with_index(1).filter_map do |line, number|
        "#{path.delete_prefix("#{ROOT}/")}:#{number}" if line.match?(/(?<![a-z0-9.-])\d+(?:\.\d+)?vh\b/)
      end
      bare.join(", ") if bare.any?
    end

    assert_empty offenders, "a bare vh is taller than the screen it is drawn on"
  end

  def test_every_sheet_can_be_closed_without_a_cursor
    views = Dir.glob(File.join(ROOT, "*", "app/views/**/*.erb")) +
            Dir.glob(File.join(ROOT, "plugins/**/*.erb"))
    dialogs = views.flat_map do |path|
      source = read(path.delete_prefix("#{ROOT}/"))
      source.scan(/<dialog[^>]*>.*?<\/dialog>/m).map { |block| [ path, block ] }
    end

    refute_empty dialogs, "no dialog found; this rule would pass vacuously"

    offenders = dialogs.filter_map do |path, block|
      name = path.delete_prefix("#{ROOT}/")
      closing = block.include?("closedby") || block.include?("backdropClose")
      button = block.match?(/#close|#cancel/)
      next if closing && button

      "#{name}: #{closing ? 'no close control' : 'no backdrop or closedby dismissal'}"
    end

    assert_empty offenders, "a thumb has no Escape key and no cursor"
  end

  def test_targets_and_type_keep_their_floor
    assert_match(/min-block-size:\s*max\(var\(--tap-min\)/, read(FORMS),
                 "the shared field no longer reaches the tap floor")
    assert_match(/^\s*--font-size:\s*max\(100%, 16px\);/, read(TOKENS),
                 "a root size under 16px makes iOS zoom the field on focus")
  end

def test_the_posting_verticals_carry_the_camera
  layout = read("brgen/app/views/layouts/application.html.erb")
  composer = read("brgen/app/views/shared/_feed_compose.html.erb")

  assert_match(/icon :camera/, composer, "the composer lost its camera")
  assert_match(/capture: "environment"/, composer, "the camera no longer asks for the rear lens")
  %w[marketplace takeaway dating].each do |vertical|
    assert_match(/#{vertical}/, layout, "the composer never reaches #{vertical}")
  end
  assert_match(/composer_here/, layout, "the composer is drawn unconditionally or not at all")
end

end
