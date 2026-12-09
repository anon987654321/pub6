# frozen_string_literal: true

require "minitest/autorun"
require "rubygems"
require "yaml"

class RailsStackContractTest < Minitest::Test
  REPO_ROOT = File.expand_path("../..", __dir__)
  INVENTORY = YAML.safe_load_file(File.join(REPO_ROOT, "RAILS", "apps.yml"))
  STACK = INVENTORY.fetch("rails_stack")
  RAILS_VERSION = Gem::Version.new(STACK.fetch("rails"))
  RAILS_SOURCE = STACK.fetch("rails_source")
  RAILS_REF = STACK.fetch("rails_ref")

  APP_ROOTS = INVENTORY.fetch("apps").filter_map do |_, app|
    root = app["deploy_root"]
    root if root&.start_with?("RAILS/")
  end.freeze

  def test_active_rails_inventory_is_not_empty
    refute_empty APP_ROOTS
    assert_equal APP_ROOTS.uniq, APP_ROOTS
    assert_includes APP_ROOTS, "RAILS/master"
  end

  def test_every_rails_gemfile_tracks_the_current_stack
    APP_ROOTS.each do |root|
      body = File.read(File.join(REPO_ROOT, root, "Gemfile"), encoding: "UTF-8")
      match = body.match(/gem "rails", github: "([^"]+)", ref: "([^"]+)"/)
      assert match, "#{root}/Gemfile must pin Rails from the audited git source"
      assert_equal RAILS_SOURCE, match[1]
      assert_equal RAILS_REF, match[2]
    end
  end

  def test_every_locked_app_resolves_the_current_rails_source
    APP_ROOTS.each do |root|
      path = File.join(REPO_ROOT, root, "Gemfile.lock")
      assert File.file?(path), "#{root}/Gemfile.lock missing"

      body = File.read(path)
      rails = body[/^    rails \(([^)]+)\)$/m, 1]

      assert rails, "#{root}/Gemfile.lock has no locked Rails version"
      assert_equal RAILS_VERSION, Gem::Version.new(rails)

      railties = body[/^    railties \(([^)]+)\)$/m, 1]
      assert_equal rails, railties, "#{root}/Gemfile.lock splits Rails and railties versions"

      git = body[/^  revision: (\h+)$/m, 1]
      assert_equal RAILS_REF, git, "#{root}/Gemfile.lock is not pinned to Rails #{RAILS_REF}"
    end
  end

  def test_every_app_freezes_bundle_before_acceptance
    APP_ROOTS.each do |root|
      body = File.read(File.join(REPO_ROOT, root, "bin", "ci"))
      assert_includes body, 'Master::RailsCI.freeze_bundle!(File.expand_path("..", __dir__))'
      boot = body.index('require_relative "../config/boot"')
      assert_operator body.index("freeze_bundle!"), :<, boot if boot
    end
  end

  def test_shared_pagy_lock_versions_agree
    versions = %w[brgen amber bsdports].map do |app|
      body = File.read(File.join(REPO_ROOT, "RAILS", app, "Gemfile.lock"))
      version = body[/^    pagy \(([^)]+)\)$/m, 1]
      refute_nil version, "#{app}: missing locked Pagy"
      version
    end
    assert_equal 1, versions.uniq.size, "shared pager requires aligned Pagy lock versions"
  end

  def test_every_rails_app_uses_8_2_framework_defaults
    APP_ROOTS.each do |root|
      body = File.read(File.join(REPO_ROOT, root, "config", "application.rb"))

      assert_includes body, "config.load_defaults 8.2",
                       "#{root} is not on the Rails 8.2 framework-default target"
      refute_includes body, "config.load_defaults 8.1",
                      "#{root} still carries Rails 8.1 defaults"
    end
  end

  # The linter cannot claim syntax newer than a locked deployment runtime.
  # The lock's Ruby section is optional; MASTER deliberately has no Ruby pin.
  def test_linter_target_is_compatible_with_recorded_rubies
    config = YAML.safe_load_file(File.join(REPO_ROOT, "RAILS", ".rubocop.yml"))
    target = Gem::Version.new(config.fetch("AllCops").fetch("TargetRubyVersion").to_s)
    versions = APP_ROOTS.filter_map do |root|
      lock = File.read(File.join(REPO_ROOT, root, "Gemfile.lock"))
      version = lock[/^RUBY VERSION\n  ruby (\d+\.\d+(?:\.\d+)?)/, 1]
      next unless version

      recorded = Gem::Version.new(version)
      assert_operator target, :<=, recorded, "#{root}: lint target exceeds recorded Ruby"
      recorded
    end
    refute_empty versions, "no deployment Ruby metadata was inspected"
  end

  def test_rails_apps_run_on_any_installed_ruby
    APP_ROOTS.each do |root|
      gemfile = File.read(File.join(REPO_ROOT, root, "Gemfile"), encoding: "UTF-8")
      refute_match(/^ruby /, gemfile, "#{root}/Gemfile must not pin a Ruby version")
    end
    refute_includes File.read(File.join(REPO_ROOT, "RAILS", "_deploy.sh"), encoding: "UTF-8"), "ruby_min"
  end
end
