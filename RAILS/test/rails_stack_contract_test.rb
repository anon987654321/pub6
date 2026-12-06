# frozen_string_literal: true

require "minitest/autorun"
require "rubygems"
require "yaml"
require "open3"
require "tempfile"

class RailsStackContractTest < Minitest::Test
  REPO_ROOT = File.expand_path("../..", __dir__)
  INVENTORY = YAML.safe_load_file(File.join(REPO_ROOT, "RAILS", "apps.yml"))
  STACK = INVENTORY.fetch("rails_stack")
  RUBY_MIN = Gem::Version.new(STACK.fetch("ruby_min"))
  RAILS_VERSION = Gem::Version.new(STACK.fetch("rails"))
  RAILS_SOURCE = STACK.fetch("rails_source")
  RAILS_REF = STACK.fetch("rails_ref")

  # MASTER/web is a separate Rack application. Inactive concepts have no deploy root.
  APP_ROOTS = INVENTORY.fetch("apps").values.filter_map do |app|
    root = app["deploy_root"]
    root if root&.start_with?("RAILS/")
  end.freeze

  def test_active_rails_inventory_is_not_empty
    refute_empty APP_ROOTS
    assert_equal APP_ROOTS.uniq, APP_ROOTS
  end

  def test_every_rails_gemfile_tracks_the_current_stack
    APP_ROOTS.each do |root|
      body = File.read(File.join(REPO_ROOT, root, "Gemfile"))
      match = body.match(/gem "rails", github: "([^"]+)", ref: "([^"]+)"/)
      assert match, "#{root}/Gemfile must pin Rails from the audited git source"
      assert_equal RAILS_SOURCE, match[1]
      assert_equal RAILS_REF, match[2]
    end
  end

  def test_every_locked_app_resolves_the_current_rails_source
    APP_ROOTS.each do |root|
      path = File.join(REPO_ROOT, root, "Gemfile.lock")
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

  def test_every_rails_app_uses_8_2_framework_defaults
    APP_ROOTS.each do |root|
      body = File.read(File.join(REPO_ROOT, root, "config", "application.rb"))

      assert_includes body, "config.load_defaults 8.2",
                       "#{root} is not on the Rails 8.2 framework-default target"
      refute_includes body, "config.load_defaults 8.1",
                      "#{root} still carries Rails 8.1 defaults"
    end
  end

  def test_ruby_runtime_is_flexible_across_all_rails_apps
    APP_ROOTS.each do |root|
      gemfile = File.read(File.join(REPO_ROOT, root, "Gemfile"))
      floor = gemfile[/^ruby ">= (\d+\.\d+(?:\.\d+)?)"$/, 1]
      assert floor, "#{root}/Gemfile must declare a flexible minimum Ruby version"
      assert_equal RUBY_MIN, Gem::Version.new(floor), root

      lock = File.read(File.join(REPO_ROOT, root, "Gemfile.lock"))
      next unless lock.match?(/^RUBY VERSION$/)

      recorded = lock[/^RUBY VERSION\n  ruby (\d+\.\d+\.\d+)(?:p\d+)?$/, 1]
      assert recorded, "#{root}/Gemfile.lock contains malformed Ruby version metadata"
      assert_operator Gem::Version.new(recorded), :>=, RUBY_MIN, root
    end
  end

  def test_deploy_preflight_refuses_an_incompatible_runtime_before_mutation
    source = File.read(File.join(REPO_ROOT, "RAILS", "_deploy.sh"))
    program = source[/^"\$RUBY" -ryaml -rrubygems -e '(.+?)'\s+"/m, 1]
    assert program, "deployment must check the canonical Ruby floor"
    assert_operator source.index(program), :<, source.index('/_core.sh"')

    Tempfile.create("rails-stack") do |file|
      file.write(YAML.dump("rails_stack" => { "ruby_min" => RUBY_VERSION }))
      file.flush
      _, err, status = Open3.capture3(RbConfig.ruby, "-ryaml", "-rrubygems", "-e", program, file.path)
      assert status.success?, err

      floor = "#{RUBY_VERSION.split(".").first.to_i + 1}.0"
      file.rewind
      file.truncate(0)
      file.write(YAML.dump("rails_stack" => { "ruby_min" => floor }))
      file.flush
      _, err, status = Open3.capture3(RbConfig.ruby, "-ryaml", "-rrubygems", "-e", program, file.path)
      refute status.success?
      assert_includes err, "Ruby #{RUBY_VERSION} is below #{floor}"
    end
  end

  def test_rubocop_targets_the_supported_ruby_floor
    config = YAML.safe_load_file(File.join(REPO_ROOT, "RAILS", ".rubocop.yml"))
    assert_equal RUBY_MIN, Gem::Version.new(config.fetch("AllCops").fetch("TargetRubyVersion").to_s)
  end
end
