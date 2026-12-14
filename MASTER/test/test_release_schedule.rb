# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/master/release_schedule"
require_relative "../tools/rails/operator/affiliate_catalogue"

class TestReleaseSchedule < Minitest::Test
  def test_affiliate_schedule_runs_daily_without_publisher_credentials
    Dir.mktmpdir("affiliate-schedule") do |root|
      schedule = Deploy::AffiliateCatalogueSchedule.new(root:, state_dir: root,
        env: { "TRADEDOUBLER_PRODUCTS_TOKEN" => "never-in-plist" })
      assert_includes schedule.plist, "<integer>86400</integer>"
      assert_includes schedule.plist, "affiliate_catalogue.rb"
      assert_includes schedule.plist, "MASTER_AFFILIATE_SCHEDULED"
      refute_includes schedule.plist, "never-in-plist"
      refute_includes schedule.plist, "TRADEDOUBLER_PRODUCTS_TOKEN"
      refute_includes schedule.plist, "--migrate"
    end
  end

  def test_launch_agent_has_only_fixed_arguments_and_no_credentials
    Dir.mktmpdir("master-schedule") do |directory|
      # Ruby may sanitize temporary-directory prefixes. Create the literal path.
      root = File.join(directory, "master & schedule")
      Dir.mkdir(root)
      subject = Deploy::ReleaseSchedule.new(root:, state_dir: root, env: { "OPENROUTER_API_KEY" => "not-persisted" })
      plist = subject.plist
      assert_includes plist, "&amp;"
      assert_includes plist, "<integer>3600</integer>"
      assert_includes plist, "<string>--follow</string>"
      assert_includes plist, "MASTER_DEPLOY_SCHEDULED"
      refute_includes plist, "not-persisted"
      refute_includes plist, "--migrate"
      refute_includes plist, "RunAtLoad"
      refute_includes plist, "KeepAlive"
    end
  end
end
