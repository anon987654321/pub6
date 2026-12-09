# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require "tmpdir"
require "fileutils"
require_relative "engine_roots"

# The engine layout has one traversal answer, EngineRoots, because the depth
# has already bitten twice: a single-level glob went blind to the five engines
# when they moved under engines/<name>/, and a bare trailing ** matches one
# level in a Ruby glob, so the nested takeaway engine went unseen again — the
# flash contract reported flash.takeaway.allergens_saved as unresolvable while
# the mounted engine served it. This contract pins the traversal itself, so
# the next nesting level fails here and not three consumers away.
class EngineLayoutContractTest < Minitest::Test
  REPOSITORY_ROOT = File.expand_path("../..", __dir__)
  RAILS_ROOT = File.join(REPOSITORY_ROOT, "RAILS")

  def test_every_registered_engine_root_exists
    EngineRoots::PATHS.each do |name, path|
      assert File.directory?(File.join(RAILS_ROOT, path)), "engine #{name} registered at #{path} but the directory is not there"
    end
  end

  def test_the_traversal_sees_engines_at_any_nesting_depth
    views = EngineRoots.app_view_paths(RAILS_ROOT)
    controllers = EngineRoots.app_controller_paths(RAILS_ROOT)
    locale_dirs = EngineRoots.app_locale_dirs(RAILS_ROOT)

    # A top-level engine and a twice-nested one; both must appear.
    assert views.grep(%r{engines/dating/app/views/}).any?, "the view traversal lost the top-level engines"
    assert views.grep(%r{engines/marketplace/engines/takeaway/app/views/}).any?,
           "the view traversal is blind to twice-nested engines — the takeaway bug again"
    assert controllers.grep(%r{engines/marketplace/engines/takeaway/app/controllers/}).any?,
           "the controller traversal is blind to twice-nested engines"
    assert locale_dirs.grep(%r{engines/marketplace/engines/takeaway/config/locales\z}).any?,
           "the locale traversal is blind to twice-nested engines"
  end

  def test_stylesheet_traversal_preserves_all_three_check_scopes
    expected = Dir.glob(File.join(RAILS_ROOT, "**/app/assets/stylesheets/**/*.scss"))
                  .reject { |path| path.match?(%r{/(?:vendor|node_modules|builds)/}) }.sort
    actual = EngineRoots.app_stylesheet_paths(RAILS_ROOT)
    assert_equal expected, actual
    assert_equal actual, EngineRoots.app_stylesheet_paths(RAILS_ROOT, css: true).grep(/\.scss\z/)
    refute_empty actual
    Dir.mktmpdir do |root|
      %w[brgen/app/assets/stylesheets/a.scss brgen/engines/radio/tv/app/assets/stylesheets/b.css brgen/engines/marketplace/engines/takeaway/app/assets/stylesheets/takeaway.scss brgen/app/assets/stylesheets/vendor/c.scss].each do |path|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "")
      end
      assert_equal %w[a.scss takeaway.scss], EngineRoots.app_stylesheet_paths(root).map { |path| File.basename(path) }
      assert_equal %w[a.scss takeaway.scss b.css], EngineRoots.app_stylesheet_paths(root, css: true).map { |path| File.basename(path) }
    end
  end

  def test_no_traversal_invents_files_that_do_not_exist
    EngineRoots.app_view_paths(RAILS_ROOT).each { |path| assert File.file?(path), "traversal returned a missing view: #{path}" }
    EngineRoots.app_controller_paths(RAILS_ROOT).each { |path| assert File.file?(path), "traversal returned a missing controller: #{path}" }
  end
end
