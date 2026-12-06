# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

# One Ruby target, one source of truth.
#
# .rubocop.yml carried TargetRubyVersion 3.3 with a comment about "the vendored
# Ruby 3.3" while every active app's Gemfile.lock pins 3.4.7 (brgen, amber,
# bsdports, mrdamascy). A stale target is not a style nit: cops gate on the
# parsed version, so new-syntax warnings and edition-dependent offenses answer
# to a runtime the fleet does not run. The deploy path deliberately floors
# rather than pins (OPENBSD/lib/ruby_select.sh, "never require a repository
# patch release"), so the lockfile RUBY VERSION is the one place the running
# fleet's minor version is stated, and the RuboCop target must track it.
#
# mytoonz is excluded: its lockfile has no RUBY VERSION section and the app is
# outside the active deploy matrix (RAILS/apps.yml).
class RubyTargetContractTest < Minitest::Test
  RAILS_ROOT = File.expand_path("..", __dir__)
  ACTIVE_APPS = %w[brgen amber bsdports mrdamascy].freeze

  def rubocop_target
    config = YAML.safe_load_file(File.join(RAILS_ROOT, ".rubocop.yml"))
    Float(config.dig("AllCops", "TargetRubyVersion"))
  end

  def lockfile_ruby_version(app)
    lock = File.read(File.join(RAILS_ROOT, app, "Gemfile.lock"))
    match = /^  ruby (\d+\.\d+)\.\d+$/.match(lock)
    flunk "#{app}: Gemfile.lock has no RUBY VERSION line" unless match
    Float(match[1])
  end

  def test_rubocop_target_matches_every_active_app_lockfile
    ACTIVE_APPS.each do |app|
      assert_equal lockfile_ruby_version(app), rubocop_target,
                   "#{app}: .rubocop.yml target and Gemfile.lock RUBY VERSION disagree"
    end
  end

  def test_active_lockfiles_agree_on_one_fleet_minor
    versions = ACTIVE_APPS.map { |app| lockfile_ruby_version(app) }.uniq
    assert_equal 1, versions.length,
                 "active apps lock more than one Ruby minor: #{versions.inspect}"
  end
end
