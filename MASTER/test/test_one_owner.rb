# frozen_string_literal: true

require "digest"
require_relative "helper"

# ONE_OWNER, tree-wide: an identifier or an asset has one owner, and two files
# that must agree are one contract written twice. The detectors in
# lib/master/detectors.rb read a single file's text, so a rule about two files
# has no home there. This is that home.
#
# It exists because of a measured failure: the picker's lightbox shipped two
# copies of one contract — a vendored stylesheet that wrote .lg_outer and a
# vendored script that wrote lg-outer — and no test could see the disagreement.
# Nothing in the tree said which of the two owned the names.
class TestOneOwner < Minitest::Test
  RAILS = File.expand_path("../../RAILS", __dir__)
  APPS = %w[brgen amber bsdports master].freeze

  # A Stimulus identifier is the file's basename. Two files with one name means
  # two owners of one identifier, and whichever the importmap pins decides the
  # behaviour.
  def test_no_two_frontend_controllers_share_an_identifier
    files = Dir.glob(File.join(RAILS, "**/frontend/*.js"))
    refute_empty files, "no frontend controllers found; this rule would pass vacuously"

    assert_empty duplicates(files), "these controller identifiers are owned twice"
  end

  # Two assets with one name and one digest are one file with two owners: the
  # app's copy wins and the other rots. Different bytes are a deliberate
  # override — each app's icon is its own — and are not a violation.
  def test_no_asset_is_served_twice_with_the_same_bytes
    files = public_files(File.join(RAILS, "__shared/public")) +
            APPS.flat_map { |app| public_files(File.join(RAILS, app, "public")) }
    refute_empty files, "no public assets found; this rule would pass vacuously"

    copies = files.group_by { |path| File.basename(path) }
                  .select { |_, group| group.size > 1 }
                  .flat_map do |_, group|
                    group.group_by { |path| Digest::SHA256.file(path).hexdigest }
                         .select { |_, same| same.size > 1 }
                         .values
                  end.flatten

    assert_empty copies.map { |path| path.delete_prefix("#{RAILS}/") },
                 "these assets are byte copies served by two owners"
  end

  # A partial's basename is the module name an entry loads. Two apps defining
  # _buttons.scss means two button systems, one of them invisible to whoever
  # edits the other.
  def test_no_two_apps_own_the_same_stylesheet_partial
    partials = Dir.glob(File.join(RAILS, "**/app/assets/stylesheets/_*.scss"))
    refute_empty partials, "no stylesheet partials found; this rule would pass vacuously"

    assert_empty duplicates(partials), "these stylesheet partials are owned twice"
  end

  private

  def public_files(directory)
    Dir.glob(File.join(directory, "**/*")).select { |path| File.file?(path) }
  end

  def duplicates(paths)
    paths.group_by { |path| File.basename(path) }
         .select { |_, group| group.size > 1 }
         .transform_values { |group| group.map { |path| path.delete_prefix("#{RAILS}/") }.sort }
  end
end
