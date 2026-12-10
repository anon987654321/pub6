# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/master/release_schedule"

class TestReleaseSchedule < Minitest::Test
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
