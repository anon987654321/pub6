# frozen_string_literal: true

require "test_helper"

# The preset strip names its styles, but a name like "Storfilm" does not say
# what changes about the photo. The grading is a film stock; the strip renders
# one caption per style saying which (posting-flows council, F9). The receipt
# also pins the Norwegian label that a mistranslation had made nonsense.
class PostPresetCaptionsTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists? && !City.exists?(domain: "brgen.no")
    host! "brgen.no"
  end

  test "the composer's preset strip carries one caption per style" do
    get new_post_url
    assert_response :success

    %w[none portrait landscape street blockbuster].each do |preset|
      assert_includes response.body, I18n.t("media.preset_hints.#{preset}", locale: :nb)
    end
  end

  test "the Norwegian preset names are film stocks, not mistranslations" do
    assert_equal "Gate", I18n.t("media.presets.street", locale: :nb)
    assert_equal "Storfilm", I18n.t("media.presets.blockbuster", locale: :nb)
    assert_equal "Street", I18n.t("media.presets.street", locale: :en)
  end
end
