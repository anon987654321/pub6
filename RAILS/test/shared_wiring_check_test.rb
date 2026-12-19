# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class SharedWiringCheckTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  # The shared engine owns these controllers outright. A copy in an app would
  # shadow the engine through Zeitwerk and drift unseen.
  def test_apps_carry_no_copy_of_an_engine_owned_controller
    owned = %w[sessions passwords sso reactions outbound_clicks].map { |name| "app/controllers/#{name}_controller.rb" } +
            %w[app/models/session.rb]
    owned.each { |path| assert File.file?(File.join(ROOT, "__shared", path)), "__shared lost #{path}" }
    %w[amber brgen bsdports].each do |app|
      shadowing = owned.select { |path| File.exist?(File.join(ROOT, app, path)) }
      assert_empty shadowing, "#{app} shadows the shared engine with #{shadowing.join(", ")}"
    end
  end

  def test_apps_have_no_forbidden_local_js
    %w[amber brgen bsdports].each do |app|
      %w[
        controllers/hello_controller.js
        idb-keyval.js
        controllers/bottom_sheet_controller.js
        controllers/offline_feed_controller.js
      ].each do |rel|
        path = File.join(ROOT, app, "app/javascript", rel)
        refute File.file?(path), "#{app} still has local #{rel}"
      end
    end
  end

  # tunnel.html is the playlist visualizer, not an error page; the error-page
  # language and custom-property contracts do not apply to it.
  ERROR_PAGES = (Dir[File.join(ROOT, "{amber,brgen,bsdports}/public/*.html")] + Dir[File.join(ROOT, "__shared/public/*.html")])
                .reject { |path| File.basename(path) == "tunnel.html" }.freeze
  ERRORS_CSS = File.read(File.join(ROOT, "__shared/public/styles/errors.css"))

  def declared(css) = css.scan(/(--[\w-]+)\s*:/).flatten

  # A static error page renders when the app does not, so nothing but errors.css
  # and the page's own <style> can supply a colour. Every custom property the
  # page reads has to be declared by one of the two, or it falls back to nothing.
  def test_error_pages_read_only_custom_properties_something_declares
    refute_empty ERROR_PAGES
    ERROR_PAGES.each do |page|
      html = File.read(page)
      missing = html.scan(/var\((--[\w-]+)\)/).flatten.uniq - declared(ERRORS_CSS) - declared(html)

      assert_empty missing, "#{page} reads #{missing.join(", ")}, which neither errors.css nor the page declares"
    end
  end

  # The apps default to Norwegian, and the error pages are the one surface I18n
  # cannot reach.
  def test_error_pages_speak_norwegian
    ERROR_PAGES.each do |page|
      assert_match(/<html lang="nb"/, File.read(page), "#{page} is not a Norwegian page")
    end
  end

  # overlay_shared_public copies shared/public over each app's public on deploy,
  # so a page shared carries replaces the page an app carries for itself.
  def test_shared_carries_no_error_page_an_app_carries
    shared = Dir[File.join(ROOT, "__shared/public/*.html")].map { |path| File.basename(path) }
    %w[amber brgen bsdports].each do |app|
      clobbered = shared & Dir[File.join(ROOT, app, "public/*.html")].map { |path| File.basename(path) }

      assert_empty clobbered, "__shared/public would overwrite #{app}'s #{clobbered.join(", ")} on deploy"
    end
  end
end
