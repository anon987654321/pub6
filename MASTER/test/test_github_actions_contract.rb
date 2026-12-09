# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/master"

# The Actions workflow is checked the way every other contract here is
# checked: a test reads the file and asserts the lanes invoke the canonical
# entrypoints. A workflow edit that silently drops a check then fails
# rake test instead of passing CI while checking nothing.
class TestGithubActionsContract < Minitest::Test
  ROOT = File.expand_path("..", Master::ROOT)
  WORKFLOW = File.join(ROOT, ".github", "workflows", "master.yml")

  def workflow
    File.file?(WORKFLOW) ? File.read(WORKFLOW) : ""
  end

  def test_workflow_exists_and_triggers_on_pull_requests_and_main
    assert File.file?(WORKFLOW), ".github/workflows/master.yml missing"
    assert_includes workflow, "pull_request:"
    assert_includes workflow, "branches: [main]"
  end

  def test_master_core_lane_runs_the_canonical_checks
    %w[agent-contracts --check rake dogfood rake test boot_smoke.rb].each do |token|
      assert_includes workflow, token, "master core lane lost #{token}"
    end
    assert_includes workflow, 'ruby-version: "3.4"'
  end

  def test_rails_lane_lints_changed_sources_with_the_omakase_config
    %w[rubocop-rails-omakase --config RAILS/.rubocop.yml ruby -c diff-filter=ACMRT].each do |token|
      assert_includes workflow, token, "rails lint lane lost #{token}"
    end
  end

  def test_workflow_declares_read_only_permissions
    assert_includes workflow, "permissions:"
    assert_includes workflow, "contents: read"
  end

  def test_native_integration_documents_the_lane
    readme = File.read(File.join(ROOT, ".github", "README.md"))
    assert_includes readme, "workflows/master.yml"
  end
end
