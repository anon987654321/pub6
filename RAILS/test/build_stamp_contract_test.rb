# frozen_string_literal: true
#
# Law: TRUTHFUL_STATUS — the artifact states its own identity, and names an unknown revision rather than guessing.

require "minitest/autorun"

# The build stamp is stated twice on purpose: once for a reader ("v1.2.3" in the
# footer) and once for a machine (meta tags in the head). Two statements of one
# fact are a dual encoding, and a dual encoding that comes from two sources is a
# disagreement waiting to happen. Both read the same helper, so they cannot drift
# and neither can be invented: the helper reads the environment, and falls back
# to "working-tree" rather than guessing a revision.
#
# Source-text so this runs without boot.
class BuildStampContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  LAYOUTS = %w[brgen amber bsdports].map { |app| "#{app}/app/views/layouts/application.html.erb" }.freeze
  FOOTER = "__shared/app/views/shared/_site_legal_footer.html.erb"
  HELPER = "__shared/app/helpers/shared/build_info_helper.rb"

  def read(relative) = File.read(File.join(ROOT, relative))

  def test_every_layout_states_the_stamp_for_machines
    LAYOUTS.each do |layout|
      source = read(layout)
      assert_match(/name:\s*"app-version"|name="app-version"/, source, "#{layout} names no app version")
      assert_match(/name:\s*"app-revision"|name="app-revision"/, source, "#{layout} names no app revision")
    end
  end

  def test_the_machine_stamp_reads_the_helper_rather_than_a_literal
    LAYOUTS.each do |layout|
      source = read(layout)
      assert_includes source, "app_version", "#{layout} does not call app_version"
      assert_includes source, "app_revision", "#{layout} does not call app_revision"
      refute_match(/app-version"\s*,\s*content:\s*"[^"]+"/, source, "#{layout} hard-codes a version")
    end
  end

  def test_the_footer_prints_the_same_helper_the_head_states
    footer = read(FOOTER)
    assert_includes footer, 'v#{app_version}', "the footer does not print the helper's version"
    assert_includes footer, "changelog_path", "the footer states a version with nothing to read about it"
  end

  def test_the_helper_reads_the_environment_and_names_its_fallback
    helper = read(HELPER)
    assert_includes helper, 'ENV["APP_VERSION"]', "the version is not read from the environment"
    assert_includes helper, 'ENV["SOURCE_REVISION"]', "the revision has no environment source"
    assert_includes helper, '"working-tree"', "the revision has no named fallback"
  end
end
